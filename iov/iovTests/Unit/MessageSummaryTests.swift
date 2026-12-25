//
//  MessageSummaryTests.swift
//  iovTests
//
//  Created by hwyz_leo on 2026/12/25.
//
//  修复回归：「我的」页消息中心未读数与最新消息标题改从 UMR 拉取；
//  以及消息卡片整卡可点、点击反馈与无障碍源码纪律。
//

import RealmSwift
import XCTest
@testable import iov

/// 覆盖：
/// - 成功覆盖未读总数 + 最新消息标题（2 个 UMR 请求，pageSize=1、不筛选分类/游标）；
/// - 未读 0 跳过 /page 并清空旧标题；未读 0 + 历史标题展示「暂无新消息」；0→>0 重新拉取标题；
/// - 失败保留旧值且不改变页面状态；
/// - 未登录零请求；
/// - 「我的」页 onAppear、消息中心返回/已读/全部已读/删除均触发摘要刷新；
/// - 单飞 + 在途期间尾随刷新不丢失；
/// - 账号切换 / 登出后迟到响应丢弃；
/// - 消息卡片整卡可点、AppCardButtonStyle 与无障碍源码约束。
final class MessageSummaryTests: XCTestCase {

    private struct Backup {
        var userId: String
        var sessionId: String
        var nickname: String
        var avatar: String
        var followingCount: Int
        var followerCount: Int
        var postCount: Int
        var collectionCount: Int
        var unreadMsgCount: Int
        var latestMsgTitle: String
    }

    private var backup: Backup?
    private var previousLoginState: Bool = false

    override func setUp() {
        super.setUp()
        AuthEnvironment.shared.sessionRepository.clearSession()
        StubURLProtocol.reset()
        previousLoginState = AppGlobalState.shared.isLogin
        prepareUser()
    }

    override func tearDown() {
        restoreUser()
        AppGlobalState.shared.isLogin = previousLoginState
        StubURLProtocol.reset()
        super.tearDown()
    }

    // MARK: - 全链路：UMR 未读数 + 第一页标题

    func testRefreshAppliesUnreadCountAndLatestTitleFromUMR() {
        StubURLProtocol.handler = { [weak self] request in
            self?.messageResponse(for: request,
                                  unreadTotal: 5,
                                  items: [messageItemJSON(100, title: "最新消息")])
                ?? .json(messageEnvelope(code: "100004"), status: 404)
        }
        let revisionBefore = UserProfileStore.shared.revision

        let result = runLoader(makeIntegrationLoader())

        XCTAssertEqual(try? result.get(), MessageSummary(unreadCount: 5, latestTitle: "最新消息"))
        let snapshot = UserManager.snapshot()
        XCTAssertEqual(snapshot?.unreadMsgCount, 5)
        XCTAssertEqual(snapshot?.latestMsgTitle, "最新消息")

        let paths = StubURLProtocol.requests.compactMap { $0.url?.path }
        XCTAssertEqual(paths, ["/api/mobile/message/v1/unread-count", "/api/mobile/message/v1/page"])
        let pageRequest = StubURLProtocol.requests.last
        XCTAssertEqual(messageQueryItems(pageRequest?.url)["pageSize"], "1")
        XCTAssertNil(messageQueryItems(pageRequest?.url)["cursor"])
        XCTAssertNil(messageQueryItems(pageRequest?.url)["categoryCode"],
                     "摘要取全局最新消息，不得携带分类筛选")

        waitForMainPublish()
        XCTAssertGreaterThan(UserProfileStore.shared.revision, revisionBefore,
                             "摘要成功后必须发布资料变更，供「我的」页重绘")
    }

    func testZeroUnreadSkipsPageAndClearsHistoricalTitle() {
        StubURLProtocol.handler = { [weak self] request in
            if request.url?.path == "/api/mobile/message/v1/unread-count" {
                return .json(messageEnvelope(data: messageUnreadPayload(total: 0, categories: [])))
            }
            if request.url?.path == "/api/mobile/message/v1/page" {
                return .json(messageEnvelope(data: messagePagePayload(items: [
                    messageItemJSON(77, title: "历史消息标题", read: true)
                ])))
            }
            return self?.messageResponse(for: request, unreadTotal: 0, items: [])
                ?? .json(messageEnvelope(code: "100004"), status: 404)
        }

        let result = runLoader(makeIntegrationLoader())

        XCTAssertEqual(try? result.get(), MessageSummary(unreadCount: 0, latestTitle: ""))
        let snapshot = UserManager.snapshot()
        XCTAssertEqual(snapshot?.unreadMsgCount, 0)
        XCTAssertEqual(snapshot?.latestMsgTitle, "", "未读 0 时清空旧标题（展示层忽略历史标题）")
        let paths = StubURLProtocol.requests.compactMap { $0.url?.path }
        XCTAssertEqual(paths, ["/api/mobile/message/v1/unread-count"],
                       "未读 0 时无需再请求 /page 获取标题")
    }

