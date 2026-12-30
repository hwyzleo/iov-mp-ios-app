//
//  ServiceAfterSalesRoutesPagesTests.swift
//  iovTests
//
//  Created by CR IOS-APP-DSN-CR-048 on 2026/12/30.
//

import XCTest
@testable import iov

/// CR-048：三个售后原生落地页状态（store / storeList / booking）、路由接线与登录续跑。
final class ServiceAfterSalesRoutesPagesTests: XCTestCase {

    private static let projectRoot: URL = {
        URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
    }()

    private static let appSourceRoot = projectRoot.appendingPathComponent("iov")

    override func setUp() {
        super.setUp()
        AppRouter.shared.popToRoot()
        AppRouter.shared.dismiss()
    }

    override func tearDown() {
        AppRouter.shared.popToRoot()
        AppRouter.shared.dismiss()
        super.tearDown()
    }

    private func source(_ relative: String) throws -> String {
        try String(contentsOf: Self.appSourceRoot.appendingPathComponent(relative), encoding: .utf8)
    }

    private func makeContentState(stores: [ServiceAfterSalesStore],
                                  stale: Bool = false) -> ServiceAfterSalesState {
        let location = ServiceEnergyLocation(
            latitude: 31.2304,
            longitude: 121.4737,
            quality: stale ? .stale : .valid,
            collectedAt: Date(timeIntervalSince1970: 1_800_000_000),
            expiresAt: Date(timeIntervalSince1970: 1_800_003_600)
        )
        return .content(ServiceAfterSalesContentState(config: ServiceAfterSalesConfig(),
                                                      location: location,
                                                      stores: stores))
    }

    // MARK: - Store 详情

    func testStoreIntentLoadsContentSuccessAndTrimsCode() {
        let model = AfterSalesStoreModel()
        let stub = ServiceAfterSalesStubService(context: makeAfterSalesContext())
        let store = makeAfterSalesStore(dealershipCode: "DC001")
        stub.enqueueStore(.success(store))
        let intent = AfterSalesStoreIntent(model: model,
                                           dealershipCode: "  DC001  ",
                                           service: stub)

        intent.viewOnAppear()

        XCTAssertEqual(stub.storeCalls.map(\.code), ["DC001"])
        XCTAssertEqual(model.state, .content(store))
    }

    func testStoreIntentNotFoundErrorRetryAndInvalidCode() {
        let model = AfterSalesStoreModel()
        let stub = ServiceAfterSalesStubService(context: makeAfterSalesContext())
        stub.enqueueStore(.failure(.notFound))
        let intent = AfterSalesStoreIntent(model: model, dealershipCode: "DC404", service: stub)
        intent.viewOnAppear()
        XCTAssertEqual(model.state, .notFound)

        stub.enqueueStore(.failure(.dataSource))
        intent.onRetry()
        XCTAssertEqual(model.state, .error(.dataSource))
        XCTAssertEqual(stub.storeCalls.count, 2)

        let store = makeAfterSalesStore(dealershipCode: "DC404")
        stub.enqueueStore(.success(store))
        intent.onRefresh()
        XCTAssertEqual(model.state, .content(store))
        XCTAssertEqual(stub.storeCalls.count, 3)

        let invalidModel = AfterSalesStoreModel()
        let invalidStub = ServiceAfterSalesStubService(context: makeAfterSalesContext())
        let invalidIntent = AfterSalesStoreIntent(model: invalidModel, dealershipCode: "   ", service: invalidStub)
        invalidIntent.viewOnAppear()
        XCTAssertEqual(invalidModel.state, .error(.invalidParameter))
        XCTAssertTrue(invalidStub.storeCalls.isEmpty)
    }

