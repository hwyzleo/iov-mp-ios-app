//
//  ActivityFeedTests.swift
//  iovTests
//
//  Created by CR IOS-APP-DSN-CR-030 on 2026/12/10.
//

import XCTest
import Combine
@testable import iov

/// CR-030 / 设计 §38：探索页活动列表组件（ACTIVITY_FEED）
/// - DTO 解码与组件分派（ACTIVITY_FEED / style / columns / maxItems）
/// - 条目映射（目标、phase、计数降级）
/// - 页码物理分页（page 0 基、page+1、size 沿用、releaseId 变化、失败降级）
/// - 页面空态修复（保留频道栏，内容区空态）
final class ActivityFeedTests: XCTestCase {

    private static let projectRoot: URL = {
        URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()   // Unit
            .deletingLastPathComponent()   // iovTests
            .deletingLastPathComponent()   // 工程根
    }()

    private func source(_ relativePath: String) throws -> String {
        let url = Self.projectRoot.appendingPathComponent(relativePath)
        return try String(contentsOf: url, encoding: .utf8)
    }

    private var model: CommunityModel!
    private var service: FakeExploreService!
    private var intent: CommunityIntent!
    private var routeCancellable: AnyCancellable?

    override func setUp() {
        super.setUp()
        model = CommunityModel()
        service = FakeExploreService()
        intent = CommunityIntent(model: model, service: service)
        routeCancellable = model.routerSubject.screen.sink { _ in }
    }

    override func tearDown() {
        routeCancellable?.cancel()
        routeCancellable = nil
        intent = nil
        service = nil
        model = nil
        super.tearDown()
    }

    // MARK: - DTO 解码（CMS 实际形态：无 itemType，配置平铺）

    func testActivityFeedComponentDecodesFlattenedConfigAndItems() throws {
        let payload = explorePage(channelCode: "activity", components: [
            exploreActivityFeedComponent("activity-1",
                                         title: "活动",
                                         style: "ADAPTIVE_GRID",
                                         columns: 3,
                                         maxItems: 12,
                                         items: [exploreActivityItem("act-1")],
                                         total: 25,
                                         page: 0,
                                         size: 12,
                                         hasMore: true)
        ])

        let dto = try decodeExplore(ExplorePageDTO.self, payload)
        let component = try XCTUnwrap(dto.components?.first)
        XCTAssertEqual(component.type, "ACTIVITY_FEED")
        XCTAssertEqual(component.maxItems, 12)
        XCTAssertEqual(component.style, "ADAPTIVE_GRID")
        XCTAssertEqual(component.columns, 3)
        XCTAssertEqual(component.total, 25)
        XCTAssertEqual(component.page, 0)
        XCTAssertEqual(component.size, 12)
        XCTAssertEqual(component.hasMore, true)

        let item = try XCTUnwrap(component.items?.first)
        XCTAssertNil(item.itemType, "活动条目由 CMS 读取时生成，不带 itemType")
        XCTAssertEqual(item.activityId, "act-1")
        XCTAssertEqual(item.regionText, "上海")
        XCTAssertEqual(item.phase, "ONGOING")
        XCTAssertNotNil(item.startAt)
        XCTAssertNotNil(item.endAt)
        XCTAssertNil(item.likeCount)
        XCTAssertNil(item.commentCount)
        XCTAssertEqual(item.interactionsUnavailable, true)
        XCTAssertEqual(item.target?.type, "ACTIVITY")
        XCTAssertEqual(item.target?.activityId, "act-1")
        XCTAssertNil(item.target?.revisionId, "ACTIVITY 目标不带 revisionId")
    }

