//
//  CommunitySearchModelIntentTests.swift
//  iovTests
//
//  Created by CR IOS-APP-DSN-CR-031 on 2026/12/11.
//

import XCTest
import Combine
@testable import iov

/// TC-031-4：搜索页 MVI（提交 / 分域分页 / 关键词变化重载 / 降级 / 跳转 / 历史）。
final class CommunitySearchModelIntentTests: XCTestCase {

    private var model: CommunitySearchModel!
    private var service: FakeExploreService!
    private var intent: CommunitySearchIntent!
    private var historyStore: ExploreSearchHistoryStore!
    private var defaults: UserDefaults!
    private var suiteName: String!
    private var defaultsToClean: UserDefaults?
    private var routes: [CommunitySearchRouter.ScreenType] = []
    private var routeCancellable: AnyCancellable?

    override func setUp() {
        super.setUp()
        model = CommunitySearchModel()
        service = FakeExploreService()
        (defaults, suiteName) = makeTemporaryUserDefaults()
        defaultsToClean = defaults
        historyStore = ExploreSearchHistoryStore(defaults: defaults, storageKey: "history")
        intent = CommunitySearchIntent(model: model, service: service, historyStore: historyStore)
        routes = []
        routeCancellable = model.routerSubject.screen.sink { [weak self] screen in
            self?.routes.append(screen)
        }
    }

    override func tearDown() {
        if let suiteName = suiteName {
            defaultsToClean?.removePersistentDomain(forName: suiteName)
        }
        routeCancellable?.cancel()
        routeCancellable = nil
        intent = nil
        historyStore = nil
        service = nil
        model = nil
        super.tearDown()
    }

    // MARK: - 历史

    func testViewOnAppearLoadsLocalHistoryWithoutRequest() {
        historyStore.record("露营")
        historyStore.record("雪地")

        intent.viewOnAppear()

        XCTAssertEqual(model.history, ["雪地", "露营"])
        XCTAssertTrue(service.searchCalls.isEmpty)
        XCTAssertEqual(model.contentState, .idle)
    }

    func testClearHistoryEmptiesStoreAndState() {
        historyStore.record("露营")
        intent.viewOnAppear()

        intent.clearHistory()

        XCTAssertTrue(model.history.isEmpty)
        XCTAssertTrue(historyStore.load().isEmpty)
    }

    // MARK: - 提交

    func testSubmitLoadsFiveDomainsAndRecordsHistory() {
        service.enqueueSearch(.success(makeSearchViewState(keyword: "露营",
                                                           posts: makeSearchPage([makeSearchPostItem("p1")], hasMore: true))))

        intent.submit(keyword: "  露营  ")

        XCTAssertEqual(model.submittedKeyword, "露营")
        XCTAssertEqual(model.query, "露营")
        XCTAssertEqual(model.contentState, .content)
        XCTAssertEqual(model.domains?.posts.items.map(\.id), ["p1"])
        XCTAssertEqual(model.history.first, "露营")
        XCTAssertEqual(service.searchCalls.count, 1)
        XCTAssertEqual(service.searchCalls.first?.keyword, "露营")
        XCTAssertEqual(service.searchCalls.first?.pages, allZeroPages())
        XCTAssertEqual(service.searchCalls.first?.sizes, allDefaultSizes())
    }

    func testBlankKeywordShowsHintWithoutRequest() {
        intent.submit(keyword: "   ")

        XCTAssertTrue(model.isKeywordInvalid)
        XCTAssertTrue(service.searchCalls.isEmpty)
        XCTAssertEqual(model.contentState, .idle)
    }

    func testOverlongKeywordShowsHintWithoutRequest() {
        intent.submit(keyword: String(repeating: "长",
                                      count: RealExploreService.searchKeywordMaxLength + 1))

        XCTAssertTrue(model.isKeywordInvalid)
        XCTAssertTrue(service.searchCalls.isEmpty)
    }

    func testTypingResetsKeywordInvalidHint() {
        intent.submit(keyword: "")
        XCTAssertTrue(model.isKeywordInvalid)

        intent.updateQuery("露营")

        XCTAssertFalse(model.isKeywordInvalid)
        XCTAssertEqual(model.query, "露营")
    }

    // MARK: - 关键词变化