    func testStoreIntentUnauthorizedLoginGateResumesOnce() {
        let model = AfterSalesStoreModel()
        let stub = ServiceAfterSalesStubService(context: makeAfterSalesContext())
        stub.enqueueStore(.failure(.unauthorized))
        let intent = AfterSalesStoreIntent(model: model, dealershipCode: "DC001", service: stub)
        intent.viewOnAppear()
        XCTAssertEqual(model.state, .loginRequired)

        let gate = ServiceFakeLoginGate(isLoggedIn: false)
        let coordinator = ServiceLoginCoordinator(gate: gate)
        let store = makeAfterSalesStore(dealershipCode: "DC001")
        coordinator.requireLogin {
            stub.enqueueStore(.success(store))
            intent.onLoginCompleted()
        }
        XCTAssertEqual(stub.storeCalls.count, 1)
        gate.completeLogin()
        XCTAssertEqual(stub.storeCalls.count, 2, "401 登录成功后自动续跑一次")
        XCTAssertEqual(model.state, .content(store))
        gate.completeLogin()
        XCTAssertEqual(stub.storeCalls.count, 2, "重复登录事件不重复续跑")
    }

    func testStoreIntentNotLoggedInLocalMakesZeroRequestsAndLoginResumes() {
        let model = AfterSalesStoreModel()
        let stub = ServiceAfterSalesStubService(context: makeAfterSalesContext(isLoggedIn: false, userId: nil, vin: nil))
        let intent = AfterSalesStoreIntent(model: model, dealershipCode: "DC001", service: stub)
        intent.viewOnAppear()
        XCTAssertEqual(model.state, .loginRequired)
        XCTAssertTrue(stub.storeCalls.isEmpty, "未登录本地零请求")

        let gate = ServiceFakeLoginGate(isLoggedIn: false)
        let coordinator = ServiceLoginCoordinator(gate: gate)
        let store = makeAfterSalesStore(dealershipCode: "DC001")
        coordinator.requireLogin {
            stub.context = makeAfterSalesContext()
            stub.enqueueStore(.success(store))
            intent.onLoginCompleted()
        }
        gate.completeLogin()
        XCTAssertEqual(stub.storeCalls.count, 1)
        XCTAssertEqual(model.state, .content(store))
    }

    func testStoreIntentDiscardsLateResponseAfterContextChange() {
        let model = AfterSalesStoreModel()
        let oldContext = makeAfterSalesContext(userId: "user-1")
        let newContext = makeAfterSalesContext(userId: "user-2")
        let stub = ServiceAfterSalesStubService(context: oldContext)
        stub.holdStore = true
        let intent = AfterSalesStoreIntent(model: model, dealershipCode: "DC001", service: stub)
        intent.viewOnAppear()
        XCTAssertEqual(model.state, .loading)
        XCTAssertEqual(stub.storeCalls.count, 1)

        stub.context = newContext
        intent.onContextChanged()
        XCTAssertEqual(stub.storeCalls.count, 2)
        XCTAssertEqual(model.state, .loading)

        stub.completeHeldStore(.success(makeAfterSalesStore(dealershipCode: "OLD")))
        XCTAssertEqual(model.state, .loading, "旧账号迟到响应不得覆盖")
        let fresh = makeAfterSalesStore(dealershipCode: "NEW")
        stub.completeHeldStore(.success(fresh))
        XCTAssertEqual(model.state, .content(fresh))
    }

    // MARK: - Store List

    func testStoreListStateMatrixAndConfigRadius() {
        let model = AfterSalesStoreListModel()
        let stub = ServiceAfterSalesStubService(context: makeAfterSalesContext())
        let content = makeContentState(stores: [
            makeAfterSalesStore(dealershipCode: "DC001", name: "最近门店"),
            makeAfterSalesStore(dealershipCode: "DC002", name: "第二门店")
        ])
        let states: [ServiceAfterSalesState] = [
            .loginRequired,
            .unbound,
            .locationUnauthorized,
            .locationUnavailable,
            .empty,
            .error(.dataSource),
            content
        ]
        states.forEach { stub.enqueueNearby($0) }
        let intent = AfterSalesStoreListIntent(model: model, service: stub)

        intent.viewOnAppear()
        XCTAssertEqual(model.state, states[0])
        for expected in states.dropFirst() {
            intent.onRefresh()
            XCTAssertEqual(model.state, expected)
        }
        XCTAssertEqual(stub.nearbyCalls.count, states.count)
        XCTAssertTrue(stub.nearbyCalls.allSatisfy { $0.config.radiusMeters == 5000 },
                      "附近门店列表页固定传 radiusMeters=5000")
        XCTAssertEqual(ServiceAfterSalesConfig().radiusQueryValue, "5000")
    }