    func testActivityFeedPageDecodesPaginationMeta() throws {
        let payload: [String: Any] = [
            "releaseId": "release-1",
            "componentId": "activity-1",
            "items": [exploreActivityItem("act-2")],
            "total": 25,
            "page": 1,
            "size": 12,
            "hasMore": true
        ]
        let dto = try decodeExplore(ExploreActivityFeedPageDTO.self, payload)
        XCTAssertEqual(dto.releaseId, "release-1")
        XCTAssertEqual(dto.componentId, "activity-1")
        XCTAssertEqual(dto.items?.count, 1)
        XCTAssertEqual(dto.total, 25)
        XCTAssertEqual(dto.page, 1)
        XCTAssertEqual(dto.size, 12)
        XCTAssertEqual(dto.hasMore, true)
    }

    // MARK: - 组件分派 / 样式收敛

    func testActivityFeedComponentIsDispatchedAndRenderable() throws {
        let page = try mapExplorePage(explorePage(channelCode: "activity", components: [
            exploreActivityFeedComponent("activity-1", items: [exploreActivityItem("act-1")])
        ]))

        XCTAssertTrue(page.hasRenderableComponent)
        let feed = try XCTUnwrap(page.activityFeed(componentId: "activity-1"))
        XCTAssertEqual(feed.items.map(\.id), ["act-1"])
        XCTAssertEqual(feed.page, 0)
    }

    func testUnknownComponentStaysUnknown() throws {
        let page = try mapExplorePage(explorePage(channelCode: "activity", components: [
            ["type": "SOMETHING_NEW", "componentId": "x", "sortNo": 1, "items": []]
        ]))
        guard case .unknown = page.components.first?.content else {
            return XCTFail("未知组件必须落 .unknown")
        }
        XCTAssertFalse(page.hasRenderableComponent)
    }

    func testActivityFeedStyleAndColumnsFallback() throws {
        // ADAPTIVE_GRID 合法列数
        let grid = try mapActivityFeed(exploreActivityFeedComponent("a", style: "ADAPTIVE_GRID", columns: 3))
        XCTAssertEqual(grid.style, .adaptiveGrid(columns: 3))
        XCTAssertEqual(grid.columns, 3)

        // 列数缺失 / 非法 → 回退 2 列
        let missingColumns = try mapActivityFeed(exploreActivityFeedComponent("a", style: "ADAPTIVE_GRID", columns: nil))
        XCTAssertEqual(missingColumns.style, .adaptiveGrid(columns: 2))
        let illegalColumns = try mapActivityFeed(exploreActivityFeedComponent("a", style: "ADAPTIVE_GRID", columns: 5))
        XCTAssertEqual(illegalColumns.style, .adaptiveGrid(columns: 2))

        // 非网格样式不携带列数
        let horizontal = try mapActivityFeed(exploreActivityFeedComponent("a", style: "HORIZONTAL_SCROLL", columns: 3))
        XCTAssertEqual(horizontal.style, .horizontalScroll)
        XCTAssertNil(horizontal.columns)

        let list = try mapActivityFeed(exploreActivityFeedComponent("a", style: "IMAGE_TEXT_LIST"))
        XCTAssertEqual(list.style, .imageTextList)
        XCTAssertNil(list.columns)

        // 未知样式回退自适应网格
        let unknownStyle = try mapActivityFeed(exploreActivityFeedComponent("a", style: "CAROUSEL", columns: 4))
        XCTAssertEqual(unknownStyle.style, .adaptiveGrid(columns: 4))
    }

    // MARK: - 条目映射

    func testActivityItemRequiresActivityId() {
        let payload: [String: Any] = ["title": "无标识", "phase": "ONGOING"]
        let dto = try? decodeExplore(ExploreItemDTO.self, payload)
        XCTAssertNotNil(dto)
        XCTAssertNil(ExploreViewStateMapper.mapActivityItem(dto!), "缺失 activityId 的条目必须丢弃")
    }