    func testZeroToPositiveUnreadFetchesLatestTitle() {
        let service = MessageSummaryStubService()
        service.unreadResult = .success(makeMessageUnread(total: 0, categories: [:]))
        service.pageResult = .success(makeMessagePage([makeMessageItem(messageId: 1, title: "历史标题", read: true)]))
        var applied: [MessageSummary] = []
        let loader = MessageSummaryLoader(service: service,
                                          userIdProvider: { "user-1" },
                                          apply: { applied.append($0); return true },
                                          log: { _ in })

        XCTAssertEqual(try? runLoader(loader).get(), MessageSummary(unreadCount: 0, latestTitle: ""))
        XCTAssertTrue(service.pageCalls.isEmpty, "未读 0 不得请求 /page")

        service.unreadResult = .success(makeMessageUnread(total: 4, categories: [:]))
        service.pageResult = .success(makeMessagePage([makeMessageItem(messageId: 2, title: "新的未读标题")]))
        XCTAssertEqual(try? runLoader(loader).get(),
                       MessageSummary(unreadCount: 4, latestTitle: "新的未读标题"))
        XCTAssertEqual(service.pageCalls.count, 1, "未读 0→>0 必须补拉最新标题")
        XCTAssertEqual(service.pageCalls.first?.pageSize, 1)
        XCTAssertEqual(applied, [MessageSummary(unreadCount: 0, latestTitle: ""),
                                 MessageSummary(unreadCount: 4, latestTitle: "新的未读标题")])
    }

    func testMessageCardDisplayedTitleFollowsUnreadRule() {
        let zeroWithHistory = UserProfileSnapshot(unreadMsgCount: 0, latestMsgTitle: "历史消息标题")
        XCTAssertNil(zeroWithHistory.displayedMsgTitle, "未读 0 时无论是否有历史消息都显示暂无新消息")

        let unreadWithTitle = UserProfileSnapshot(unreadMsgCount: 3, latestMsgTitle: "新消息标题")
        XCTAssertEqual(unreadWithTitle.displayedMsgTitle, "新消息标题")

        let unreadBlankTitle = UserProfileSnapshot(unreadMsgCount: 3, latestMsgTitle: "  ")
        XCTAssertNil(unreadBlankTitle.displayedMsgTitle, "未读 >0 但标题为空仍回落暂无新消息")

        let unreadEmptyTitle = UserProfileSnapshot(unreadMsgCount: 1, latestMsgTitle: "")
        XCTAssertNil(unreadEmptyTitle.displayedMsgTitle)

        let trimmedTitle = UserProfileSnapshot(unreadMsgCount: 1, latestMsgTitle: "  标题  ")
        XCTAssertEqual(trimmedTitle.displayedMsgTitle, "标题")
    }

    // MARK: - 失败静默降级：保留旧值

    func testUnreadFailurePreservesPreviousSummary() {
        StubURLProtocol.handler = { _ in
            StubURLProtocol.StubResponse(status: 500,
                                         body: Data("<html>oops</html>".utf8),
                                         headers: ["Content-Type": "text/html"])
        }

        let result = runLoader(makeIntegrationLoader())

        XCTAssertNotNil(result.failureValue)
        assertPreviousSummaryPreserved()
        XCTAssertEqual(StubURLProtocol.requests.count, 1, "未读数失败后不再请求分页")
    }

    func testPageFailurePreservesPreviousSummary() {
        StubURLProtocol.handler = { request in
            if request.url?.path == "/api/mobile/message/v1/unread-count" {
                return .json(messageEnvelope(data: messageUnreadPayload(total: 5, categories: [("SYSTEM", 5)])))
            }
            if request.url?.path == "/api/mobile/message/v1/page" {
                return .json(messageEnvelope(code: "100004", message: "记录不存在"))
            }
            return .json(messageEnvelope(code: "100004"), status: 404)
        }

        let result = runLoader(makeIntegrationLoader())

        XCTAssertEqual(result.failureValue, .notFound)
        assertPreviousSummaryPreserved()
        XCTAssertEqual(StubURLProtocol.requests.count, 2)
    }