    func testStoreListStaleContentAndEmptyErrorRetry() {
        let model = AfterSalesStoreListModel()
        let stub = ServiceAfterSalesStubService(context: makeAfterSalesContext())
        let staleContent = makeContentState(stores: [makeAfterSalesStore(dealershipCode: "DC001")], stale: true)
        stub.enqueueNearby(.empty)
        stub.enqueueNearby(.error(.dataSource))
        stub.enqueueNearby(staleContent)
        let intent = AfterSalesStoreListIntent(model: model, service: stub)

        intent.viewOnAppear()
        XCTAssertEqual(model.state, .empty, "空列表进入空态，不伪造门店")
        intent.onRetry()
        XCTAssertEqual(model.state, .error(.dataSource))
        intent.onRefresh()
        guard case let .content(content) = model.state else {
            return XCTFail("STALE 应按最后位置正常展示列表")
        }
        XCTAssertTrue(content.location.isStale)
        XCTAssertEqual(content.nearestStore?.dealershipCode, "DC001")
        XCTAssertEqual(stub.nearbyCalls.count, 3)
    }

    func testStoreListHighlightAndTapRoutesToStoreDetail() {
        let highlightedStore = makeAfterSalesStore(dealershipCode: "DC001")
        XCTAssertTrue(ServiceAfterSalesPresenter.isStoreHighlighted(highlightedStore,
                                                                     highlightDealershipCode: " DC001 "))
        XCTAssertFalse(ServiceAfterSalesPresenter.isStoreHighlighted(highlightedStore,
                                                                      highlightDealershipCode: "DC002"))
        XCTAssertFalse(ServiceAfterSalesPresenter.isStoreHighlighted(highlightedStore,
                                                                      highlightDealershipCode: nil))
        XCTAssertFalse(ServiceAfterSalesPresenter.isStoreHighlighted(highlightedStore,
                                                                      highlightDealershipCode: "  "))

        let model = AfterSalesStoreListModel()
        let stub = ServiceAfterSalesStubService(context: makeAfterSalesContext())
        let intent = AfterSalesStoreListIntent(model: model, service: stub)
        intent.onTapStore(makeAfterSalesStore(dealershipCode: " DC007 "))
        XCTAssertEqual(AppRouter.shared.routeStack.last,
                       .service(.afterSalesStore(dealershipCode: "DC007")))

        let count = AppRouter.shared.routeStack.count
        intent.onTapStore(makeAfterSalesStore(dealershipCode: nil))
        XCTAssertEqual(AppRouter.shared.routeStack.count, count, "缺 dealershipCode 不跳空页不虚构 id")
    }

    func testStoreListUnauthorizedLoginGateResumesOnce() {
        let model = AfterSalesStoreListModel()
        let stub = ServiceAfterSalesStubService(context: makeAfterSalesContext(isLoggedIn: false, userId: nil, vin: nil))
        stub.enqueueNearby(.loginRequired)
        let intent = AfterSalesStoreListIntent(model: model, service: stub)
        intent.viewOnAppear()
        XCTAssertEqual(model.state, .loginRequired)

        let gate = ServiceFakeLoginGate(isLoggedIn: false)
        let coordinator = ServiceLoginCoordinator(gate: gate)
        let content = makeContentState(stores: [makeAfterSalesStore(dealershipCode: "DC001")])
        coordinator.requireLogin {
            stub.context = makeAfterSalesContext()
            stub.enqueueNearby(content)
            intent.onLoginCompleted()
        }
        gate.completeLogin()
        XCTAssertEqual(model.state, content)
        XCTAssertEqual(stub.nearbyCalls.count, 2, "401 登录成功后自动续跑一次")
        gate.completeLogin()
        XCTAssertEqual(stub.nearbyCalls.count, 2)
    }