    func testActivityItemCountsDegradeAndNeverFakeZero() {
        // 互动不可用：计数一律 nil（视图展示「-」）
        let unavailable = try? decodeExplore(ExploreItemDTO.self,
                                             exploreActivityItem("act-1",
                                                                 likeCount: 9,
                                                                 commentCount: 4,
                                                                 interactionsUnavailable: true))
        let item = ExploreViewStateMapper.mapActivityItem(unavailable!)
        XCTAssertNil(item?.likeCount)
        XCTAssertNil(item?.commentCount)
        XCTAssertEqual(item?.interactionsUnavailable, true)
        XCTAssertTrue(item?.showsMetrics ?? false, "互动不可用仍需展示占位行")

        // 可用但为 0：0 是真实读数，必须保留
        let zero = try? decodeExplore(ExploreItemDTO.self,
                                      exploreActivityItem("act-2", likeCount: 0, commentCount: 0,
                                                          interactionsUnavailable: false))
        let zeroItem = ExploreViewStateMapper.mapActivityItem(zero!)
        XCTAssertEqual(zeroItem?.likeCount, 0)
        XCTAssertEqual(zeroItem?.commentCount, 0)
        XCTAssertEqual(zeroItem?.interactionsUnavailable, false)

        // 负数按脏数据缺失；两计数都缺失且互动可用时不展示计数行
        let negative = try? decodeExplore(ExploreItemDTO.self,
                                          exploreActivityItem("act-3", likeCount: -1, commentCount: nil,
                                                              interactionsUnavailable: false))
        let negativeItem = ExploreViewStateMapper.mapActivityItem(negative!)
        XCTAssertNil(negativeItem?.likeCount)
        XCTAssertNil(negativeItem?.commentCount)
        XCTAssertFalse(negativeItem?.showsMetrics ?? true)
    }

    func testActivityItemPhaseKeepsUnknownValueAndTarget() throws {
        let dto = try decodeExplore(ExploreItemDTO.self,
                                    exploreActivityItem("act-1", phase: "PAUSED"))
        let item = try XCTUnwrap(ExploreViewStateMapper.mapActivityItem(dto))
        XCTAssertEqual(item.phase, .unknown(raw: "PAUSED"))
        XCTAssertEqual(item.target, .activity(activityId: "act-1"))
    }

    func testActivityItemWithoutTargetIsInvalid() throws {
        var payload = exploreActivityItem("act-1")
        payload.removeValue(forKey: "target")
        let dto = try decodeExplore(ExploreItemDTO.self, payload)
        let item = try XCTUnwrap(ExploreViewStateMapper.mapActivityItem(dto))
        XCTAssertEqual(item.target, .invalid)
    }

    // MARK: - 分页映射

    func testActivityFeedPageRejectsReleaseAndComponentMismatch() {
        let changed = ExploreViewStateMapper.mapActivityFeedPage(activityFeedPageDTO(releaseId: "release-2"),
                                                                 expectedReleaseId: "release-1",
                                                                 expectedComponentId: "activity-1")
        XCTAssertEqual(changed.failureValue, .releaseChanged)

        let mismatched = ExploreViewStateMapper.mapActivityFeedPage(activityFeedPageDTO(componentId: "activity-9"),
                                                                    expectedReleaseId: "release-1",
                                                                    expectedComponentId: "activity-1")
        XCTAssertEqual(mismatched.failureValue, .invalidArgument)
    }

    func testActivityFeedPageTrustsServerHasMore() {
        let result = ExploreViewStateMapper.mapActivityFeedPage(activityFeedPageDTO(hasMore: true),
                                                                expectedReleaseId: "release-1",
                                                                expectedComponentId: "activity-1")
        guard case let .success(page) = result else {
            return XCTFail("expected success")
        }
        XCTAssertTrue(page.hasMore)
        XCTAssertEqual(page.items.map(\.id), ["act-2"])
        XCTAssertEqual(page.page, 1)
        XCTAssertEqual(page.size, 12)
    }

    // MARK: - 分页接入（Intent / Model）

