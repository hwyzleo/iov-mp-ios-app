//
//  ActivityModelIntentTests.swift
//  iovTests
//
//  Created by CR IOS-APP-DSN-CR-027 on 2026/12/09.
//

import XCTest
@testable import iov

/// §35.5 / §35.6：活动详情 MVI（详情 + 计数 + 评论分页、先审后发、点赞、降级与登录前后置）。
final class ActivityModelIntentTests: XCTestCase {

    private var model: CommunityActivityModel!
    private var exploreService: FakeExploreService!
    private var communityService: FakeCommunityService!
    private var intent: CommunityActivityIntent!

    override func setUp() {
        super.setUp()
        model = CommunityActivityModel()
        exploreService = FakeExploreService()
        communityService = FakeCommunityService()
        intent = CommunityActivityIntent(model: model,
                                         activityId: "act-1",
                                         exploreService: exploreService,
                                         communityService: communityService)
    }

    override func tearDown() {
        intent = nil
        communityService = nil
        exploreService = nil
        model = nil
        super.tearDown()
    }

    // MARK: - 首屏

    func testFirstLoadRequestsDetailStatAndComments() {
        exploreService.enqueueActivity(.success(activityDetailState()))
        communityService.statResults.append(.success(activityStatState()))
        communityService.commentsPageResults.append(.success(activityCommentsPageState(page: 0,
                                                                                      items: [activityCommentState("c1")],
                                                                                      total: 1)))

        intent.viewOnAppear()
        intent.viewOnAppear()

        XCTAssertEqual(exploreService.activityCalls, ["act-1"])
        XCTAssertEqual(communityService.statCalls.count, 1)
        XCTAssertEqual(communityService.bizCommentsCalls, [.init(bizType: "ACTIVITY", bizId: "act-1", page: 0, size: 20)])
        XCTAssertEqual(model.contentState, .content)
        XCTAssertEqual(model.comments.map(\.id), ["c1"])
        XCTAssertEqual(model.displayedLikeCount, 5)
        XCTAssertEqual(model.displayedCommentCount, 4)
    }

    func testDetailFailureShowsRetryableErrorAndRetryReloads() {
        exploreService.enqueueActivity(.failure(.network))
        intent.viewOnAppear()

        XCTAssertEqual(model.contentState, .error(.network))
        XCTAssertNil(model.detail)

        exploreService.enqueueActivity(.success(activityDetailState()))
        communityService.statResults.append(.success(activityStatState()))
        communityService.commentsPageResults.append(.success(activityCommentsPageState(page: 0, items: [], total: 0)))
        intent.retry()

        XCTAssertEqual(model.contentState, .content)
        XCTAssertNotNil(model.detail)
    }

    func testStatFailureFallsBackToCMSDetailCounts() {
        exploreService.enqueueActivity(.success(activityDetailState(likeCount: 3,
                                                                   commentCount: 2,
                                                                   interactionsUnavailable: true)))
        // statResults 为空 → 替身返回 invalidResponse，Intent 静默保留 CMS 详情口径
        communityService.commentsPageResults.append(.success(activityCommentsPageState(page: 0, items: [], total: 0)))

        intent.viewOnAppear()

        XCTAssertNil(model.interaction)
        XCTAssertEqual(model.displayedLikeCount, 3)
        XCTAssertEqual(model.displayedCommentCount, 2)
        XCTAssertFalse(model.displayedLiked)
    }

    func testStatSwitchesOverrideCMSDetailButNilFallsBack() {
        exploreService.enqueueActivity(.success(activityDetailState(commentable: true, likeable: false)))
        communityService.statResults.append(.success(activityStatState(commentable: nil, likeable: true)))
        communityService.commentsPageResults.append(.success(activityCommentsPageState(page: 0, items: [], total: 0)))

        intent.viewOnAppear()

        XCTAssertTrue(model.canLike, "stat 非空开关覆盖 CMS 详情")
        XCTAssertTrue(model.canComment, "stat 为 nil 时回退 CMS 详情")
    }

    // MARK: - 评论分页

