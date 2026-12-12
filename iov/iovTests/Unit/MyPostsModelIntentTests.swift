//
//  MyPostsModelIntentTests.swift
//  iovTests
//
//  Created by CR IOS-APP-DSN-CR-033 on 2026/12/11.
//

import XCTest
import Combine
@testable import iov

/// CR-033：「我发布的帖子」MVI（首屏 / 分页去重 / 迟到响应 / 空态 / 错误态 / 登录门禁 / 入口分发）。
final class MyPostsModelIntentTests: XCTestCase {

    private var model: MyPostsModel!
    private var service: FakeCommunityService!
    private var intent: MyPostsIntent!
    private var userId: String?
    private var sessionExpiryCount = 0
    private var routes: [MyPostsRouter.ScreenType] = []
    private var routeCancellable: AnyCancellable?

    override func setUp() {
        super.setUp()
        model = MyPostsModel()
        service = FakeCommunityService()
        userId = "u-1"
        sessionExpiryCount = 0
        intent = MyPostsIntent(model: model,
                               service: service,
                               userIdProvider: { [unowned self] in self.userId },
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

    func testFirstScreenLoadsFirstPageOnce() {
        service.userPostsResults.append(.success(postsState(items: ["p1"], total: 21, hasMore: true)))
        intent.viewOnAppear()
        intent.viewOnAppear()

        XCTAssertEqual(service.userPostsCalls, [.init(userId: "u-1", page: 0, size: MyPostsTypes.Paging.pageSize)])
        XCTAssertEqual(model.contentState, .content)
        XCTAssertEqual(model.items.map(\.postId), ["p1"])
        XCTAssertTrue(model.hasMore)
        XCTAssertEqual(model.currentPage, 0)
    }

    func testEmptyPageShowsEmptyContent() {
        service.userPostsResults.append(.success(postsState(items: [], total: 0, hasMore: false)))
        intent.viewOnAppear()

        XCTAssertEqual(model.contentState, .content)
        XCTAssertTrue(model.items.isEmpty)
        XCTAssertFalse(model.hasMore)
    }

    func testFirstPageFailureShowsErrorAndRetryRecovers() {
        service.userPostsResults.append(.failure(.network))
        intent.viewOnAppear()

        XCTAssertEqual(model.contentState, .error(.network))

        service.userPostsResults.append(.success(postsState(items: ["p1"], total: 1, hasMore: false)))
        intent.onRetry()

        XCTAssertEqual(model.contentState, .content)
        XCTAssertEqual(model.items.map(\.postId), ["p1"])
        XCTAssertEqual(service.userPostsCalls.map(\.page), [0, 0])
    }

    func testUnauthorizedFailureTriggersSessionExpiry() {
        service.userPostsResults.append(.failure(.unauthorized))
        intent.viewOnAppear()

        XCTAssertEqual(model.contentState, .error(.unauthorized))
        XCTAssertEqual(sessionExpiryCount, 1)
    }

    func testMissingUserIdSkipsRequestAndHandlesSessionExpiry() {
        userId = "   "
        intent.viewOnAppear()

        XCTAssertTrue(service.userPostsCalls.isEmpty, "缺 userId 必须零请求")
        XCTAssertEqual(model.contentState, .error(.unauthorized))
        XCTAssertEqual(sessionExpiryCount, 1)
    }

    func testRefreshFailureKeepsContentAndShowsBanner() {
        service.userPostsResults.append(.success(postsState(items: ["p1"], total: 1, hasMore: false)))
        intent.viewOnAppear()

        service.userPostsResults.append(.failure(.serviceUnavailable))
        intent.onRefresh()

        XCTAssertEqual(model.contentState, .content, "已有内容不因刷新失败被清空")
        XCTAssertEqual(model.items.map(\.postId), ["p1"])
        XCTAssertEqual(model.bannerError, .serviceUnavailable)

        intent.onDismissBanner()
        XCTAssertNil(model.bannerError)
    }

    func testRefreshSuccessReplacesItems() {
        service.userPostsResults.append(.success(postsState(items: ["p1", "p2"], total: 2, hasMore: false)))
        intent.viewOnAppear()

        service.userPostsResults.append(.success(postsState(items: ["p3"], total: 1, hasMore: false)))
        intent.onRefresh()

        XCTAssertEqual(model.items.map(\.postId), ["p3"], "刷新是整页替换，不追加")
        XCTAssertEqual(service.userPostsCalls.map(\.page), [0, 0])
    }

    // MARK: - 分页

    func testLoadMoreAppendsNextPageAndDeduplicates() {
        service.userPostsResults.append(.success(postsState(items: ["p1", "p2"], total: 4, hasMore: true)))
        intent.viewOnAppear()

        service.userPostsResults.append(.success(postsState(items: ["p2", "p3"],
                                                           total: 4,
                                                           page: 1,
                                                           hasMore: false)))
        intent.onLoadMore()

        XCTAssertEqual(service.userPostsCalls.map(\.page), [0, 1])
        XCTAssertEqual(model.items.map(\.postId), ["p1", "p2", "p3"], "重叠条目按 postId 去重")
        XCTAssertEqual(model.currentPage, 1)
        XCTAssertFalse(model.hasMore)
    }

    func testLoadMoreStopsWhenNoMore() {
        service.userPostsResults.append(.success(postsState(items: ["p1"], total: 1, hasMore: false)))
        intent.viewOnAppear()

        intent.onLoadMore()

        XCTAssertEqual(service.userPostsCalls.count, 1, "hasMore=false 时零请求")
    }

    func testLoadMoreIsIgnoredWhileInFlight() {
        service.userPostsResults.append(.success(postsState(items: ["p1"], total: 30, hasMore: true)))
        intent.viewOnAppear()

        model.setLoadingMore(true)
        intent.onLoadMore()

        XCTAssertEqual(service.userPostsCalls.count, 1, "加载中防重复请求")
    }

    func testLoadMoreFailureShowsBannerAndKeepsList() {
        service.userPostsResults.append(.success(postsState(items: ["p1"], total: 30, hasMore: true)))
        intent.viewOnAppear()

        service.userPostsResults.append(.failure(.network))
        intent.onLoadMore()

        XCTAssertEqual(model.items.map(\.postId), ["p1"])
        XCTAssertEqual(model.bannerError, .network)
        XCTAssertFalse(model.isLoadingMore)
    }

    func testLoadMoreUnauthorizedTriggersSessionExpiry() {
        service.userPostsResults.append(.success(postsState(items: ["p1"], total: 30, hasMore: true)))
        intent.viewOnAppear()

        service.userPostsResults.append(.failure(.unauthorized))
        intent.onLoadMore()

        XCTAssertEqual(sessionExpiryCount, 1)
        XCTAssertEqual(model.bannerError, .unauthorized)
    }

    // MARK: - 迟到响应 / 上下文

    func testStaleLoadMoreResponseIsDiscardedAfterRefresh() {
        service.userPostsResults.append(.success(postsState(items: ["p1"], total: 30, hasMore: true)))
        intent.viewOnAppear()

        service.defersUserPostsCompletion = true
        service.userPostsResults.append(.success(postsState(items: ["stale"], total: 30, page: 1, hasMore: false)))
        intent.onLoadMore()

        service.userPostsResults.append(.success(postsState(items: ["fresh"], total: 1, hasMore: false)))
        intent.onRefresh()

        // 先回刷新（新代次），再回旧分页（旧代次应被丢弃）
        service.flushUserPosts(at: 1)
        service.flushUserPosts(at: 0)

        XCTAssertEqual(model.items.map(\.postId), ["fresh"])
        XCTAssertEqual(model.currentPage, 0)
        XCTAssertFalse(model.isLoadingMore)
    }

    func testResponseForDifferentUserIsDiscarded() {
        service.userPostsResults.append(.success(postsState(items: ["p1"], total: 30, hasMore: true)))
        intent.viewOnAppear()

        service.defersUserPostsCompletion = true
        service.userPostsResults.append(.success(postsState(items: ["other"], total: 30, page: 1, hasMore: false)))
        intent.onLoadMore()

        userId = "u-2"
        service.flushUserPosts()

        XCTAssertEqual(model.items.map(\.postId), ["p1"], "账号变化后旧响应不得追加")
    }

    func testDuplicateRetryWhileFirstPageInFlightIsIgnored() {
        service.defersUserPostsCompletion = true
        service.userPostsResults.append(.success(postsState(items: ["p1"], total: 1, hasMore: false)))
        intent.viewOnAppear()
        intent.onRetry()

        XCTAssertEqual(service.userPostsCalls.count, 1, "首屏在途时重试不得重复发请求")

        service.flushUserPosts()
        XCTAssertEqual(model.contentState, .content)
        XCTAssertEqual(model.items.map(\.postId), ["p1"])
    }

    // MARK: - 路由

    func testTapPostRoutesToCommunityPostDetail() {
        intent.onTapPost("p1")

        guard case let .communityPost(postId)? = routes.first else {
            XCTFail("应路由到社区帖子详情：\(routes)")
            return
        }
        XCTAssertEqual(postId, "p1")
    }

    func testTapBlankPostDoesNotRoute() {
        intent.onTapPost("   ")

        XCTAssertTrue(routes.isEmpty)
    }

    // MARK: - 「我的」页入口分发

    func testMyPageEntryRoutesToMyPosts() {
        let myModel = MyModel()
        var screens: [MyRouter.ScreenType] = []
        let cancellable = myModel.routerSubject.screen.sink { screens.append($0) }
        defer { cancellable.cancel() }

        let myIntent = MyIntent(model: myModel)
        myIntent.onTapMyPosts()

        guard case .myPosts? = screens.first else {
            XCTFail("「发布」统计入口应路由到 .myPosts：\(screens)")
            return
        }
    }

    // MARK: - Helpers

    private func postsState(items: [String],
                            total: Int,
                            page: Int = 0,
                            hasMore: Bool) -> CommunityUserPostsViewState {
        communityUserPostsState("u-1",
                                items: items.map { communityPostState($0) },
                                total: total,
                                page: page,
                                size: MyPostsTypes.Paging.pageSize,
                                hasMore: hasMore)
    }
}