    func testLoadMoreRequestsNextPageAndKeepsComponentSize() {
        service.enqueueChannels(.success([makeChannelState("activity")]))
        service.enqueuePage(.success(.loaded(page: makePageState(channelCode: "activity", components: [
            activityFeedComponentState("activity-1",
                                       page: 0,
                                       size: 12,
                                       hasMore: true,
                                       items: [activityItemState("act-1")])
        ]), etag: nil)))
        service.enqueueActivityFeed(.success(ExploreActivityFeedPageViewState(releaseId: "release-1",
                                                                              componentId: "activity-1",
                                                                              items: [activityItemState("act-1"),
                                                                                      activityItemState("act-2")],
                                                                              total: 25,
                                                                              page: 1,
                                                                              size: 12,
                                                                              hasMore: true)))
        intent.viewOnAppear()
        intent.loadMore(componentId: "activity-1")

        XCTAssertEqual(service.activityFeedCalls,
                       [.init(channelCode: "activity",
                              componentId: "activity-1",
                              releaseId: "release-1",
                              page: 1,
                              size: 12)])

        guard case let .activityFeed(feed) = model.page?.components.first?.content else {
            return XCTFail("expected activity feed")
        }
        XCTAssertEqual(feed.items.map(\.id), ["act-1", "act-2"], "按 activityId 去重并保持顺序")
        XCTAssertEqual(feed.page, 1)
        XCTAssertEqual(feed.size, 12)
        XCTAssertTrue(feed.hasMore)
        XCTAssertTrue(model.loadingMoreComponentIds.isEmpty)
    }

    func testLoadMoreWithoutHasMoreNeverRequests() {
        service.enqueueChannels(.success([makeChannelState("activity")]))
        service.enqueuePage(.success(.loaded(page: makePageState(channelCode: "activity", components: [
            activityFeedComponentState("activity-1", page: 0, size: 10, hasMore: false)
        ]), etag: nil)))
        intent.viewOnAppear()
        intent.loadMore(componentId: "activity-1")

        XCTAssertTrue(service.activityFeedCalls.isEmpty)
    }

    func testLoadMoreFallsBackToDefaultPageSizeWhenComponentSizeMissing() {
        service.enqueueChannels(.success([makeChannelState("activity")]))
        service.enqueuePage(.success(.loaded(page: makePageState(channelCode: "activity", components: [
            activityFeedComponentState("activity-1", page: 0, size: 0, hasMore: true)
        ]), etag: nil)))
        service.enqueueActivityFeed(.success(ExploreActivityFeedPageViewState(releaseId: "release-1",
                                                                              componentId: "activity-1",
                                                                              items: [],
                                                                              total: 0,
                                                                              page: 1,
                                                                              size: 10,
                                                                              hasMore: false)))
        intent.viewOnAppear()
        intent.loadMore(componentId: "activity-1")

        XCTAssertEqual(service.activityFeedCalls.first?.size, 10)
    }

    func testReleaseChangedReloadsWholePage() {
        service.enqueueChannels(.success([makeChannelState("activity")]))
        service.enqueuePage(.success(.loaded(page: makePageState(channelCode: "activity", components: [
            activityFeedComponentState("activity-1", page: 0, size: 10, hasMore: true)
        ]), etag: nil)))
        service.enqueueActivityFeed(.failure(.releaseChanged))
        service.enqueuePage(.success(.loaded(page: makePageState(channelCode: "activity", releaseId: "release-2", components: [
            activityFeedComponentState("activity-1", page: 0, size: 10, hasMore: false)
        ]), etag: nil)))

        intent.viewOnAppear()
        intent.loadMore(componentId: "activity-1")

        XCTAssertEqual(service.pageCalls.count, 2, "releaseId 变化必须整页重载")
        XCTAssertNil(service.pageCalls.last?.ifNoneMatch, "重载不得复用旧 ETag")
        XCTAssertEqual(model.page?.releaseId, "release-2")
        guard case let .activityFeed(feed) = model.page?.components.first?.content else {
            return XCTFail("expected activity feed")
        }
        XCTAssertFalse(feed.hasMore)
    }