    // MARK: - 未登录零请求

    func testLoaderWithoutUserIdMakesNoRequests() {
        let service = MessageSummaryStubService()
        var applied: [MessageSummary] = []
        let loader = MessageSummaryLoader(service: service,
                                          userIdProvider: { nil },
                                          apply: { applied.append($0); return true },
                                          log: { _ in })
        var failure: MessageError?
        let started = loader.refresh { result in
            failure = result.failureValue
        }

        XCTAssertFalse(started)
        XCTAssertEqual(service.unreadCallCount, 0)
        XCTAssertTrue(service.pageCalls.isEmpty)
        XCTAssertTrue(applied.isEmpty)
        XCTAssertEqual(failure, .unauthorized)
        XCTAssertTrue(StubURLProtocol.requests.isEmpty)
    }

    func testLoaderWithBlankUserIdMakesNoRequests() {
        let service = MessageSummaryStubService()
        let loader = MessageSummaryLoader(service: service,
                                          userIdProvider: { "   " },
                                          apply: { _ in true },
                                          log: { _ in })

        XCTAssertFalse(loader.refresh())
        XCTAssertEqual(service.unreadCallCount, 0)
        XCTAssertTrue(service.pageCalls.isEmpty)
        XCTAssertTrue(StubURLProtocol.requests.isEmpty)
    }

    func testMyIntentLoggedOutMakesNoRequests() {
        AppGlobalState.shared.isLogin = false
        let service = MessageSummaryStubService()
        let loader = MessageSummaryLoader(service: service,
                                          userIdProvider: { "user-1" },
                                          apply: { _ in true },
                                          log: { _ in })
        let model = MyModel()
        let intent = MyIntent(model: model,
                              communityProfileLoader: makeSilentCommunityLoader(),
                              messageSummaryLoader: loader)

        intent.viewOnAppear()

        XCTAssertEqual(service.unreadCallCount, 0)
        XCTAssertTrue(service.pageCalls.isEmpty)
        XCTAssertTrue(StubURLProtocol.requests.isEmpty)
        if case .notLogin = model.contentState {} else {
            XCTFail("未登录不得进入登录态")
        }
        assertPreviousSummaryPreserved()
    }

    // MARK: - 「我的」页触发

    func testMyIntentRefreshesMessageSummaryOnAppear() {
        AppGlobalState.shared.isLogin = true
        StubURLProtocol.handler = { [weak self] request in
            self?.messageResponse(for: request,
                                  unreadTotal: 4,
                                  items: [messageItemJSON(200, title: "新消息")])
                ?? .json(messageEnvelope(code: "100004"), status: 404)
        }
        let model = MyModel()
        let intent = MyIntent(model: model,
                              communityProfileLoader: makeSilentCommunityLoader(),
                              messageSummaryLoader: makeIntegrationLoader())

        intent.viewOnAppear()

        waitUntil {
            let snapshot = UserManager.snapshot()
            return snapshot?.unreadMsgCount == 4 && snapshot?.latestMsgTitle == "新消息"
        }
        let snapshot = UserManager.snapshot()
        XCTAssertEqual(snapshot?.unreadMsgCount, 4)
        XCTAssertEqual(snapshot?.latestMsgTitle, "新消息")
        let paths = StubURLProtocol.requests.compactMap { $0.url?.path }
        XCTAssertEqual(paths, ["/api/mobile/message/v1/unread-count", "/api/mobile/message/v1/page"])
        if case .login = model.contentState {} else {
            XCTFail("摘要成功不得改变页面状态")
        }
    }

    func testMyIntentFailureKeepsOldSummaryAndPageState() {
        AppGlobalState.shared.isLogin = true
        let service = MessageSummaryStubService()
        service.unreadResult = .failure(.network)
        var applied = false
        let loader = MessageSummaryLoader(service: service,
                                          userIdProvider: { "user-1" },
                                          apply: { _ in applied = true; return true },
                                          log: { _ in })
        let model = MyModel()
        let intent = MyIntent(model: model,
                              communityProfileLoader: makeSilentCommunityLoader(),
                              messageSummaryLoader: loader)

        intent.viewOnAppear()

        XCTAssertEqual(service.unreadCallCount, 1)
        XCTAssertTrue(service.pageCalls.isEmpty)
        XCTAssertFalse(applied, "失败不得覆盖本地摘要")
        assertPreviousSummaryPreserved()
        if case .login = model.contentState {} else {
            XCTFail("摘要失败必须静默降级，不得把页面切成错误态")
        }
    }