    func testLoadMoreCommentsAppendsAndDeduplicates() {
        exploreService.enqueueActivity(.success(activityDetailState()))
        communityService.statResults.append(.success(activityStatState()))
        communityService.commentsPageResults.append(.success(activityCommentsPageState(page: 0,
                                                                                      items: [activityCommentState("c1"),
                                                                                              activityCommentState("c2")],
                                                                                      total: 25)))
        intent.viewOnAppear()
        XCTAssertTrue(model.commentsHasMore)

        communityService.commentsPageResults.append(.success(activityCommentsPageState(page: 1,
                                                                                      items: [activityCommentState("c2"),
                                                                                              activityCommentState("c3")],
                                                                                      total: 25)))
        intent.loadMoreComments()

        XCTAssertEqual(communityService.bizCommentsCalls.map(\.page), [0, 1])
        XCTAssertEqual(model.comments.map(\.id), ["c1", "c2", "c3"])
        XCTAssertEqual(model.commentsPage, 1)
    }

    func testCommentsFailureKeepsDetailAndRetriesSeparately() {
        exploreService.enqueueActivity(.success(activityDetailState()))
        communityService.statResults.append(.success(activityStatState()))
        communityService.commentsPageResults.append(.failure(.network))
        intent.viewOnAppear()

        XCTAssertEqual(model.contentState, .content)
        XCTAssertEqual(model.commentsError, .network)
        XCTAssertTrue(model.comments.isEmpty)

        communityService.commentsPageResults.append(.success(activityCommentsPageState(page: 0,
                                                                                      items: [activityCommentState("c1")],
                                                                                      total: 1)))
        intent.retryComments()

        XCTAssertNil(model.commentsError)
        XCTAssertEqual(model.comments.map(\.id), ["c1"])
    }

    // MARK: - 回复

    func testToggleRepliesLoadsFirstPageOnce() {
        exploreService.enqueueActivity(.success(activityDetailState()))
        communityService.statResults.append(.success(activityStatState()))
        communityService.commentsPageResults.append(.success(activityCommentsPageState(page: 0,
                                                                                      items: [activityCommentState("root-1", replyCount: 2)],
                                                                                      total: 1)))
        intent.viewOnAppear()

        communityService.repliesResults.append(.success(communityReplyPage("root-1",
                                                                          items: [activityCommentState("r1", parentId: "root-1")],
                                                                          total: 1,
                                                                          page: 0,
                                                                          size: 20,
                                                                          hasMore: false)))
        intent.toggleReplies(rootId: "root-1")

        XCTAssertTrue(model.expandedReplyRootIds.contains("root-1"))
        XCTAssertEqual(communityService.repliesCalls, [.init(rootId: "root-1", page: 0, size: 20)])
        XCTAssertEqual(model.replyPages["root-1"]?.items.map(\.id), ["r1"])

        intent.toggleReplies(rootId: "root-1")
        intent.toggleReplies(rootId: "root-1")
        XCTAssertEqual(communityService.repliesCalls.count, 1, "已缓存的回复不重复请求")
    }

    // MARK: - 发表 / 删除

    func testSubmitCommentInsertsPendingAndRefreshesStat() {
        exploreService.enqueueActivity(.success(activityDetailState(commentCount: 2)))
        communityService.statResults.append(.success(activityStatState(likeCount: 5, commentCount: 2)))
        communityService.commentsPageResults.append(.success(activityCommentsPageState(page: 0,
                                                                                      items: [activityCommentState("c1")],
                                                                                      total: 1)))
        intent.viewOnAppear()

        communityService.bizCreateResults.append(.success(activityCommentState("c-new",
                                                                             userId: "u-1",
                                                                             status: "PENDING")))
        communityService.statResults.append(.success(activityStatState(likeCount: 5, commentCount: 2)))
        intent.submitComment(content: "待审评论", parentId: nil)

        XCTAssertEqual(communityService.bizCreateCalls, [.init(bizType: "ACTIVITY",
                                                               bizId: "act-1",
                                                               content: "待审评论",
                                                               parentId: nil)])
        XCTAssertEqual(model.comments.map(\.id), ["c-new", "c1"])
        XCTAssertEqual(model.comments.first?.status, "PENDING")
        XCTAssertEqual(communityService.statCalls.count, 2, "写成功后重拉互动计数")
        XCTAssertEqual(model.displayedCommentCount, 2, "PENDING 不计入可见评论数")
        XCTAssertFalse(model.isSubmitting)
    }

    func testSubmitCommentRejectsEmptyAndOversizedContent() {
        model.updateDetail(activityDetailState())

        intent.submitComment(content: "   ", parentId: nil)
        XCTAssertEqual(model.presentationError, .invalidArgument)

        intent.dismissPresentationError()
        intent.submitComment(content: String(repeating: "a", count: 501), parentId: nil)
        XCTAssertEqual(model.presentationError, .invalidArgument)
        XCTAssertTrue(communityService.bizCreateCalls.isEmpty)
    }