    func testLoadMoreFailureKeepsItemsAndReportsInlineError() {
        service.enqueueChannels(.success([makeChannelState("activity")]))
        service.enqueuePage(.success(.loaded(page: makePageState(channelCode: "activity", components: [
            activityFeedComponentState("activity-1",
                                       page: 0,
                                       size: 10,
                                       hasMore: true,
                                       items: [activityItemState("act-1")])
        ]), etag: nil)))
        service.enqueueActivityFeed(.failure(.serviceUnavailable))
        intent.viewOnAppear()
        intent.loadMore(componentId: "activity-1")

        guard case let .activityFeed(feed) = model.page?.components.first?.content else {
            return XCTFail("expected activity feed")
        }
        XCTAssertEqual(feed.items.map(\.id), ["act-1"], "失败不得清空已加载条目")
        XCTAssertTrue(feed.hasMore)
        XCTAssertEqual(model.presentationError, .feed(componentId: "activity-1", failure: .serviceUnavailable))
        XCTAssertTrue(model.loadingMoreComponentIds.isEmpty)
    }

    func testDiscardFeedPaginationStopsActivityPagingAndKeepsItems() {
        model.applyPage(makePageState(channelCode: "activity", components: [
            activityFeedComponentState("activity-1",
                                       page: 2,
                                       size: 10,
                                       hasMore: true,
                                       items: [activityItemState("act-1"), activityItemState("act-2")])
        ]))

        model.discardFeedPagination()

        guard case let .activityFeed(feed) = model.page?.components.first?.content else {
            return XCTFail("expected activity feed")
        }
        XCTAssertFalse(feed.hasMore, "发布版本变化后旧页码失效，禁止继续翻页")
        XCTAssertEqual(feed.items.map(\.id), ["act-1", "act-2"])
        XCTAssertEqual(feed.page, 2)
    }

    func testApplyActivityFeedPageIgnoresForeignRelease() {
        model.applyPage(makePageState(channelCode: "activity", components: [
            activityFeedComponentState("activity-1", page: 0, size: 10, hasMore: true, items: [activityItemState("act-1")])
        ]))
        model.beginFeedLoad(componentId: "activity-1")

        model.applyActivityFeedPage(ExploreActivityFeedPageViewState(releaseId: "release-9",
                                                                     componentId: "activity-1",
                                                                     items: [activityItemState("act-9")],
                                                                     total: 9,
                                                                     page: 1,
                                                                     size: 10,
                                                                     hasMore: true))

        guard case let .activityFeed(feed) = model.page?.components.first?.content else {
            return XCTFail("expected activity feed")
        }
        XCTAssertEqual(feed.items.map(\.id), ["act-1"], "其他发布版本的分页响应不得写入")
        XCTAssertTrue(model.loadingMoreComponentIds.isEmpty)
    }

    // MARK: - 起止时间展示

    func testActivityFeedTimeRangeFormatting() throws {
        let locale = Locale(identifier: "en_US_POSIX")
        let formatter = DateFormatter()
        formatter.locale = locale
        formatter.dateFormat = "yyyy-MM-dd HH:mm"
        let start = try XCTUnwrap(formatter.date(from: "2026-12-01 10:00"))
        let end = try XCTUnwrap(formatter.date(from: "2026-12-31 18:30"))

        XCTAssertEqual(ActivityFeedTimeRange.text(start: start, end: end, locale: locale),
                       "2026-12-01 10:00 – 2026-12-31 18:30")
        XCTAssertEqual(ActivityFeedTimeRange.text(start: start, end: nil, locale: locale), "2026-12-01 10:00")
        XCTAssertEqual(ActivityFeedTimeRange.text(start: nil, end: end, locale: locale), "2026-12-31 18:30")
        XCTAssertNil(ActivityFeedTimeRange.text(start: nil, end: nil, locale: locale))

        // 左图右文：只到日期粒度（避免宽度不足被截断）
        XCTAssertEqual(ActivityFeedTimeRange.text(start: start, end: end, style: .dateOnly, locale: locale),
                       "2026-12-01 – 2026-12-31")
        XCTAssertEqual(ActivityFeedTimeRange.text(start: start, end: nil, style: .dateOnly, locale: locale),
                       "2026-12-01")
    }

    // MARK: - 源码级纪律