    // MARK: - 消息中心动作 / 返回触发摘要刷新

    func testMessageCenterMutationsAndLeaveTriggerSummaryRefresh() {
        let service = MessageStubService()
        service.pageHandler = { _, _ in .success(makeMessagePage([makeMessageItem(messageId: 1)])) }
        var refreshCount = 0
        let model = MyMessageModel()
        let gate = FakeMessageLoginGate(isLoggedIn: true)
        let intent = MyMessageIntent(model: model,
                                     service: service,
                                     loginGate: gate,
                                     refreshMessageSummary: { refreshCount += 1 })

        intent.viewOnAppear()
        intent.onMarkRead(messageId: 1)
        intent.onMarkAllRead()
        intent.onDelete(messageId: 1)
        intent.viewOnDisappear()

        XCTAssertEqual(refreshCount, 4,
                       "单条已读 / 全部已读 / 删除 / 离开消息中心都应刷新摘要")
    }

    func testMessageCenterLeaveWhenLoggedOutDoesNotRefreshSummary() {
        var refreshCount = 0
        let model = MyMessageModel()
        let intent = MyMessageIntent(model: model,
                                     service: MessageStubService(),
                                     loginGate: FakeMessageLoginGate(isLoggedIn: false),
                                     refreshMessageSummary: { refreshCount += 1 })

        intent.viewOnDisappear()

        XCTAssertEqual(refreshCount, 0, "未登录离开消息中心不得触发摘要请求")
    }

    // MARK: - 单飞 / 尾随合并 / 账号切换 / 登出

    func testRefreshInFlightIsSingleFlightAndQueuesTrailingRefresh() {
        let service = MessageSummaryStubService()
        service.unreadResult = nil
        service.pageResult = nil
        var applied: [MessageSummary] = []
        let loader = MessageSummaryLoader(service: service,
                                          userIdProvider: { "user-1" },
                                          apply: { applied.append($0); return true },
                                          log: { _ in })

        XCTAssertTrue(loader.refresh())
        XCTAssertFalse(loader.refresh(), "在途请求期间重复触发必须被合并而非并发")
        XCTAssertEqual(service.unreadCallCount, 1)

        service.finishUnread(.success(makeMessageUnread(total: 2, categories: [:])))
        XCTAssertEqual(service.pageCalls.count, 1)
        XCTAssertEqual(service.pageCalls.first?.pageSize, 1)

        // 首轮完成前准备好后续补拉的数据：在途期间的第 2 次触发应补拉一次
        service.unreadResult = .success(makeMessageUnread(total: 7, categories: [:]))
        service.pageResult = .success(makeMessagePage([makeMessageItem(messageId: 2, title: " 新标题 ")]))

        service.finishPage(.success(makeMessagePage([makeMessageItem(messageId: 1, title: " T ")])))

        XCTAssertEqual(applied.first, MessageSummary(unreadCount: 2, latestTitle: "T"))
        waitUntil { applied.last == MessageSummary(unreadCount: 7, latestTitle: "新标题") }
        XCTAssertEqual(service.unreadCallCount, 2, "尾随刷新必须补发一次请求，不得丢弃")
        XCTAssertEqual(service.pageCalls.count, 2)
    }

    func testLateResponseAfterUserSwitchIsDiscarded() {
        let service = MessageSummaryStubService()
        service.unreadResult = nil
        service.pageResult = nil
        var currentUserId = "user-1"
        var applied: [MessageSummary] = []
        let loader = MessageSummaryLoader(service: service,
                                          userIdProvider: { currentUserId },
                                          apply: { applied.append($0); return true },
                                          log: { _ in })
        var failure: MessageError?
        loader.refresh { result in failure = result.failureValue }

        currentUserId = "user-2"
        service.finishUnread(.success(makeMessageUnread(total: 7, categories: [:])))
        service.finishPage(.success(makeMessagePage([makeMessageItem(messageId: 1, title: "旧账号消息")])))

        XCTAssertTrue(applied.isEmpty, "账号切换后旧账号迟到响应不得覆盖新账号")
        XCTAssertEqual(failure, .unauthorized)
    }

