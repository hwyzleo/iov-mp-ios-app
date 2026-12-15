//
//  CommunityUserProfileModelIntentTests.swift
//  iovTests
//
//  Created by CR IOS-APP-DSN-CR-034 on 2026/12/12.
//

import XCTest
import Combine
@testable import iov

/// §42.8：他人主页 MVI（头部 + 帖子分页 + 关注 / 取关 + 不可见态 + 迟到响应丢弃）。
final class CommunityUserProfileModelIntentTests: XCTestCase {

    private var model: CommunityUserProfileModel!
    private var service: FakeCommunityService!
    private var intent: CommunityUserProfileIntent!
    private var sessionExpiryCount = 0
    private var routes: [CommunityUserProfileRouter.ScreenType] = []
    private var routeCancellable: AnyCancellable?

    override func setUp() {
        super.setUp()
        model = CommunityUserProfileModel()
        service = FakeCommunityService()
        sessionExpiryCount = 0
        intent = CommunityUserProfileIntent(model: model,
                                            userId: "u-1",
                                            service: service,
                                            sessionExpiryHandler: { [unowned self] in self.sessionExpiryCount += 1 })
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

    func testFirstScreenLoadsProfileAndPosts() {
        service.profileResults = [.success(commUserProfileState(userId: "u-1", followed: false))]
        service.userPostsResults = [.success(commUserPostsState(userId: "u-1", postIds: ["p1", "p2"]))]

        intent.viewOnAppear()

        XCTAssertEqual(service.profileCalls, ["u-1"])
        XCTAssertEqual(service.userPostsCalls.map(\.userId), ["u-1"])
        XCTAssertEqual(service.userPostsCalls.first?.page, 0)
        XCTAssertEqual(model.contentState, .content)
        XCTAssertEqual(model.profile?.nickname, "昵称")
        XCTAssertEqual(model.posts.map(\.postId), ["p1", "p2"])
    }

    func testViewOnAppearRunsOnlyOnce() {
        stubSuccessfulFirstScreen()
        intent.viewOnAppear()
        intent.viewOnAppear()

        XCTAssertEqual(service.profileCalls.count, 1, "重复出现不重复请求")
        XCTAssertEqual(service.userPostsCalls.count, 1)
    }

    func testInvisibleProfileShowsInvisibleStateWithoutFakeContent() {
        service.profileResults = [.success(.invisible(userId: "u-1"))]
        service.userPostsResults = [.success(commUserPostsState(userId: "u-1", postIds: ["p1"]))]

        intent.viewOnAppear()

        XCTAssertEqual(model.contentState, .invisible)
        XCTAssertNil(model.profile)
        XCTAssertTrue(model.posts.isEmpty, "不可见时不渲染任何帖子")
    }

    func testProfileFailureShowsRetryableError() {
        service.profileResults = [.failure(.network)]
        service.userPostsResults = [.success(commUserPostsState(userId: "u-1", postIds: []))]

        intent.viewOnAppear()

        XCTAssertEqual(model.contentState, .error(.network))
        XCTAssertNil(model.profile)
    }

    func testPostsFailureKeepsHeaderWithBanner() {
        service.profileResults = [.success(commUserProfileState(userId: "u-1"))]
        service.userPostsResults = [.failure(.network)]

        intent.viewOnAppear()

        XCTAssertEqual(model.contentState, .content, "主页头部可用即进入内容态")
        XCTAssertEqual(model.bannerError, .network)
        XCTAssertTrue(model.posts.isEmpty)
    }

    func testUnauthorizedProfileTriggersSessionExpiry() {
        service.profileResults = [.failure(.unauthorized)]
        service.userPostsResults = [.success(commUserPostsState(userId: "u-1", postIds: []))]

        intent.viewOnAppear()

        XCTAssertEqual(sessionExpiryCount, 1)
        XCTAssertEqual(model.contentState, .error(.unauthorized))
    }

    func testEmptyUserIdShowsErrorWithoutRequest() {
        let model = CommunityUserProfileModel()
        let intent = CommunityUserProfileIntent(model: model, userId: "   ", service: service)
        intent.viewOnAppear()

        XCTAssertEqual(model.contentState, .error(.invalidArgument))
        XCTAssertTrue(service.profileCalls.isEmpty)
        XCTAssertTrue(service.userPostsCalls.isEmpty)
    }

    func testRetryReloadsFirstScreen() {
        service.profileResults = [.failure(.network), .success(commUserProfileState(userId: "u-1"))]
        service.userPostsResults = [.success(commUserPostsState(userId: "u-1", postIds: [])),
                                    .success(commUserPostsState(userId: "u-1", postIds: ["p1"]))]

        intent.viewOnAppear()
        intent.retry()

        XCTAssertEqual(model.contentState, .content)
        XCTAssertEqual(model.posts.map(\.postId), ["p1"])
        XCTAssertEqual(service.profileCalls.count, 2)
    }

    // MARK: - 关注 / 取关

    func testFollowSuccessWritesServerConfirmation() {
        stubSuccessfulFirstScreen()
        intent.viewOnAppear()
        service.followResults = [.success(CommunityFollowResultViewState(followed: true, followerCount: 42))]

        intent.follow()

        XCTAssertEqual(service.followCalls, [.init(targetUserId: "u-1", follow: true)])
        XCTAssertEqual(model.profile?.followed, true)
        XCTAssertEqual(model.profile?.followerCount, 42, "粉丝数以服务端返回为准")
        XCTAssertFalse(model.isSubmittingFollow)
    }

    func testUnfollowSuccessWritesServerConfirmation() {
        service.profileResults = [.success(commUserProfileState(userId: "u-1", followerCount: 8, followed: true))]
        service.userPostsResults = [.success(commUserPostsState(userId: "u-1", postIds: []))]
        intent.viewOnAppear()
        service.followResults = [.success(CommunityFollowResultViewState(followed: false, followerCount: 7))]

        intent.unfollow()

        XCTAssertEqual(service.followCalls, [.init(targetUserId: "u-1", follow: false)])
        XCTAssertEqual(model.profile?.followed, false)
        XCTAssertEqual(model.profile?.followerCount, 7)
    }

    func testFollowIsHiddenForSelfProfile() {
        service.profileResults = [.success(commUserProfileState(userId: "u-1", isSelf: true))]
        service.userPostsResults = [.success(commUserPostsState(userId: "u-1", postIds: []))]
        intent.viewOnAppear()

        intent.follow()

        XCTAssertTrue(service.followCalls.isEmpty, "本人主页不发送关注请求")
    }

    func testFollowSkippedWhenAlreadyFollowing() {
        service.profileResults = [.success(commUserProfileState(userId: "u-1", followed: true))]
        service.userPostsResults = [.success(commUserPostsState(userId: "u-1", postIds: []))]
        intent.viewOnAppear()

        intent.follow()

        XCTAssertTrue(service.followCalls.isEmpty, "状态一致时不发无意义请求")
    }

    func testFollowInFlightIsDeduplicated() {
        stubSuccessfulFirstScreen()
        intent.viewOnAppear()
        service.defersFollowCompletion = true
        service.followResults = [.success(CommunityFollowResultViewState(followed: true, followerCount: 9))]

        intent.follow()
        intent.follow()

        XCTAssertEqual(service.followCalls.count, 1, "在途时防重复触发")
        XCTAssertTrue(model.isSubmittingFollow)

        service.flushFollow()

        XCTAssertFalse(model.isSubmittingFollow)
        XCTAssertEqual(model.profile?.followed, true)
    }

    func testFollowFailureKeepsStateAndShowsBanner() {
        stubSuccessfulFirstScreen()
        intent.viewOnAppear()
        service.followResults = [.failure(.serviceUnavailable)]

        intent.follow()

        XCTAssertEqual(model.profile?.followed, false, "失败不本地改写关注态")
        XCTAssertEqual(model.bannerError, .serviceUnavailable)
        XCTAssertFalse(model.isSubmittingFollow)
    }

    func testFollowUnauthorizedTriggersSessionExpiry() {
        stubSuccessfulFirstScreen()
        intent.viewOnAppear()
        service.followResults = [.failure(.unauthorized)]

        intent.follow()

        XCTAssertEqual(sessionExpiryCount, 1)
        XCTAssertEqual(model.profile?.followed, false)
    }

    // MARK: - 分页

    func testLoadMoreAppendsWithDeduplication() {
        service.profileResults = [.success(commUserProfileState(userId: "u-1"))]
        service.userPostsResults = [.success(commUserPostsState(userId: "u-1",
                                                                postIds: ["p1", "p2"],
                                                                total: 4,
                                                                page: 0,
                                                                size: 2,
                                                                hasMore: true)),
                                    .success(commUserPostsState(userId: "u-1",
                                                                postIds: ["p2", "p3"],
                                                                total: 4,
                                                                page: 1,
                                                                size: 2,
                                                                hasMore: true))]
        intent.viewOnAppear()

        intent.onLoadMore()

        XCTAssertEqual(service.userPostsCalls.map(\.page), [0, 1])
        XCTAssertEqual(model.posts.map(\.postId), ["p1", "p2", "p3"], "翻页重叠按 postId 去重")
        XCTAssertEqual(model.currentPage, 1)
        XCTAssertTrue(model.hasMorePosts)
    }

    func testLoadMoreSkippedWhenNoMore() {
        stubSuccessfulFirstScreen()
        intent.viewOnAppear()

        intent.onLoadMore()

        XCTAssertEqual(service.userPostsCalls.count, 1, "hasMore=false 时零请求")
    }

    func testLoadMoreFailureShowsBannerAndKeepsItems() {
        service.profileResults = [.success(commUserProfileState(userId: "u-1"))]
        service.userPostsResults = [.success(commUserPostsState(userId: "u-1",
                                                                postIds: ["p1"],
                                                                total: 3,
                                                                page: 0,
                                                                size: 1,
                                                                hasMore: true)),
                                    .failure(.network)]
        intent.viewOnAppear()

        intent.onLoadMore()

        XCTAssertEqual(model.posts.map(\.postId), ["p1"])
        XCTAssertEqual(model.bannerError, .network)
    }

    // MARK: - 迟到响应

    func testLateFollowAfterReloadIsDiscarded() {
        stubSuccessfulFirstScreen()
        intent.viewOnAppear()
        service.defersFollowCompletion = true
        service.followResults = [.success(CommunityFollowResultViewState(followed: true, followerCount: 99))]
        intent.follow()

        // 重载（代次递增）后迟到的关注响应不得回写页面
        service.profileResults = [.success(commUserProfileState(userId: "u-1", followerCount: 4, followed: false))]
        service.userPostsResults = [.success(commUserPostsState(userId: "u-1", postIds: []))]
        intent.retry()
        service.flushFollow()

        XCTAssertEqual(model.profile?.followed, false)
        XCTAssertEqual(model.profile?.followerCount, 4)
    }

    func testLateLoadMoreAfterReloadIsDiscarded() {
        service.profileResults = [.success(commUserProfileState(userId: "u-1"))]
        service.userPostsResults = [.success(commUserPostsState(userId: "u-1",
                                                                postIds: ["p1"],
                                                                total: 3,
                                                                page: 0,
                                                                size: 1,
                                                                hasMore: true))]
        intent.viewOnAppear()

        service.defersUserPostsCompletion = true
        service.userPostsResults = [.success(commUserPostsState(userId: "u-1",
                                                                postIds: ["p2"],
                                                                total: 3,
                                                                page: 1,
                                                                size: 1,
                                                                hasMore: true))]
        intent.onLoadMore()

        service.defersUserPostsCompletion = false
        service.profileResults = [.success(commUserProfileState(userId: "u-1"))]
        service.userPostsResults = [.success(commUserPostsState(userId: "u-1", postIds: ["p9"]))]
        intent.retry()

        service.flushUserPosts()

        XCTAssertEqual(model.posts.map(\.postId), ["p9"], "旧分页响应不得追加到新页面")
    }

    // MARK: - 路由

    func testTapPostRoutesToDetail() {
        intent.onTapPost(" p1 ")
        intent.onTapPost("   ")

        XCTAssertEqual(routes, [.communityPost(postId: "p1")])
    }

    func testDismissBannerClearsError() {
        service.profileResults = [.success(commUserProfileState(userId: "u-1"))]
        service.userPostsResults = [.failure(.network)]
        intent.viewOnAppear()
        XCTAssertNotNil(model.bannerError)

        intent.onDismissBanner()

        XCTAssertNil(model.bannerError)
    }

    // MARK: - Helpers

    private func stubSuccessfulFirstScreen() {
        service.profileResults = [.success(commUserProfileState(userId: "u-1"))]
        service.userPostsResults = [.success(commUserPostsState(userId: "u-1",
                                                                postIds: ["p1"],
                                                                total: 1,
                                                                page: 0,
                                                                size: 20,
                                                                hasMore: false))]
    }
}