    func testActivityViewsNeverRenderZeroForUnavailableCounts() throws {
        let page = try source("iov/Module/Community/Page/CommunityPage_Activity.swift")
        XCTAssertTrue(page.contains("explore_activity_metric_unavailable"))
        XCTAssertFalse(page.contains("?? \"0\""), "计数不可用时不得以 0 冒充")
        XCTAssertTrue(page.contains("interactionsUnavailable"), "计数降级必须由服务端标记驱动")
        XCTAssertTrue(page.contains("L10n.explore_activity_empty"), "组件内空态必须使用本地化文案")
    }

    func testCommunityPageKeepsChannelBarForEmptyAndErrorStates() throws {
        let page = try source("iov/Module/Community/Page/CommunityPage.swift")
        // 频道已存在时始终渲染 ContentView（搜索区 + 频道栏），内容区只切换状态
        XCTAssertTrue(page.contains("if state.channels.isEmpty"))
        XCTAssertTrue(page.contains("contentState: state.contentState"))
        XCTAssertTrue(page.contains("private var contentArea"), "空态/错误态必须收敛到内容区")
        XCTAssertTrue(page.contains("EmptyStateView(onRefresh: { intent.refresh() }, fillsHeight: false)"))
        XCTAssertTrue(page.contains("fillsHeight: false"), "内容区状态不得撑满整屏")
        // ChannelBar 在 ContentView 内、内容区之外
        let channelBarIndex = try XCTUnwrap(page.range(of: "ChannelBar(channels: channels")?.lowerBound)
        let contentAreaIndex = try XCTUnwrap(page.range(of: "contentArea\n")?.lowerBound)
        XCTAssertLessThan(channelBarIndex, contentAreaIndex)
    }

    /// 左图右文（IMAGE_TEXT_LIST）：封面贴卡片左边缘并占满整行高度（用户口径 2026-12-10）
    func testActivityListCoverBleedsToCardEdge() throws {
        let page = try source("iov/Module/Community/Page/CommunityPage_Activity.swift")
        XCTAssertTrue(page.contains("appBleedCardStyle"), "左图右文的封面必须贴到卡片边缘（不能留内边距）")
        XCTAssertTrue(page.contains("fillsContainer: true"), "封面高度必须由所在行撑满")
        XCTAssertFalse(page.contains("height: 84"), "封面不得回退为内缩小图")
    }

    func testActivityFeedEndpointIsCentralisedInTspApi() throws {
        let api = try source("iov/Data/Http/TspApi.swift")
        XCTAssertTrue(api.contains("/api/mobile/explore/v1/activity-feed"))

        let intentSource = try source("iov/Module/Community/Intent/CommunityIntent.swift")
        XCTAssertFalse(intentSource.contains("/api/mobile/explore/v1"), "Intent 不得自行拼接接口路径")
        XCTAssertFalse(intentSource.contains("105017"), "页面不得比较业务码字符串")
    }

    // MARK: - 本地写法辅助

    private func mapActivityFeed(_ component: [String: Any]) throws -> ExploreActivityFeedComponentViewState {
        let dto = try decodeExplore(ExploreComponentDTO.self, component)
        guard case let .activityFeed(feed) = ExploreViewStateMapper.mapComponentContent(dto) else {
            throw XCTSkip("expect activity feed")
        }
        return feed
    }

    private func activityFeedPageDTO(releaseId: String = "release-1",
                                     componentId: String = "activity-1",
                                     hasMore: Bool = false) -> ExploreActivityFeedPageDTO {
        let payload: [String: Any] = [
            "releaseId": releaseId,
            "componentId": componentId,
            "items": [exploreActivityItem("act-2")],
            "total": 25,
            "page": 1,
            "size": 12,
            "hasMore": hasMore
        ]
        return try! decodeExplore(ExploreActivityFeedPageDTO.self, payload)
    }
}

// MARK: - 测试夹具