    func testLateResponseAfterLogoutIsDiscarded() {
        let service = MessageSummaryStubService()
        service.unreadResult = nil
        service.pageResult = nil
        var currentUserId: String? = "user-1"
        var applied: [MessageSummary] = []
        let loader = MessageSummaryLoader(service: service,
                                          userIdProvider: { currentUserId },
                                          apply: { applied.append($0); return true },
                                          log: { _ in })
        var failure: MessageError?
        loader.refresh { result in failure = result.failureValue }

        currentUserId = nil
        service.finishUnread(.success(makeMessageUnread(total: 3, categories: [:])))
        service.finishPage(.success(makeMessagePage([makeMessageItem(messageId: 1, title: "登出前消息")])))

        XCTAssertTrue(applied.isEmpty, "登出后迟到响应不得写回本地摘要")
        XCTAssertEqual(failure, .unauthorized)
    }

    func testSummaryNormalization() {
        XCTAssertEqual(MessageSummary.normalizeUnread(-1), 0)
        XCTAssertEqual(MessageSummary.normalizeUnread(0), 0)
        XCTAssertEqual(MessageSummary.normalizeUnread(42), 42)
        XCTAssertEqual(MessageSummary.normalizeUnread(Int64.max), Int.max)
        XCTAssertEqual(MessageSummary(unread: makeMessageUnread(total: -5, categories: [:]),
                                      latestPage: makeMessagePage([])),
                       MessageSummary(unreadCount: 0, latestTitle: ""))
    }

    // MARK: - 问题 2：消息卡片整卡可点源码纪律

    func testMessageCardKeepsWholeCardTappableAndPressFeedback() throws {
        let root = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()   // Unit
            .deletingLastPathComponent()   // iovTests
            .deletingLastPathComponent()   // iov（工程根）
        let source = try String(contentsOf: root.appendingPathComponent("iov/Module/My/Page/MyPage_Login.swift"),
                                encoding: .utf8)
        guard let cardStart = source.range(of: "// 第3块：消息提醒"),
              let cardEnd = source.range(of: "// 第4块：功能宫格"),
              cardStart.lowerBound < cardEnd.lowerBound else {
            return XCTFail("未定位到「我的」页消息卡片源码段")
        }
        let card = String(source[cardStart.lowerBound..<cardEnd.lowerBound])

        XCTAssertTrue(card.contains(".appCardStyle()"),
                      "消息卡片仍应复用统一一级容器样式")
        XCTAssertTrue(card.contains(".contentShape(RoundedRectangle(cornerRadius: AppTheme.layout.radiusCard"),
                      "卡片命中区域必须覆盖圆角整卡（含内边距）")
        XCTAssertTrue(card.contains(".buttonStyle(AppCardButtonStyle())"),
                      "点按反馈应复用 AppCardButtonStyle")
        XCTAssertTrue(card.contains(".accessibilityElement(children: .combine)"),
                      "整卡合并为一个无障碍按钮元素")
        XCTAssertTrue(card.contains("message_center_open"),
                      "整卡按钮需提供无障碍 hint")
        XCTAssertFalse(card.contains(".buttonStyle(.plain)"),
                       "消息卡片不得继续使用无反馈的 plain 按钮样式")
        XCTAssertFalse(card.contains("LocalizedStringKey(user.latestMsgTitle)"),
                       "服务端消息标题不得按本地化 key 解释")
        XCTAssertTrue(card.contains("user.displayedMsgTitle"),
                      "副标题展示必须走未读=0/标题为空统一的展示口径")
        XCTAssertFalse(card.contains("if user.latestMsgTitle.isEmpty"),
                       "不得直接按 latestMsgTitle 是否为空决定展示，未读 0 也要显示暂无新消息")

        guard let appCardRange = card.range(of: ".appCardStyle()"),
              let buttonStyleRange = card.range(of: ".buttonStyle(AppCardButtonStyle())") else {
            return XCTFail("卡片样式或按钮样式缺失")
        }
        XCTAssertLessThan(appCardRange.lowerBound, buttonStyleRange.lowerBound,
                          "appCardStyle 必须落在 Button label 内（按钮修饰之前），才能让内边距可点")
    }

    // MARK: - 问题 2：同类卡片命中区与按压反馈源码纪律

