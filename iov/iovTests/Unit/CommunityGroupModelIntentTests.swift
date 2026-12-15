//
//  CommunityGroupModelIntentTests.swift
//  iovTests
//
//  Created by CR IOS-APP-DSN-CR-026 on 2026/12/08.
//

import XCTest
import Combine
@testable import iov

/// §34.7：社群详情 MVI（群详情 + 群帖分页 + 空态 + 失败降级）。
final class CommunityGroupModelIntentTests: XCTestCase {

    private var model: CommunityGroupModel!
    private var service: FakeCommunityService!
    private var intent: CommunityGroupIntent!
    private var routes: [CommunityGroupRouter.ScreenType] = []
    private var routeCancellable: AnyCancellable?

    override func setUp() {
        super.setUp()
        model = CommunityGroupModel()
        service = FakeCommunityService()
        intent = CommunityGroupIntent(model: model, groupId: "group-1", service: service)
        routes = []
        routeCancellable = model.routerSubject.screen.sink { [weak self] screen in
            self?.routes.append(screen)
        }
    }

    override func tearDown() {
        routeCancellable?.cancel()
        routeCancellable = nil
        intent = nil
        service = nil
        model = nil
        super.tearDown()
    }

    func testFirstScreenLoadsGroupAndFirstPostsPage() {
        service.groupResults.append(.success(communityGroupState("group-1")))
        service.groupPostsResults.append(.success(communityGroupPostsState("group-1",
                                                                           items: [communityPostState("p1")],
                                                                           total: 30,
                                                                           page: 0,
                                                                           size: 20,
                                                                           hasMore: true)))
        intent.viewOnAppear()
        intent.viewOnAppear()

        XCTAssertEqual(service.groupCalls, ["group-1"])
        XCTAssertEqual(service.groupPostsCalls, [.init(groupId: "group-1", page: 0, size: 20)])
        XCTAssertEqual(model.contentState, .content)
        XCTAssertEqual(model.group?.name, "车友群")
        XCTAssertEqual(model.posts?.items.map(\.id), ["p1"])
    }

    func testGroupFailureShowsErrorState() {
        service.groupResults.append(.failure(.notFound))
        service.groupPostsResults.append(.success(communityGroupPostsState("group-1",
                                                                           items: [],
                                                                           total: 0,
                                                                           page: 0,
                                                                           size: 20,
                                                                           hasMore: false)))
        intent.viewOnAppear()

        XCTAssertEqual(model.contentState, .error(.notFound))
    }

    func testPostsFailureKeepsGroupAndShowsBanner() {
        service.groupResults.append(.success(communityGroupState("group-1")))
        service.groupPostsResults.append(.failure(.serviceUnavailable))
        intent.viewOnAppear()

        XCTAssertEqual(model.contentState, .content)
        XCTAssertNotNil(model.group)
        XCTAssertEqual(model.presentationError, .serviceUnavailable)
    }

    func testLoadMorePostsIncrementsPageAndAppends() {
        service.groupResults.append(.success(communityGroupState("group-1")))
        service.groupPostsResults.append(.success(communityGroupPostsState("group-1",
                                                                           items: [communityPostState("p1")],
                                                                           total: 30,
                                                                           page: 0,
                                                                           size: 20,
                                                                           hasMore: true)))
        intent.viewOnAppear()

        service.groupPostsResults.append(.success(communityGroupPostsState("group-1",
                                                                           items: [communityPostState("p2")],
                                                                           total: 30,
                                                                           page: 1,
                                                                           size: 20,
                                                                           hasMore: false)))
        intent.loadMorePosts()

        XCTAssertEqual(service.groupPostsCalls.last, .init(groupId: "group-1", page: 1, size: 20))
        XCTAssertEqual(model.posts?.items.map(\.id), ["p1", "p2"])
        XCTAssertFalse(model.isLoadingMore)
        XCTAssertFalse(model.posts?.hasMore ?? true)
    }

    func testLoadMoreWithoutHasMoreDoesNothing() {
        service.groupResults.append(.success(communityGroupState("group-1")))
        service.groupPostsResults.append(.success(communityGroupPostsState("group-1",
                                                                           items: [communityPostState("p1")],
                                                                           total: 1,
                                                                           page: 0,
                                                                           size: 20,
                                                                           hasMore: false)))
        intent.viewOnAppear()
        intent.loadMorePosts()

        XCTAssertEqual(service.groupPostsCalls.count, 1)
    }

