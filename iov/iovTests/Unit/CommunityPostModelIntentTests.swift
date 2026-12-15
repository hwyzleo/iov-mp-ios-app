//
//  CommunityPostModelIntentTests.swift
//  iovTests
//
//  Created by CR IOS-APP-DSN-CR-026 on 2026/12/08.
//

import XCTest
import Combine
@testable import iov

/// §34.7 / §34.8：帖子详情 MVI（详情只请求一次、回复展开分页、发表 / 删除后就地更新）。
final class CommunityPostModelIntentTests: XCTestCase {

    private var model: CommunityPostModel!
    private var service: FakeCommunityService!
    private var intent: CommunityPostIntent!
    private var routes: [CommunityPostRouter.ScreenType] = []
    private var routeCancellable: AnyCancellable?

    override func setUp() {
        super.setUp()
        model = CommunityPostModel()
        service = FakeCommunityService()
        intent = CommunityPostIntent(model: model, postId: "post-1", service: service)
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

    // MARK: - 首屏

    func testDetailLoadsOnce() {
        service.detailResults.append(.success(communityDetailState("post-1",
                                                                   comments: [communityCommentState("c1")],
                                                                   commentTotal: 1)))
        intent.viewOnAppear()
        intent.viewOnAppear()

        XCTAssertEqual(service.detailCalls, ["post-1"])
        XCTAssertEqual(model.contentState, .content)
        XCTAssertEqual(model.detail?.comments.map(\.id), ["c1"])
    }

    func testDetailFailureShowsRetryableError() {
        service.detailResults.append(.failure(.network))
        intent.viewOnAppear()

        XCTAssertEqual(model.contentState, .error(.network))
        XCTAssertNil(model.detail)
    }

    // MARK: - 回复

    func testToggleRepliesLoadsFirstPageOnceAndCaches() {
        model.updateDetail(communityDetailState("post-1",
                                                comments: [communityCommentState("root-1", replyCount: 2)],
                                                commentTotal: 1))
        service.repliesResults.append(.success(communityReplyPage("root-1",
                                                                  items: [communityCommentState("r1", rootId: "root-1")],
                                                                  total: 1,
                                                                  page: 0,
                                                                  size: 20,
                                                                  hasMore: false)))

        intent.toggleReplies(rootId: "root-1")
        XCTAssertTrue(model.expandedReplyRootIds.contains("root-1"))
        XCTAssertEqual(service.repliesCalls, [.init(rootId: "root-1", page: 0, size: 20)])
        XCTAssertEqual(model.replyPages["root-1"]?.items.map(\.id), ["r1"])

        intent.toggleReplies(rootId: "root-1")
        XCTAssertFalse(model.expandedReplyRootIds.contains("root-1"))

        intent.toggleReplies(rootId: "root-1")
        XCTAssertTrue(model.expandedReplyRootIds.contains("root-1"))
        XCTAssertEqual(service.repliesCalls.count, 1, "已缓存的回复不重复请求")
    }

    func testLoadMoreRepliesAppendsAndDeduplicates() {
        model.updateDetail(communityDetailState("post-1",
                                                comments: [communityCommentState("root-1", replyCount: 3)],
                                                commentTotal: 1))
        service.repliesResults.append(.success(communityReplyPage("root-1",
                                                                  items: [communityCommentState("r1", rootId: "root-1")],
                                                                  total: 3,
                                                                  page: 0,
                                                                  size: 2,
                                                                  hasMore: true)))
        intent.toggleReplies(rootId: "root-1")

        service.repliesResults.append(.success(communityReplyPage("root-1",
                                                                  items: [communityCommentState("r1", rootId: "root-1"),
                                                                          communityCommentState("r2", rootId: "root-1")],
                                                                  total: 3,
                                                                  page: 1,
                                                                  size: 2,
                                                                  hasMore: false)))
        intent.loadMoreReplies(rootId: "root-1")

        XCTAssertEqual(model.replyPages["root-1"]?.items.map(\.id), ["r1", "r2"])
        XCTAssertEqual(service.repliesCalls.last, .init(rootId: "root-1", page: 1, size: 20))
        XCTAssertFalse(model.replyPages["root-1"]?.hasMore ?? true)
    }

    // MARK: - 发表

    func testSubmitCommentInsertsRootAndBumpsDisplayedCount() {
        model.updateDetail(communityDetailState("post-1", comments: [], commentTotal: 0, commentCount: 3))
        service.createResults.append(.success(communityCommentState("c-new")))

        intent.submitComment(content: "  你好  ", parentId: nil)

        XCTAssertEqual(service.createCalls, [.init(postId: "post-1", content: "你好", parentId: nil)])
        XCTAssertEqual(model.detail?.comments.map(\.id), ["c-new"])
        XCTAssertEqual(model.displayedCommentCount, 4)
        XCTAssertFalse(model.isSubmitting)
    }

    func testSubmitBlankCommentIsRejectedWithoutRequest() {
        model.updateDetail(communityDetailState("post-1"))

        intent.submitComment(content: "   ", parentId: nil)

        XCTAssertEqual(model.presentationError, .invalidArgument)
        XCTAssertTrue(service.createCalls.isEmpty)
    }

    func testSubmitTooLongCommentIsRejectedWithoutRequest() {
        model.updateDetail(communityDetailState("post-1"))
        let long = String(repeating: "长", count: CommunityPostConstants.maxCommentLength + 1)

        intent.submitComment(content: long, parentId: nil)

        XCTAssertEqual(model.presentationError, .invalidArgument)
        XCTAssertTrue(service.createCalls.isEmpty)
    }

    func testSubmitFailureKeepsDraftStateAndShowsError() {
        model.updateDetail(communityDetailState("post-1", comments: [], commentTotal: 0, commentCount: 3))
        service.createResults.append(.failure(.network))

        intent.submitComment(content: "你好", parentId: nil)

        XCTAssertEqual(model.presentationError, .network)
        XCTAssertFalse(model.isSubmitting)
        XCTAssertTrue(model.detail?.comments.isEmpty ?? false)
        XCTAssertEqual(model.displayedCommentCount, 3)
    }

    func testReplyInsertedIntoLoadedReplyPage() {
        model.updateDetail(communityDetailState("post-1",
                                                comments: [communityCommentState("root-1", replyCount: 1)],
                                                commentTotal: 1))
        service.repliesResults.append(.success(communityReplyPage("root-1",
                                                                  items: [communityCommentState("r1", rootId: "root-1")],
                                                                  total: 1,
                                                                  page: 0,
                                                                  size: 20,
                                                                  hasMore: false)))
        intent.toggleReplies(rootId: "root-1")

        service.createResults.append(.success(communityCommentState("r2", rootId: "root-1")))
        intent.submitComment(content: "回复", parentId: "root-1")

        XCTAssertEqual(model.replyPages["root-1"]?.items.map(\.id), ["r1", "r2"])
        XCTAssertTrue(model.expandedReplyRootIds.contains("root-1"))
        XCTAssertEqual(model.displayedCommentCount, 4)
    }

    // MARK: - 删除

    func testDeleteCommentRemovesRootCommentAndBumpsCount() {
        model.updateDetail(communityDetailState("post-1",
                                                comments: [communityCommentState("c1"), communityCommentState("c2")],
                                                commentTotal: 2,
                                                commentCount: 3))
        service.deleteResults.append(.success(()))

        intent.deleteComment(commentId: "c1")

        XCTAssertEqual(service.deleteCalls, ["c1"])
        XCTAssertEqual(model.detail?.comments.map(\.id), ["c2"])
        XCTAssertEqual(model.displayedCommentCount, 2)
        XCTAssertTrue(model.deletingCommentIds.isEmpty)
    }

    func testDeleteFailureKeepsComment() {
        model.updateDetail(communityDetailState("post-1",
                                                comments: [communityCommentState("c1")],
                                                commentTotal: 1,
                                                commentCount: 3))
        service.deleteResults.append(.failure(.forbidden))

        intent.deleteComment(commentId: "c1")

        XCTAssertEqual(model.presentationError, .forbidden)
        XCTAssertEqual(model.detail?.comments.map(\.id), ["c1"])
        XCTAssertEqual(model.displayedCommentCount, 3)
    }

    func testUnauthorizedDeleteSurfacesFailure() {
        model.updateDetail(communityDetailState("post-1",
                                                comments: [communityCommentState("c1")],
                                                commentTotal: 1))
        service.deleteResults.append(.failure(.unauthorized))

        intent.deleteComment(commentId: "c1")

        XCTAssertEqual(model.presentationError, .unauthorized)
    }

    // MARK: - 路由

    func testTapGroupRoutes() {
        intent.onTapGroup(groupId: "group-1")
        XCTAssertEqual(routes, [.communityGroup(groupId: "group-1")])
    }

    // MARK: - 详情作者关注 / 取关（CR-034）

    func testFollowInDetailUsesServerStateAndUpdatesHeader() {
        service.detailResults.append(.success(communityDetailState("post-1")))
        intent.viewOnAppear()
        service.followResults = [.success(CommunityFollowResultViewState(followed: true, followerCount: 9))]

        intent.onTapFollow(userId: " u-1 ")

        XCTAssertEqual(service.followCalls, [.init(targetUserId: "u-1", follow: true)])
        XCTAssertEqual(model.detail?.post.followed, true, "回写详情头部关注态")
        XCTAssertEqual(service.detailCalls.count, 1, "不重拉详情（避免浏览量累加）")
        XCTAssertNil(model.presentationError)
        XCTAssertFalse(model.followingUserIds.contains("u-1"))
    }

    func testUnfollowInDetailUsesCurrentFollowedState() {
        let followedPost = communityPostState("post-1", followed: true)
        service.detailResults.append(.success(CommunityPostDetailViewState(post: followedPost,
                                                                           comments: [],
                                                                           commentTotal: 0,
                                                                           commentPage: 0,
                                                                           commentSize: 20)))
        intent.viewOnAppear()
        service.followResults = [.success(CommunityFollowResultViewState(followed: false, followerCount: 8))]

        intent.onTapFollow(userId: "u-1")

        XCTAssertEqual(service.followCalls, [.init(targetUserId: "u-1", follow: false)], "已关注状态点击走取关")
        XCTAssertEqual(model.detail?.post.followed, false)
    }

    func testFollowInDetailInFlightIsDeduplicated() {
        service.detailResults.append(.success(communityDetailState("post-1")))
        intent.viewOnAppear()
        service.defersFollowCompletion = true
        service.followResults = [.success(CommunityFollowResultViewState(followed: true, followerCount: 9))]

        intent.onTapFollow(userId: "u-1")
        intent.onTapFollow(userId: "u-1")

        XCTAssertEqual(service.followCalls.count, 1, "在途时防重复请求")
        XCTAssertTrue(model.followingUserIds.contains("u-1"))

        service.flushFollow()

        XCTAssertFalse(model.followingUserIds.contains("u-1"))
        XCTAssertEqual(model.detail?.post.followed, true)
    }

    func testFollowInDetailFailureShowsBannerAndKeepsState() {
        service.detailResults.append(.success(communityDetailState("post-1")))
        intent.viewOnAppear()
        service.followResults = [.failure(.serviceUnavailable)]

        intent.onTapFollow(userId: "u-1")

        XCTAssertEqual(model.presentationError, .serviceUnavailable)
        XCTAssertNotEqual(model.detail?.post.followed, true, "失败不改写关注态")
    }
}