    func testStoreListContextChangeDiscardsLateResponse() {
        let model = AfterSalesStoreListModel()
        let oldContext = makeAfterSalesContext(userId: "user-1", vin: "VIN-A")
        let newContext = makeAfterSalesContext(userId: "user-2", vin: "VIN-B")
        let stub = ServiceAfterSalesStubService(context: oldContext)
        stub.holdNearby = true
        let intent = AfterSalesStoreListIntent(model: model, service: stub)
        intent.viewOnAppear()
        XCTAssertEqual(model.state, .loading)

        stub.context = newContext
        intent.onContextChanged()
        XCTAssertEqual(stub.nearbyCalls.count, 2)
        XCTAssertEqual(model.state, .loading)

        stub.completeHeldNearby(makeContentState(stores: [makeAfterSalesStore(dealershipCode: "OLD")]))
        XCTAssertEqual(model.state, .loading, "旧上下文迟到响应丢弃")
        let fresh = makeContentState(stores: [makeAfterSalesStore(dealershipCode: "NEW")])
        stub.completeHeldNearby(fresh)
        XCTAssertEqual(model.state, fresh)
    }

    // MARK: - Booking 占位

    func testBookingIntentLoadsStoreInfoAndNeverSubmits() {
        let model = AfterSalesBookingModel()
        let stub = ServiceAfterSalesStubService(context: makeAfterSalesContext())
        let store = makeAfterSalesStore(dealershipCode: "DC001")
        stub.enqueueStore(.success(store))
        let intent = AfterSalesBookingIntent(model: model, dealershipCode: "DC001", service: stub)

        intent.viewOnAppear()
        XCTAssertEqual(stub.storeCalls.map(\.code), ["DC001"])
        XCTAssertEqual(model.state, .content(store))
        XCTAssertEqual(stub.storeCalls.count, 1, "仅加载门店信息，不调用任何预约提交接口")
    }

    func testBookingIntentNotFoundRetryAndUnauthorizedResume() {
        let model = AfterSalesBookingModel()
        let stub = ServiceAfterSalesStubService(context: makeAfterSalesContext())
        stub.enqueueStore(.failure(.notFound))
        let intent = AfterSalesBookingIntent(model: model, dealershipCode: "DC404", service: stub)
        intent.viewOnAppear()
        XCTAssertEqual(model.state, .notFound)

        stub.enqueueStore(.failure(.dataSource))
        intent.onRetry()
        XCTAssertEqual(model.state, .error(.dataSource))

        let store = makeAfterSalesStore(dealershipCode: "DC404")
        stub.enqueueStore(.success(store))
        intent.onRefresh()
        XCTAssertEqual(model.state, .content(store))

        let unauthorizedModel = AfterSalesBookingModel()
        let unauthorizedStub = ServiceAfterSalesStubService(context: makeAfterSalesContext())
        unauthorizedStub.enqueueStore(.failure(.unauthorized))
        let unauthorizedIntent = AfterSalesBookingIntent(model: unauthorizedModel,
                                                         dealershipCode: "DC001",
                                                         service: unauthorizedStub)
        unauthorizedIntent.viewOnAppear()
        XCTAssertEqual(unauthorizedModel.state, .loginRequired)

        let gate = ServiceFakeLoginGate(isLoggedIn: false)
        let coordinator = ServiceLoginCoordinator(gate: gate)
        coordinator.requireLogin {
            unauthorizedStub.enqueueStore(.success(store))
            unauthorizedIntent.onLoginCompleted()
        }
        gate.completeLogin()
        XCTAssertEqual(unauthorizedModel.state, .content(store))
        XCTAssertEqual(unauthorizedStub.storeCalls.count, 2, "401 登录成功后自动续跑一次")
        gate.completeLogin()
        XCTAssertEqual(unauthorizedStub.storeCalls.count, 2)
    }

    // MARK: - 路由接线 / 页面源码纪律