    func testKeywordChangeDiscardsInFlightResponse() {
        service.holdSearch = true
        intent.submit(keyword: "A")
        intent.submit(keyword: "B")
        XCTAssertEqual(service.searchCalls.map(\.keyword), ["A", "B"])

        // 旧关键词的响应迟到：不得覆盖新搜索
        service.completeHeldSearch(.success(makeSearchViewState(keyword: "A",
                                                                posts: makeSearchPage([makeSearchPostItem("old")]))))
        XCTAssertEqual(model.contentState, .loading)
        XCTAssertNil(model.domains)

        intent.selectTab(.posts)
        service.completeHeldSearch(.success(makeSearchViewState(keyword: "B",
                                                                posts: makeSearchPage([makeSearchPostItem("new")]))))
        XCTAssertEqual(model.contentState, .content)
        XCTAssertEqual(model.domains?.posts.items.map(\.id), ["new"])
        // Tab 选择不被响应重置
        XCTAssertEqual(model.selectedTab, .posts)
    }

    func testEchoedKeywordMismatchIsTolerated() {
        // CR-031 缺陷修复：回显 keyword 可能被网关二次编码 / 规范化，不得据此判整页失败；
        // 新鲜度由代次 + currentKeyword 保证（见设计 §39.11）
        service.enqueueSearch(.success(makeSearchViewState(keyword: "%E9%9C%B2%E8%90%A5",
                                                           posts: makeSearchPage([makeSearchPostItem("p1")]))))

        intent.submit(keyword: "露营")

        XCTAssertEqual(model.contentState, .content)
        XCTAssertEqual(model.domains?.posts.items.map(\.id), ["p1"])
        XCTAssertNil(model.presentationError)
    }

    // MARK: - 分域分页

    func testLoadMorePostsUsesNextPageAndDeduplicates() {
        service.enqueueSearch(.success(makeSearchViewState(
            keyword: "露营",
            posts: makeSearchPage([makeSearchPostItem("p1"), makeSearchPostItem("p2")],
                                  total: 3, page: 0, size: 10, hasMore: true)
        )))
        intent.submit(keyword: "露营")
        intent.selectTab(.posts)

        service.enqueueSearch(.success(makeSearchViewState(
            keyword: "露营",
            posts: makeSearchPage([makeSearchPostItem("p2"), makeSearchPostItem("p3")],
                                  total: 3, page: 1, size: 10, hasMore: false)
        )))
        intent.loadMore()

        XCTAssertEqual(service.searchCalls.count, 2)
        XCTAssertEqual(service.searchCalls[1].pages, [.posts: 1])
        XCTAssertEqual(service.searchCalls[1].sizes, [.posts: 10])
        XCTAssertEqual(model.domains?.posts.items.map(\.id), ["p1", "p2", "p3"])
        XCTAssertFalse(model.domains?.posts.hasMore ?? true)
        XCTAssertEqual(model.domains?.posts.page, 1)
        XCTAssertTrue(model.loadingMoreTabs.isEmpty)
    }

    func testLoadMoreWithoutHasMoreSendsNoRequest() {
        service.enqueueSearch(.success(makeSearchViewState(keyword: "露营",
                                                           posts: makeSearchPage([makeSearchPostItem("p1")],
                                                                                 hasMore: false))))
        intent.submit(keyword: "露营")
        intent.selectTab(.posts)

        intent.loadMore()

        XCTAssertEqual(service.searchCalls.count, 1)
    }

    func testLoadMoreIsIgnoredOnAllTab() {
        service.enqueueSearch(.success(makeSearchViewState(keyword: "露营",
                                                           posts: makeSearchPage([makeSearchPostItem("p1")],
                                                                                 hasMore: true))))
        intent.submit(keyword: "露营")

        intent.loadMore()

        XCTAssertEqual(service.searchCalls.count, 1)
    }

    func testLoadMoreIsBlockedWhileLoading() {
        service.enqueueSearch(.success(makeSearchViewState(keyword: "露营",
                                                           posts: makeSearchPage([makeSearchPostItem("p1")],
                                                                                 hasMore: true))))
        intent.submit(keyword: "露营")
        intent.selectTab(.posts)

        service.holdSearch = true
        service.enqueueSearch(.success(makeSearchViewState(keyword: "露营")))
        intent.loadMore()
        intent.loadMore()

        XCTAssertEqual(service.searchCalls.count, 2)
        service.completeHeldSearch(.success(makeSearchViewState(keyword: "露营")))
    }

    func testLoadMoreFailureKeepsItemsAndSetsPresentationError() {
        service.enqueueSearch(.success(makeSearchViewState(keyword: "露营",
                                                           posts: makeSearchPage([makeSearchPostItem("p1")],
                                                                                 hasMore: true))))
        intent.submit(keyword: "露营")
        intent.selectTab(.posts)

        service.enqueueSearch(.failure(.network))
        intent.loadMore()

        XCTAssertEqual(model.domains?.posts.items.map(\.id), ["p1"])
        XCTAssertEqual(model.presentationError, .network)
        XCTAssertTrue(model.loadingMoreTabs.isEmpty)
    }

