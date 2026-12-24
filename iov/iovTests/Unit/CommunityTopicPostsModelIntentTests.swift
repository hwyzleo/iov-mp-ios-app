//
//  CommunityTopicPostsModelIntentTests.swift
//  iovTests
//
//  Created by CR IOS-APP-DSN-CR-041 on 2026/12/24.
//

import XCTest
import Combine
@testable import iov

/// §49.4 / §49.6 / §49.7：话题帖子列表 MVI（首屏 / 分页去重 / 空态 / 错误重试 /
/// 迟到响应丢弃 / 防重复请求 / 点击路由）。
final class CommunityTopicPostsModelIntentTests: XCTestCase {

    private var model: CommunityTopicModel!
    private var service: FakeCommunityService!
    private var intent: CommunityTopicIntent!

    override func setUp() {
        super.setUp()
        model = CommunityTopicModel()
        service = FakeCommunityService()
        intent = CommunityTopicIntent(model: model, topicId: "t-1", service: service)
        AppRouter.shared.popToRoot()
    }

    override func tearDown() {
        AppRouter.shared.popToRoot()
        intent = nil
        service = nil
        model = nil
        super.tearDown()
    }

    // MARK: - 首屏

    func testFirstScreenLoadsPageZero() {
        service.topicPostsResults.append(.success(communityTopicPostsState("t-1",
                                                                           items: [communityPostState("p1"), communityPostState("p2")],
                                                                           total: 30,
                                                                           page: 0,
                                                                           size: 20,
                                                                           hasMore: true)))
        intent.viewOnAppear()
        intent.viewOnAppear()

        XCTAssertEqual(service.topicPostsCalls, [.init(topicId: "t-1", page: 0, size: 20)],
                       "首屏只请求一次，page 0、size 20")
        XCTAssertEqual(model.contentState, .content)
        XCTAssertEqual(model.posts?.items.map(\.id), ["p1", "p2"])
        XCTAssertTrue(model.posts?.hasMore ?? false)
        XCTAssertNil(model.presentationError)
    }

    func testFirstScreenFailureShowsErrorStateAndRetryRecovers() {
        service.topicPostsResults.append(.failure(.serviceUnavailable))
        intent.viewOnAppear()

        XCTAssertEqual(model.contentState, .error(.serviceUnavailable))
        XCTAssertNil(model.posts)

        service.topicPostsResults.append(.success(communityTopicPostsState("t-1",
                                                                           items: [communityPostState("p1")],
                                                                           total: 1,
                                                                           page: 0,
                                                                           size: 20,
                                                                           hasMore: false)))
        intent.retry()

        XCTAssertEqual(model.contentState, .content)
        XCTAssertEqual(model.posts?.items.map(\.id), ["p1"])
        XCTAssertEqual(service.topicPostsCalls.count, 2)
    }

    func testEmptyTopicIdFailsWithoutRequest() {
        let model = CommunityTopicModel()
        let intent = CommunityTopicIntent(model: model, topicId: "  ", service: service)
        intent.viewOnAppear()

        XCTAssertEqual(model.contentState, .error(.invalidArgument))
        XCTAssertTrue(service.topicPostsCalls.isEmpty, "空 topicId 零请求")
    }

    func testEmptyResultShowsEmptyContentState() {
        service.topicPostsResults.append(.success(communityTopicPostsState("t-1",
                                                                           items: [],
                                                                           total: 0,
                                                                           page: 0,
                                                                           size: 20,
                                                                           hasMore: false)))
        intent.viewOnAppear()

        XCTAssertEqual(model.contentState, .content)
        XCTAssertEqual(model.posts?.items.count, 0)
    }

    // MARK: - 加载更多

    func testLoadMoreIncrementsPageAndDedupesByPostId() {
        service.topicPostsResults.append(.success(communityTopicPostsState("t-1",
                                                                           items: [communityPostState("p1"), communityPostState("p2")],
                                                                           total: 30,
                                                                           page: 0,
                                                                           size: 20,
                                                                           hasMore: true)))
        intent.viewOnAppear()
        service.topicPostsResults.append(.success(communityTopicPostsState("t-1",
                                                                           items: [communityPostState("p2"), communityPostState("p3")],
                                                                           total: 30,
                                                                           page: 1,
                                                                           size: 20,
                                                                           hasMore: false)))

        intent.loadMorePosts()

        XCTAssertEqual(service.topicPostsCalls.last, .init(topicId: "t-1", page: 1, size: 20))
        XCTAssertEqual(model.posts?.items.map(\.id), ["p1", "p2", "p3"], "按 postId 去重")
        XCTAssertEqual(model.posts?.page, 1)
        XCTAssertFalse(model.posts?.hasMore ?? true)
        XCTAssertFalse(model.isLoadingMore)
    }

    func testLoadMoreWithoutHasMoreDoesNothing() {
        service.topicPostsResults.append(.success(communityTopicPostsState("t-1",
                                                                           items: [communityPostState("p1")],
                                                                           total: 1,
                                                                           page: 0,
                                                                           size: 20,
                                                                           hasMore: false)))
        intent.viewOnAppear()
        intent.loadMorePosts()

        XCTAssertEqual(service.topicPostsCalls.count, 1)
    }