    func testServiceRouteCasesAndContentViewWiring() throws {
        let storeRoute = ServiceRoute.afterSalesStore(dealershipCode: "DC001")
        let listRoute = ServiceRoute.afterSalesStoreList(highlightDealershipCode: "DC001")
        let bookingRoute = ServiceRoute.afterSalesBooking(dealershipCode: "DC001")
        XCTAssertEqual(AppRoute.service(storeRoute).id, "service_\(storeRoute)")
        XCTAssertEqual(AppRoute.service(listRoute).id, "service_\(listRoute)")
        XCTAssertEqual(AppRoute.service(bookingRoute).id, "service_\(bookingRoute)")

        let appRoute = try source("Base/Router/AppRoute.swift")
        XCTAssertTrue(appRoute.contains("case afterSalesStore(dealershipCode: String)"))
        XCTAssertTrue(appRoute.contains("case afterSalesStoreList(highlightDealershipCode: String?)"))
        XCTAssertTrue(appRoute.contains("case afterSalesBooking(dealershipCode: String)"))
        XCTAssertTrue(appRoute.contains("case service(ServiceRoute)"), "统一经 AppRoute.service 分发")
        let topLevelAppRoute = appRoute.components(separatedBy: "enum ServiceRoute").first ?? ""
        XCTAssertFalse(topLevelAppRoute.contains("afterSales"), "不新增独立顶部路由 / MyRoute 项")

        let contentView = try source("ContentView.swift")
        XCTAssertTrue(contentView.contains("case let .afterSalesStore(dealershipCode):"))
        XCTAssertTrue(contentView.contains("ServiceAfterSalesStorePage.build(dealershipCode: dealershipCode)"))
        XCTAssertTrue(contentView.contains("case let .afterSalesStoreList(highlightDealershipCode):"))
        XCTAssertTrue(contentView.contains("ServiceAfterSalesStoreListPage.build(highlightDealershipCode: highlightDealershipCode)"))
        XCTAssertTrue(contentView.contains("case let .afterSalesBooking(dealershipCode):"))
        XCTAssertTrue(contentView.contains("ServiceAfterSalesBookingPage.build(dealershipCode: dealershipCode)"))
    }

    func testBookingPageIsPlaceholderWithoutSubmitAndServiceHasNoBookingAPI() throws {
        let bookingPage = try source("Module/Service/Sub/AfterSales/View/ServiceAfterSalesBookingPage.swift")
        XCTAssertTrue(bookingPage.contains("service_after_sales_booking_placeholder"))
        XCTAssertFalse(bookingPage.contains("submitBooking"))
        XCTAssertFalse(bookingPage.contains("createBooking"))
        XCTAssertFalse(bookingPage.contains("预约成功"))
        XCTAssertFalse(bookingPage.contains("立即预约"))
        XCTAssertFalse(bookingPage.contains("预约逻辑"))

        let protocolSource = try source("Domain/Service/ServiceAfterSalesService.swift")
        XCTAssertFalse(protocolSource.contains("func book")) 
        XCTAssertFalse(protocolSource.contains("submitBooking"))
        XCTAssertFalse(protocolSource.contains("createBooking"))

        let apiSource = try source("Data/Http/API/AfterSalesAPI.swift")
        XCTAssertTrue(apiSource.contains("/api/mobile/service-network/v1"))
        XCTAssertFalse(apiSource.contains("/booking"))
        XCTAssertFalse(apiSource.contains("book("))
    }

    // MARK: - 最近门店卡片排版与预约按钮样式（IOS-APP-DSN-CR-048）