    func testTapPostRoutes() {
        intent.onTapPost(postId: "post-1")
        XCTAssertEqual(routes, [.communityPost(postId: "post-1")])
    }

    func testEmptyGroupIdFailsWithoutRequest() {
        let model = CommunityGroupModel()
        let intent = CommunityGroupIntent(model: model, groupId: "  ", service: service)
        intent.viewOnAppear()

        XCTAssertEqual(model.contentState, .error(.invalidArgument))
        XCTAssertTrue(service.groupCalls.isEmpty)
    }

    // MARK: - 群帖子卡片关注 / 取关（CR-034）

    func testGroupPostFollowUsesServerStateAndUpdatesRow() {
        service.groupResults.append(.success(communityGroupState("group-1")))
        service.groupPostsResults.append(.success(communityGroupPostsState("group-1",
                                                                           items: [communityPostState("p1", followed: false)],
                                                                           total: 1,
                                                                           page: 0,
                                                                           size: 20,
                                                                           hasMore: false)))
        intent.viewOnAppear()
        service.followResults = [.success(CommunityFollowResultViewState(followed: true, followerCount: 3))]

        intent.onTapFollow(userId: " u-1 ")

        XCTAssertEqual(service.followCalls, [.init(targetUserId: "u-1", follow: true)])
        XCTAssertEqual(model.posts?.items.first?.followed, true, "成功只回写该卡片关注态")
        XCTAssertFalse(model.followingUserIds.contains("u-1"))
        XCTAssertNil(model.presentationError)
    }

    func testGroupPostUnfollowUsesCurrentFollowedState() {
        service.groupResults.append(.success(communityGroupState("group-1")))
        service.groupPostsResults.append(.success(communityGroupPostsState("group-1",
                                                                           items: [communityPostState("p1", followed: true)],
                                                                           total: 1,
                                                                           page: 0,
                                                                           size: 20,
                                                                           hasMore: false)))
        intent.viewOnAppear()
        service.followResults = [.success(CommunityFollowResultViewState(followed: false, followerCount: 2))]

        intent.onTapFollow(userId: "u-1")

        XCTAssertEqual(service.followCalls, [.init(targetUserId: "u-1", follow: false)], "已关注状态点击走取关")
        XCTAssertEqual(model.posts?.items.first?.followed, false)
    }

    func testGroupPostFollowInFlightIsDeduplicated() {
        service.groupResults.append(.success(communityGroupState("group-1")))
        service.groupPostsResults.append(.success(communityGroupPostsState("group-1",
                                                                           items: [communityPostState("p1", followed: false)],
                                                                           total: 1,
                                                                           page: 0,
                                                                           size: 20,
                                                                           hasMore: false)))
        intent.viewOnAppear()
        service.defersFollowCompletion = true
        service.followResults = [.success(CommunityFollowResultViewState(followed: true, followerCount: 3))]

        intent.onTapFollow(userId: "u-1")
        intent.onTapFollow(userId: "u-1")

        XCTAssertEqual(service.followCalls.count, 1, "在途时防重复请求")
        XCTAssertTrue(model.followingUserIds.contains("u-1"))

        service.flushFollow()

        XCTAssertFalse(model.followingUserIds.contains("u-1"))
        XCTAssertEqual(model.posts?.items.first?.followed, true)
    }

    func testGroupPostFollowFailureShowsBannerAndKeepsState() {
        service.groupResults.append(.success(communityGroupState("group-1")))
        service.groupPostsResults.append(.success(communityGroupPostsState("group-1",
                                                                           items: [communityPostState("p1", followed: false)],
                                                                           total: 1,
                                                                           page: 0,
                                                                           size: 20,
                                                                           hasMore: false)))
        intent.viewOnAppear()
        service.followResults = [.failure(.serviceUnavailable)]

        intent.onTapFollow(userId: "u-1")

        XCTAssertEqual(model.presentationError, .serviceUnavailable)
        XCTAssertEqual(model.posts?.items.first?.followed, false, "失败不本地改写关注态")
    }
}