    func testCommunityPostSummaryRowAvoidsNestedButtonsAndKeepsWholeCardTap() throws {
        let source = try source("iov/Component/Community/CommunityPostSummaryRow.swift")
        guard let locationRange = source.range(of: "CommunityPostLocationRow(location:") else {
            return XCTFail("保留地点行")
        }
        guard let contentButtonStyleRange = source.range(of: ".buttonStyle(AppCardButtonStyle())") else {
            return XCTFail("内容区按钮必须复用 AppCardButtonStyle 提供按压反馈")
        }
        XCTAssertGreaterThan(locationRange.lowerBound, contentButtonStyleRange.upperBound,
                             "地点行必须位于内容区 Button 之外，禁止 Button 嵌套")
        XCTAssertEqual(source.components(separatedBy: "Button(").count - 1, 1,
                       "本组件不得出现 Button 包 Button（仅内容区一个 Button，地点行在子组件内）")
        XCTAssertFalse(source.contains(".buttonStyle(.plain)"),
                       "不得继续使用无反馈的 plain 按钮样式")

        guard let appCardRange = source.range(of: ".appCardStyle()") else {
            return XCTFail("外层卡片必须复用 appCardStyle")
        }
        XCTAssertGreaterThan(appCardRange.lowerBound, locationRange.lowerBound,
                             "地点行须在卡片样式外层容器内、与内容区按钮平级")
        XCTAssertTrue(source.contains(".contentShape(RoundedRectangle(cornerRadius: AppTheme.layout.radiusCard"),
                      "外层命中区需覆盖圆角整卡（含内边距）")
        guard let tapRange = source.range(of: ".onTapGesture { action() }") else {
            return XCTFail("外层需用 onTapGesture 补齐内边距/空白区域点击")
        }
        XCTAssertGreaterThan(tapRange.lowerBound, appCardRange.lowerBound,
                             "外层 onTapGesture 挂在卡片样式与 contentShape 之后")
        XCTAssertTrue(source.contains(".accessibilityElement(children: .contain)"),
                      "外层仅 contain 分层，不得 combine 吞掉内层地点行按钮")
        XCTAssertFalse(source.contains(".accessibilityElement(children: .combine)"))
        XCTAssertTrue(source.contains(".accessibilityHint(Text(L10n.community_open_post))"))
    }

    func testVehicleOrderRowUsesAppCardButtonStyleAndSinglePadding() throws {
        let source = try source("iov/Module/My/Sub/VehicleOrderList/View/VehicleOrderListView.swift")
        XCTAssertTrue(source.contains(".buttonStyle(AppCardButtonStyle())"))
        XCTAssertFalse(source.contains(".buttonStyle(.plain)"))
        XCTAssertFalse(source.contains(".padding(14)"), "双重 padding 必须消除")
        XCTAssertTrue(source.contains(".appCardStyle(padding: AppTheme.layout.cardPadding + 14)"),
                      "去重后以单一内边距保持原视觉总内边距（16+14=30）不变")
        XCTAssertTrue(source.contains(".contentShape(RoundedRectangle(cornerRadius: AppTheme.layout.radiusCard"))
        XCTAssertTrue(source.contains(".accessibilityElement(children: .combine)"))
        assertSurfaceInsideButtonLabel(source,
                                       surface: ".appCardStyle(padding:",
                                       message: "VehicleOrderRow 卡片样式必须位于 Button label 内")
    }

    func testExploreSingleActionSurfacesStayInsideButtonLabels() throws {
        let explore = try source("iov/Component/Explore/ExploreCardViews.swift")
        let articleRow = try section(of: explore,
                                     from: "struct ExploreCardArticleRow: View {",
                                     to: "// MARK: - 卡片详情顶部媒体")
        XCTAssertTrue(articleRow.contains(".appSurface()"),
                      "占位检查应命中 label 内的 appSurface")
        assertSurfaceInsideButtonLabel(articleRow,
                                       surface: ".appSurface()",
                                       message: "ExploreCardArticleRow 的 appSurface 必须在 Button label 内")

        let topic = try source("iov/Module/Community/Page/CommunityPage_Topic.swift")
        let horizontal = try section(of: topic,
                                     from: "private var horizontalScroll: some View {",
                                     to: "private var imageTextList: some View {")
        assertSurfaceInsideButtonLabel(horizontal,
                                       surface: ".appSurface(radius: AppTheme.layout.radiusCard",
                                       message: "横向卡片 appSurface 必须在 Button label 内")
        let imageText = try section(of: topic,
                                    from: "private var imageTextList: some View {",
                                    to: "\n    }\n}")
        assertSurfaceInsideButtonLabel(imageText,
                                       surface: ".appSurface(radius: AppTheme.layout.radiusCard, padding: 12)",
                                       message: "图文列表卡片 appSurface 必须在 Button label 内")
    }