    func testNearestStoreCardTwoLineLayoutAndBookingButtonStyle() throws {
        let component = try source("Module/Service/Page/ServiceAfterSalesViews.swift")
        guard let cardStart = component.range(of: "private struct ServiceAfterSalesStoreCard: View")?.lowerBound,
              let styleStart = component.range(of: "// MARK: - 预约按钮样式")?.lowerBound else {
            return XCTFail("缺少最近门店卡片或预约按钮样式")
        }
        let card = String(component[cardStart..<styleStart])
        let buttonStyle = String(component[styleStart...])

        // 两行紧凑排版：第 1 行名称 + 状态，第 2 行地址 + 距离；移除独立状态徽标行与距离行
        guard let infoStart = card.range(of: "private var storeInfo: some View")?.lowerBound else {
            return XCTFail("缺少门店信息区")
        }
        let info = String(card[infoStart...])
        XCTAssertEqual(info.components(separatedBy: "HStack").count - 1, 2, "门店信息应为两行 HStack 排版")
        XCTAssertTrue(info.contains("store.name ?? store.shortName ?? unknownText"))
        XCTAssertTrue(info.contains("if let label = store.displayLabel, !label.isEmpty"))
        XCTAssertTrue(info.contains("Text(verbatim: label)"))
        XCTAssertFalse(info.contains("\"OPEN\""), "状态文案必须使用接口原值，不得硬编码")
        XCTAssertFalse(info.contains("\"PAUSED\""), "状态文案必须使用接口原值，不得硬编码")
        XCTAssertFalse(info.contains("\"UNKNOWN\""), "状态文案必须使用接口原值，不得硬编码")
        XCTAssertFalse(info.contains("chevron.right"), "状态入列后不再展示行尾 chevron 抢位")
        XCTAssertTrue(info.contains("store.address ?? unknownText"))
        XCTAssertTrue(info.contains("ServiceAfterSalesPresenter.distanceDisplayText(meters: store.distanceMeters)"),
                      "距离复用 Presenter 输出，不二次计算")
        XCTAssertTrue(info.contains(".multilineTextAlignment(.trailing)"), "状态与距离右对齐")
        XCTAssertTrue(info.contains(".layoutPriority(1)"), "状态与距离优先布局不被地址挤压")
        XCTAssertTrue(info.contains(".fixedSize(horizontal: true, vertical: false)"), "状态与距离不换行不挤压")
        XCTAssertTrue(card.contains(".contentShape(Rectangle())"), "门店信息区保持 storeTarget 可点")

        // 预约按钮：品牌填充 + onBrand 文本 + radiusCard + 高度 40pt，禁用态行为不变
        XCTAssertTrue(buttonStyle.contains("AppTheme.colors.brand"))
        XCTAssertTrue(buttonStyle.contains("AppTheme.colors.onBrand"))
        XCTAssertTrue(buttonStyle.contains("AppTheme.layout.radiusCard"))
        XCTAssertTrue(buttonStyle.contains(".frame(height: 40)"), "预约按钮高度约 38–40pt，低于 minTouchTarget 56")
        XCTAssertFalse(buttonStyle.contains("minTouchTarget"), "预约按钮不得回落到 56pt 触控高度")
        XCTAssertTrue(card.contains(".buttonStyle(ServiceAfterSalesBookingButtonStyle())"))
        XCTAssertFalse(card.contains("AppSecondaryButtonStyle"), "最近门店卡片预约按钮不再复用 56pt 次级按钮")
        XCTAssertTrue(card.contains("if ServiceAfterSalesPresenter.canBook(store, config: config) {"))
        XCTAssertTrue(card.contains("onBookingTap()"))
        XCTAssertTrue(card.contains(".disabled(!ServiceAfterSalesPresenter.canBook(store, config: config))"))
        XCTAssertTrue(card.contains(".opacity(ServiceAfterSalesPresenter.canBook(store, config: config) ? 1 : 0.5)"))
        XCTAssertTrue(card.contains("service_after_sales_paused"), "暂停文案保留")
        XCTAssertFalse(component.contains("立即预约"))
        XCTAssertFalse(component.contains("预约逻辑"))
    }

    // MARK: - 二次优化：去掉最后位置行 / 更多入口仅可跳转时显示（IOS-APP-DSN-CR-048）