    func testSubmitReplyAppendsToRootReplies() {
        exploreService.enqueueActivity(.success(activityDetailState()))
        communityService.statResults.append(.success(activityStatState()))
        communityService.commentsPageResults.append(.success(activityCommentsPageState(page: 0,
                                                                                      items: [activityCommentState("root-1", replyCount: 1)],
                                                                                      total: 1)))
        intent.viewOnAppear()

        communityService.repliesResults.append(.success(communityReplyPage("root-1",
                                                                          items: [activityCommentState("r1", parentId: "root-1")],
                                                                          total: 1,
                                                                          page: 0,
                                                                          size: 20,
                                                                          hasMore: false)))
        intent.toggleReplies(rootId: "root-1")

        communityService.bizCreateResults.append(.success(activityCommentState("r-new",
                                                                             parentId: "root-1",
                                                                             status: "PENDING")))
        communityService.statResults.append(.success(activityStatState()))
        intent.submitComment(content: "回复内容", parentId: "root-1")

        XCTAssertEqual(communityService.bizCreateCalls.first?.parentId, "root-1")
        XCTAssertEqual(model.replyPages["root-1"]?.items.map(\.id), ["r1", "r-new"])
        XCTAssertTrue(model.expandedReplyRootIds.contains("root-1"))
    }

    func testDeleteCommentRemovesAndRefreshesStat() {
        exploreService.enqueueActivity(.success(activityDetailState()))
        communityService.statResults.append(.success(activityStatState()))
        communityService.commentsPageResults.append(.success(activityCommentsPageState(page: 0,
                                                                                      items: [activityCommentState("c1"),
                                                                                              activityCommentState("c2")],
                                                                                      total: 2)))
        intent.viewOnAppear()

        communityService.deleteResults.append(.success(()))
        communityService.statResults.append(.success(activityStatState(commentCount: 1)))
        intent.deleteComment(commentId: "c1")

        XCTAssertEqual(communityService.deleteCalls, ["c1"])
        XCTAssertEqual(model.comments.map(\.id), ["c2"])
        XCTAssertEqual(communityService.statCalls.count, 2)
        XCTAssertEqual(model.displayedCommentCount, 1)
    }

    // MARK: - 点赞

    func testToggleLikeAndUnlikeFollowsCurrentState() {
        exploreService.enqueueActivity(.success(activityDetailState()))
        communityService.statResults.append(.success(activityStatState(likeCount: 5, liked: false)))
        communityService.commentsPageResults.append(.success(activityCommentsPageState(page: 0, items: [], total: 0)))
        intent.viewOnAppear()

        communityService.likeResults.append(.success(CommunityLikeResultViewState(liked: true, likeCount: 6)))
        intent.toggleLike()

        XCTAssertEqual(communityService.likeCalls, [.init(liked: true, targetType: "ACTIVITY", targetId: "act-1")])
        XCTAssertTrue(model.displayedLiked)
        XCTAssertEqual(model.displayedLikeCount, 6)

        communityService.likeResults.append(.success(CommunityLikeResultViewState(liked: false, likeCount: 5)))
        intent.toggleLike()

        XCTAssertEqual(communityService.likeCalls.last, .init(liked: false, targetType: "ACTIVITY", targetId: "act-1"))
        XCTAssertFalse(model.displayedLiked)
        XCTAssertEqual(model.displayedLikeCount, 5)
    }

    func testLikeBlockedWhenLikeableIsFalse() {
        exploreService.enqueueActivity(.success(activityDetailState(likeable: false)))
        communityService.statResults.append(.success(activityStatState(likeable: false)))
        communityService.commentsPageResults.append(.success(activityCommentsPageState(page: 0, items: [], total: 0)))
        intent.viewOnAppear()

        XCTAssertFalse(model.canLike)
        intent.toggleLike()

        XCTAssertEqual(model.presentationError, .forbidden)
        XCTAssertTrue(communityService.likeCalls.isEmpty)
    }

    // MARK: - 先审后发标记

    func testPendingBadgeOnlyForOwner() {
        let pending = activityCommentState("c1", userId: "u-1", status: "PENDING")
        XCTAssertTrue(pending.showsPendingBadge(currentUserId: "u-1"))
        XCTAssertFalse(pending.showsPendingBadge(currentUserId: "u-2"))
        XCTAssertFalse(pending.showsPendingBadge(currentUserId: nil))

        let visible = activityCommentState("c2", userId: "u-1", status: "VISIBLE")
        XCTAssertFalse(visible.showsPendingBadge(currentUserId: "u-1"))
    }
}