    // MARK: - 工具

    private func source(_ relativePath: String) throws -> String {
        let root = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()   // Unit
            .deletingLastPathComponent()   // iovTests
            .deletingLastPathComponent()   // iov（工程根）
        return try String(contentsOf: root.appendingPathComponent(relativePath), encoding: .utf8)
    }

    private func section(of text: String, from start: String, to end: String) throws -> String {
        guard let startRange = text.range(of: start),
              let endRange = text.range(of: end, range: startRange.upperBound..<text.endIndex) else {
            throw NSError(domain: "MessageSummaryTests", code: 1,
                          userInfo: [NSLocalizedDescriptionKey: "找不到 \(start) / \(end) 片段"])
        }
        return String(text[startRange.lowerBound..<endRange.lowerBound])
    }

    private func assertSurfaceInsideButtonLabel(_ source: String,
                                                surface: String,
                                                message: String,
                                                file: StaticString = #filePath,
                                                line: UInt = #line) {
        guard let surfaceRange = source.range(of: surface),
              let buttonStyleRange = source.range(of: ".buttonStyle(AppCardButtonStyle())") else {
            XCTFail("\(message)：缺少卡片样式或按钮样式", file: file, line: line)
            return
        }
        XCTAssertLessThan(surfaceRange.lowerBound, buttonStyleRange.lowerBound, message, file: file, line: line)
        XCTAssertTrue(source.contains(".contentShape(RoundedRectangle(cornerRadius: AppTheme.layout.radiusCard"),
                      "\(message)：需补圆角 contentShape", file: file, line: line)
    }

    private func makeIntegrationLoader() -> MessageSummaryLoader {
        MessageSummaryLoader(service: RealMessageService(api: makeStubbedDependencies().messageAPI))
    }

    private func makeSilentCommunityLoader() -> CommunityProfileLoader {
        let service = CommProfileStubService(handler: { _ in .success(makeCommProfile()) })
        return CommunityProfileLoader(service: service,
                                      userIdProvider: { "user-1" },
                                      apply: { _ in true },
                                      log: { _ in })
    }

    private func messageResponse(for request: URLRequest,
                                 unreadTotal: Int,
                                 items: [[String: Any]]) -> StubURLProtocol.StubResponse {
        switch request.url?.path {
        case "/api/mobile/message/v1/unread-count":
            return .json(messageEnvelope(data: messageUnreadPayload(total: unreadTotal,
                                                                     categories: [("SYSTEM", unreadTotal)])))
        case "/api/mobile/message/v1/page":
            return .json(messageEnvelope(data: messagePagePayload(items: items)))
        default:
            return .json(messageEnvelope(code: "100004"), status: 404)
        }
    }

    private func runLoader(_ loader: MessageSummaryLoader) -> Result<MessageSummary, MessageError> {
        let expectation = self.expectation(description: "message summary")
        var output: Result<MessageSummary, MessageError>?
        let lock = NSLock()
        loader.refresh { result in
            lock.lock()
            output = result
            lock.unlock()
            expectation.fulfill()
        }
        wait(for: [expectation], timeout: 3)
        return output ?? .failure(.invalidResponse)
    }

    private func waitUntil(timeout: TimeInterval = 3,
                           file: StaticString = #filePath,
                           line: UInt = #line,
                           _ condition: @escaping () -> Bool) {
        let deadline = Date().addingTimeInterval(timeout)
        while Date() < deadline {
            if condition() { return }
            RunLoop.current.run(until: Date().addingTimeInterval(0.02))
        }
        XCTFail("等待条件超时", file: file, line: line)
    }