    func testLoadMoreFailureShowsBannerAndKeepsContent() {
        service.topicPostsResults.append(.success(communityTopicPostsState("t-1",
                                                                           items: [communityPostState("p1")],
                                                                           total: 30,
                                                                           page: 0,
                                                                           size: 20,
                                                                           hasMore: true)))
        intent.viewOnAppear()
        service.topicPostsResults.append(.failure(.serviceUnavailable))

        intent.loadMorePosts()

        XCTAssertEqual(model.contentState, .content)
        XCTAssertEqual(model.posts?.items.map(\.id), ["p1"], "加页失败不清空已有内容")
        XCTAssertEqual(model.presentationError, .serviceUnavailable)
        XCTAssertFalse(model.isLoadingMore)
    }

    func testLoadMoreInFlightIsDeduplicated() {
        service.topicPostsResults.append(.success(communityTopicPostsState("t-1",
                                                                           items: [communityPostState("p1")],
                                                                           total: 30,
                                                                           page: 0,
                                                                           size: 20,
                                                                           hasMore: true)))
        intent.viewOnAppear()
        service.defersTopicPostsCompletion = true
        service.topicPostsResults.append(.success(communityTopicPostsState("t-1",
                                                                           items: [communityPostState("p2")],
                                                                           total: 30,
                                                                           page: 1,
                                                                           size: 20,
                                                                           hasMore: true)))

        intent.loadMorePosts()
        intent.loadMorePosts()

        XCTAssertEqual(service.topicPostsCalls.count, 2, "在途时防重复请求")
        XCTAssertTrue(model.isLoadingMore)

        service.flushTopicPosts()

        XCTAssertFalse(model.isLoadingMore)
        XCTAssertEqual(model.posts?.items.map(\.id), ["p1", "p2"])
    }

    func testLateLoadMoreResponseAfterRetryIsDropped() {
        service.topicPostsResults.append(.success(communityTopicPostsState("t-1",
                                                                           items: [communityPostState("p1")],
                                                                           total: 30,
                                                                           page: 0,
                                                                           size: 20,
                                                                           hasMore: true)))
        intent.viewOnAppear()

        // 发起加载更多并挂起（旧代次）
        service.defersTopicPostsCompletion = true
        service.topicPostsResults.append(.success(communityTopicPostsState("t-1",
                                                                           items: [communityPostState("old")],
                                                                           total: 30,
                                                                           page: 1,
                                                                           size: 20,
                                                                           hasMore: true)))
        intent.loadMorePosts()
        XCTAssertEqual(service.pendingTopicPosts.count, 1)

        // 重试产生新代次首屏（立即返回）
        service.defersTopicPostsCompletion = false
        service.topicPostsResults.append(.success(communityTopicPostsState("t-1",
                                                                           items: [communityPostState("new")],
                                                                           total: 1,
                                                                           page: 0,
                                                                           size: 20,
                                                                           hasMore: false)))
        intent.retry()
        XCTAssertEqual(model.posts?.items.map(\.id), ["new"])

        // 旧代次的加载更多迟到响应必须丢弃
        service.flushTopicPosts()
        XCTAssertEqual(model.posts?.items.map(\.id), ["new"], "迟到响应不得污染新一代列表")
        XCTAssertEqual(model.posts?.page, 0)
        XCTAssertFalse(model.isLoadingMore)
    }

    func testAppendIgnoresDifferentTopicContext() {
        model.applyPosts(communityTopicPostsState("t-1",
                                                  items: [communityPostState("p1")],
                                                  total: 30,
                                                  page: 0,
                                                  size: 20,
                                                  hasMore: true))
        model.appendPosts(communityTopicPostsState("t-other",
                                                   items: [communityPostState("pX")],
                                                   total: 30,
                                                   page: 1,
                                                   size: 20,
                                                   hasMore: true))
        XCTAssertEqual(model.posts?.items.map(\.id), ["p1"], "上下文不匹配的加页丢弃")
    }

    // MARK: - 关注 / 取关与路由

    func testFollowUsesServerStateAndUpdatesRow() {
        service.topicPostsResults.append(.success(communityTopicPostsState("t-1",
                                                                           items: [communityPostState("p1", followed: false)],
                                                                           total: 1,
                                                                           page: 0,
                                                                           size: 20,
                                                                           hasMore: false)))
        intent.viewOnAppear()
        service.followResults = [.success(CommunityFollowResultViewState(followed: true, followerCount: 3))]

        intent.onTapFollow(userId: " u-1 ")

        XCTAssertEqual(service.followCalls, [.init(targetUserId: "u-1", follow: true)])
        XCTAssertEqual(model.posts?.items.first?.followed, true)
        XCTAssertFalse(model.followingUserIds.contains("u-1"))
        XCTAssertNil(model.presentationError)
    }

    func testTapPostUserAndTopicRoute() {
        intent.onTapPost(postId: " p-1 ")
        intent.onTapUser(" u-1 ")
        intent.onTapTopic(topicId: " t-2 ", name: " 汽车 ")

        XCTAssertEqual(AppRouter.shared.routeStack, [
            .community(.communityPost(postId: "p-1")),
            .community(.userProfile(userId: "u-1")),
            .community(.communityTopic(topicId: "t-2", name: "汽车"))
        ])
    }

    func testTapTopicWithEmptyIdDoesNothing() {
        intent.onTapTopic(topicId: "   ", name: "汽车")
        XCTAssertTrue(AppRouter.shared.routeStack.isEmpty)
    }

    func testTapTopicWithBlankNameRoutesWithNilName() {
        intent.onTapTopic(topicId: "t-3", name: "   ")
        XCTAssertEqual(AppRouter.shared.routeStack, [.community(.communityTopic(topicId: "t-3", name: nil))])
    }
}