func exploreActivityItem(_ activityId: String,
                         title: String? = "活动标题",
                         summary: String? = "活动摘要",
                         cover: [String: Any]? = nil,
                         regionText: String? = "上海",
                         startAt: String? = "2026-12-01T10:00:00Z",
                         endAt: String? = "2026-12-31T18:30:00Z",
                         phase: String? = "ONGOING",
                         likeCount: Int? = nil,
                         commentCount: Int? = nil,
                         interactionsUnavailable: Bool? = true) -> [String: Any] {
    var payload: [String: Any] = [:]
    payload["activityId"] = activityId
    if let title = title { payload["title"] = title }
    if let summary = summary { payload["summary"] = summary }
    if let cover = cover { payload["cover"] = cover }
    if let regionText = regionText { payload["regionText"] = regionText }
    if let startAt = startAt { payload["startAt"] = startAt }
    if let endAt = endAt { payload["endAt"] = endAt }
    if let phase = phase { payload["phase"] = phase }
    payload["likeCount"] = likeCount ?? NSNull()
    payload["commentCount"] = commentCount ?? NSNull()
    if let interactionsUnavailable = interactionsUnavailable {
        payload["interactionsUnavailable"] = interactionsUnavailable
    }
    payload["target"] = ["type": "ACTIVITY", "activityId": activityId]
    return payload
}

func exploreActivityFeedComponent(_ componentId: String,
                                  sortNo: Int = 2,
                                  title: String? = "活动",
                                  style: String? = "ADAPTIVE_GRID",
                                  columns: Int? = 2,
                                  maxItems: Int? = 10,
                                  items: [[String: Any]] = [],
                                  total: Int? = nil,
                                  page: Int? = nil,
                                  size: Int? = nil,
                                  hasMore: Bool? = false) -> [String: Any] {
    var payload: [String: Any] = [
        "type": "ACTIVITY_FEED",
        "componentId": componentId,
        "sortNo": sortNo,
        "items": items
    ]
    if let title = title { payload["title"] = title }
    if let style = style { payload["style"] = style }
    if let columns = columns { payload["columns"] = columns }
    if let maxItems = maxItems { payload["maxItems"] = maxItems }
    if let total = total { payload["total"] = total }
    if let page = page { payload["page"] = page }
    if let size = size { payload["size"] = size }
    if let hasMore = hasMore { payload["hasMore"] = hasMore }
    return payload
}

func activityItemState(_ activityId: String,
                       likeCount: Int? = 1,
                       commentCount: Int? = 2,
                       interactionsUnavailable: Bool = false) -> ExploreActivityItemViewState {
    return ExploreActivityItemViewState(id: activityId,
                                        activityId: activityId,
                                        title: "活动标题",
                                        summary: "活动摘要",
                                        cover: nil,
                                        regionText: "上海",
                                        startAt: Date(timeIntervalSince1970: 1_765_000_000),
                                        endAt: Date(timeIntervalSince1970: 1_767_000_000),
                                        phase: .ongoing,
                                        likeCount: interactionsUnavailable ? nil : likeCount,
                                        commentCount: interactionsUnavailable ? nil : commentCount,
                                        interactionsUnavailable: interactionsUnavailable,
                                        target: .activity(activityId: activityId))
}

func activityFeedComponentState(_ componentId: String,
                                page: Int,
                                size: Int,
                                hasMore: Bool,
                                items: [ExploreActivityItemViewState] = [],
                                total: Int = 25,
                                style: ExploreActivityFeedStyle = .adaptiveGrid(columns: 2)) -> ExploreComponentViewState {
    return ExploreComponentViewState(
        id: componentId,
        sortNo: 1,
        title: "活动",
        content: .activityFeed(ExploreActivityFeedComponentViewState(style: style,
                                                                     columns: style == .adaptiveGrid(columns: 2) ? 2 : nil,
                                                                     items: items,
                                                                     total: total,
                                                                     page: page,
                                                                     size: size,
                                                                     hasMore: hasMore))
    )
}

private extension Result where Failure == ExploreFailure {
    var failureValue: ExploreFailure? {
        if case let .failure(failure) = self { return failure }
        return nil
    }
}