    private func waitForMainPublish() {
        let expectation = XCTestExpectation(description: "main publish")
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.2) { expectation.fulfill() }
        XCTWaiter().wait(for: [expectation], timeout: 2)
    }

    private func assertPreviousSummaryPreserved() {
        let snapshot = UserManager.snapshot()
        XCTAssertEqual(snapshot?.unreadMsgCount, 9)
        XCTAssertEqual(snapshot?.latestMsgTitle, "旧标题")
    }

    // MARK: - Realm 夹具

    private func prepareUser() {
        let realm = RealmManager.user.realm
        do {
            try realm.write {
                if let user = realm.objects(UserManager.self).first, !user.isInvalidated {
                    backup = Backup(userId: user.userId,
                                    sessionId: user.sessionId,
                                    nickname: user.nickname,
                                    avatar: user.avatar,
                                    followingCount: user.followingCount,
                                    followerCount: user.followerCount,
                                    postCount: user.postCount,
                                    collectionCount: user.collectionCount,
                                    unreadMsgCount: user.unreadMsgCount,
                                    latestMsgTitle: user.latestMsgTitle)
                } else {
                    let user = UserManager()
                    user.userId = "user-1"
                    user.nickname = "我的用户"
                    realm.add(user)
                }
                let user = realm.objects(UserManager.self).first
                user?.userId = "user-1"
                user?.unreadMsgCount = 9
                user?.latestMsgTitle = "旧标题"
            }
        } catch {
            XCTFail("准备 Realm 用户失败: \(error)")
        }
    }

    private func restoreUser() {
        let realm = RealmManager.user.realm
        do {
            try realm.write {
                guard let user = realm.objects(UserManager.self).first, !user.isInvalidated else { return }
                if let backup = backup {
                    user.userId = backup.userId
                    user.sessionId = backup.sessionId
                    user.nickname = backup.nickname
                    user.avatar = backup.avatar
                    user.followingCount = backup.followingCount
                    user.followerCount = backup.followerCount
                    user.postCount = backup.postCount
                    user.collectionCount = backup.collectionCount
                    user.unreadMsgCount = backup.unreadMsgCount
                    user.latestMsgTitle = backup.latestMsgTitle
                } else {
                    realm.delete(realm.objects(UserManager.self))
                }
            }
        } catch {
            XCTFail("恢复 Realm 用户失败: \(error)")
        }
    }
}

// MARK: - 服务替身（仅测试；生产链路无 mock 实现）

private final class MessageSummaryStubService: MessageServiceProtocol {

    private(set) var unreadCallCount = 0
    private(set) var pageCalls: [(cursor: String?, pageSize: Int, categoryCode: String?)] = []

    /// nil 表示挂起，由 `finishUnread` / `finishPage` 驱动
    var unreadResult: Result<MessageUnreadCount, MessageError>? =
        .success(makeMessageUnread(total: 0, categories: [:]))
    var pageResult: Result<MessagePage, MessageError>? =
        .success(makeMessagePage([]))

    private var pendingUnread: ((Result<MessageUnreadCount, MessageError>) -> Void)?
    private var pendingPage: ((Result<MessagePage, MessageError>) -> Void)?

    func finishUnread(_ result: Result<MessageUnreadCount, MessageError>) {
        let callback = pendingUnread
        pendingUnread = nil
        callback?(result)
    }

    func finishPage(_ result: Result<MessagePage, MessageError>) {
        let callback = pendingPage
        pendingPage = nil
        callback?(result)
    }

    func categories(completion: @escaping (Result<[MessageCategoryItem], MessageError>) -> Void) {
        completion(.failure(.notFound))
    }

    func page(cursor: String?,
              pageSize: Int,
              categoryCode: String?,
              completion: @escaping (Result<MessagePage, MessageError>) -> Void) {
        pageCalls.append((cursor, pageSize, categoryCode))
        if let result = pageResult {
            completion(result)
        } else {
            pendingPage = completion
        }
    }

    func unreadCount(completion: @escaping (Result<MessageUnreadCount, MessageError>) -> Void) {
        unreadCallCount += 1
        if let result = unreadResult {
            completion(result)
        } else {
            pendingUnread = completion
        }
    }

    func detail(messageId: Int64, completion: @escaping (Result<MessageItem, MessageError>) -> Void) {
        completion(.failure(.notFound))
    }

    func markRead(messageId: Int64, completion: @escaping (Result<Void, MessageError>) -> Void) {
        completion(.failure(.notFound))
    }

    func markAllRead(categoryCode: String?, completion: @escaping (Result<Int, MessageError>) -> Void) {
        completion(.failure(.notFound))
    }

    func delete(messageId: Int64, completion: @escaping (Result<Void, MessageError>) -> Void) {
        completion(.failure(.notFound))
    }
}