    func testLoadMoreActivitiesUsesActivitiesDomain() {
        service.enqueueSearch(.success(makeSearchViewState(
            keyword: "露营",
            activities: makeSearchPage([makeSearchActivityItem("a1")], hasMore: true)
        )))
        intent.submit(keyword: "露营")
        intent.selectTab(.activities)

        service.enqueueSearch(.success(makeSearchViewState(
            keyword: "露营",
            activities: makeSearchPage([makeSearchActivityItem("a2")], page: 1, hasMore: false)
        )))
        intent.loadMore()

        XCTAssertEqual(service.searchCalls.last?.pages, [.activities: 1])
        XCTAssertEqual(model.domains?.activities.items.map(\.id), ["a1", "a2"])
    }

    // MARK: - 空态 / 降级

    func testAllDomainsEmptyShowsEmptyState() {
        service.enqueueSearch(.success(makeSearchViewState(keyword: "露营")))

        intent.submit(keyword: "露营")

        XCTAssertEqual(model.contentState, .empty)
        XCTAssertEqual(model.domains?.posts.items.count, 0)
    }

    func testUnavailableDomainKeepsContentStateAndFlag() {
        service.enqueueSearch(.success(makeSearchViewState(
            keyword: "露营",
            posts: makeSearchPage([ExplorePostItemViewState](), unavailable: true),
            users: makeSearchPage([makeSearchUserItem("u1")])
        )))

        intent.submit(keyword: "露营")

        XCTAssertEqual(model.contentState, .content)
        XCTAssertTrue(model.domains?.posts.unavailable ?? false)
        XCTAssertEqual(model.domains?.users.items.count, 1)
    }

    func testFirstPageFailureShowsErrorAndRetryReusesKeyword() {
        service.enqueueSearch(.failure(.serviceUnavailable))
        intent.submit(keyword: "露营")
        XCTAssertEqual(model.contentState, .error(.serviceUnavailable))

        service.enqueueSearch(.success(makeSearchViewState(keyword: "露营",
                                                           users: makeSearchPage([makeSearchUserItem("u1")]))))
        intent.retry()

        XCTAssertEqual(model.contentState, .content)
        XCTAssertEqual(service.searchCalls.map(\.keyword), ["露营", "露营"])
    }

    // MARK: - 跳转

    func testOnTapResultRoutesPostGroupAndActivity() {
        intent.onTapResult(target: .post(postId: "p1"))
        intent.onTapResult(target: .group(groupId: "g1"))
        intent.onTapResult(target: .activity(activityId: "a1"))

        XCTAssertEqual(routes, [
            .communityPost(postId: "p1"),
            .communityGroup(groupId: "g1"),
            .activity(activityId: "a1")
        ])
    }

    func testOnTapInvalidTargetShowsPresentationError() {
        intent.onTapResult(target: .invalid)

        XCTAssertTrue(routes.isEmpty)
        XCTAssertEqual(model.presentationError, .invalidTarget)
    }

    func testDismissPresentationErrorClearsIt() {
        service.enqueueSearch(.success(makeSearchViewState(keyword: "露营",
                                                           users: makeSearchPage([makeSearchUserItem("u1")]))))
        intent.submit(keyword: "露营")
        intent.onTapResult(target: .invalid)
        XCTAssertNotNil(model.presentationError)

        intent.dismissPresentationError()

        XCTAssertNil(model.presentationError)
    }

    // MARK: - 辅助

    private func allZeroPages() -> [ExploreSearchDomain: Int] {
        var pages: [ExploreSearchDomain: Int] = [:]
        for domain in ExploreSearchDomain.allCases { pages[domain] = 0 }
        return pages
    }

    private func allDefaultSizes() -> [ExploreSearchDomain: Int] {
        var sizes: [ExploreSearchDomain: Int] = [:]
        for domain in ExploreSearchDomain.allCases { sizes[domain] = RealExploreService.searchPageSize }
        return sizes
    }

    // MARK: - 帖子结果作者关注态（CR-034）

    func testApplyFollowResultUpdatesPostResultInPlace() {
        model.applySearch(makeSearchViewState(posts: makeSearchPage([makeSearchPostItem("p1")])))

        model.beginFollow(userId: "u1")
        XCTAssertTrue(model.followingUserIds.contains("u1"))

        model.applyFollowResult(userId: "u1", followed: true)

        XCTAssertEqual(model.domains?.posts.items.first?.followed, true, "只回写该卡片的关注态")
        model.endFollow(userId: "u1")
        XCTAssertFalse(model.followingUserIds.contains("u1"))
        XCTAssertEqual(model.domains?.posts.items.first?.postId, "p1", "结果条目本身不被替换")
    }
}