    func testComponentHasNoLastKnownRowAboveStoreCard() throws {
        let component = try source("Module/Service/Page/ServiceAfterSalesViews.swift")
        guard let contentStart = component.range(of: "private var content: some View")?.lowerBound,
              let contentEnd = component.range(of: "private func messageBlock")?.lowerBound else {
            return XCTFail("缺少状态内容区")
        }
        let content = String(component[contentStart..<contentEnd])
        guard let storeBranchStart = content.range(of: "if let store = content.nearestStore {")?.lowerBound,
              let storeBranchEnd = content.range(of: "} else {")?.lowerBound else {
            return XCTFail("缺少最近门店分支")
        }
        let storeBranch = String(content[storeBranchStart..<storeBranchEnd])
        XCTAssertTrue(storeBranch.contains("ServiceAfterSalesStoreCard"), "有最近门店直接渲染门店卡片")
        XCTAssertFalse(storeBranch.contains("ServiceAfterSalesLastKnownRow"), "门店卡片上方不再展示最后位置行")
        XCTAssertFalse(storeBranch.contains("service_after_sales_location_last_known"))
        XCTAssertFalse(storeBranch.contains("content.location.isStale"), "视图不再按 stale 分支渲染位置提示行")
        XCTAssertFalse(storeBranch.contains("onRefresh"), "门店卡片上方不再渲染非 stale 刷新按钮行")
        XCTAssertFalse(storeBranch.contains("Button"), "门店卡片上方不再渲染额外按钮")
    }

    func testMoreEntryRendersOnlyWhenMoreTargetConfigured() throws {
        let component = try source("Module/Service/Page/ServiceAfterSalesViews.swift")
        guard let entryStart = component.range(of: "private var moreEntry: some View")?.lowerBound,
              let entryEnd = component.range(of: "private var moreLabel")?.lowerBound else {
            return XCTFail("缺少更多入口")
        }
        let entry = String(component[entryStart..<entryEnd])
        XCTAssertTrue(entry.contains("if config.moreTarget != nil"), "仅配置有效 moreTarget 时显示入口")
        XCTAssertTrue(entry.contains("Button(action: onMoreTap)"), "可跳转时点击行为不变")
        XCTAssertTrue(entry.contains(".accessibilityAddTraits(.isButton)"), "可点入口保持按钮语义")
        XCTAssertFalse(entry.contains("else"), "无 moreTarget 时整行不渲染，不保留禁用占位")
        XCTAssertFalse(entry.contains("isClickable: false"), "不再渲染不可点占位样式")
        XCTAssertFalse(entry.contains(".isStaticText"), "不再渲染静态占位语义")

        let labelStart = component.range(of: "private var moreLabel", options: .backwards)
        let label = String(component[(labelStart?.lowerBound ?? component.startIndex)...])
        XCTAssertTrue(label.contains("AppTheme.colors.brand"), "可点入口保持品牌色")
        XCTAssertFalse(label.contains("textTertiary"), "不再保留不可点灰色样式")
        XCTAssertFalse(label.contains("fillSubtle"), "不再保留不可点浅底样式")

        // 配置层：NONE / 未配置解析为 nil，H5 / NATIVE 保留为可跳转
        XCTAssertNil(ServiceAfterSalesConfig(moreTarget: nil).moreTarget)
        XCTAssertNil(ServiceAfterSalesConfig(moreTarget: .none).moreTarget)
        XCTAssertNotNil(ServiceAfterSalesConfig(moreTarget: .h5(URL(string: "https://example.com/more")!)).moreTarget)
        XCTAssertNotNil(ServiceAfterSalesConfig(moreTarget: .native(routeCode: "service.aftersales.storeList",
                                                                   params: [:])).moreTarget)
    }

    func testAfterSalesPagesAndServiceKeepNoPollingTimers() throws {
        for relative in [
            "Domain/Service/ServiceAfterSalesService.swift",
            "Module/Service/Intent/ServiceIntent.swift",
            "Module/Service/Page/ServiceAfterSalesViews.swift",
            "Module/Service/Sub/AfterSales/Intent/AfterSalesPageIntents.swift",
            "Module/Service/Sub/AfterSales/View/ServiceAfterSalesStoreListPage.swift"
        ] {
            let text = try source(relative)
            XCTAssertFalse(text.contains("Timer.scheduledTimer"), "\(relative) 不得定时轮询")
            XCTAssertFalse(text.contains("publish(every"), "\(relative) 不得定时轮询")
            XCTAssertFalse(text.contains("while !Task.isCancelled"), "\(relative) 不得循环轮询")
        }
    }
}
