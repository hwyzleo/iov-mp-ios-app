//
//  ServiceEnergyModelIntentTests.swift
//  iovTests
//
//  Created by CR IOS-APP-DSN-CR-045 on 2026/12/28.
//

import XCTest
@testable import iov

/// CR-045：能源组件 MVI 编排（进入加载、刷新、代次/上下文丢弃迟到响应、绑定引导、无轮询）。
final class ServiceEnergyModelIntentTests: XCTestCase {

    private let pageContext = makeServiceContext(isLoggedIn: true, userId: "user-1")
    private let energyContext = ServiceEnergyContext(isLoggedIn: true,
                                                     userId: "user-1",
                                                     vin: "LSVAA123456789012")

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

    private func makeContentState(name: String = "站点 A",
                                  total: Int = 1,
                                  radiusStationTotal: Int = 3,
                                  config: ServiceEnergyConfig = ServiceEnergyConfig(),
                                  stationId: String? = nil) -> ServiceEnergyState {
        let location = ServiceEnergyLocation(latitude: 31.2304,
                                             longitude: 121.4737,
                                             quality: .valid,
                                             collectedAt: Date(timeIntervalSince1970: 1_800_000_000),
                                             expiresAt: Date(timeIntervalSince1970: 1_800_003_600))
        let station = ServiceEnergyStationViewState(id: "ST001",
                                                    name: name,
                                                    address: "地址",
                                                    distanceMeters: 1234,
                                                    idleGunCount: 2,
                                                    occupiedGunCount: 1,
                                                    unknownGunCount: 0,
                                                    price: nil,
                                                    simulated: false,
                                                    sourceName: nil,
                                                    sourceUpdateTime: nil,
                                                    latitude: 31.24,
                                                    longitude: 121.48,
                                                    stationId: stationId)
        return .content(ServiceEnergyContentState(config: config,
                                                  location: location,
                                                  station: station,
                                                  total: total,
                                                  radiusStationTotal: radiusStationTotal))
    }

    private func makeRoutingIntent(config: ServiceEnergyConfig,
                                   content: ServiceEnergyState? = nil,
                                   resolver: ServiceTargetResolver = ServiceTargetResolver())
        -> (ServiceEnergyRoutingSpyModel, ServiceIntent) {
        let spy = ServiceEnergyRoutingSpyModel()
        spy.page = makeEnergyPageState(energyComponent: makeServiceEnergyComponent(config: config))
        if let content = content {
            spy.energyStates["sc_energy"] = content
        }
        let intent = ServiceIntent(model: spy,
                                   service: ServiceStubService(context: pageContext),
                                   resolver: resolver,
                                   energyService: ServiceEnergyStubService(context: energyContext))
        return (spy, intent)
    }

    private func makeNativeResolver() -> ServiceTargetResolver {
        let registration = ServiceNativeRouteRegistration(routeCode: "station.detail",
                                                          allowedParamKeys: ["stationId", "source"]) { params in
            ServiceNativeDestination(routeCode: "station.detail", params: params)
        }
        return ServiceTargetResolver(nativeRegistry: ServiceNativeRouteRegistry(registrations: [registration]))
    }

    private func makeIntent(pageStub: ServiceStubService,
                            energyStub: ServiceEnergyStubService) -> (ServiceModel, ServiceIntent) {
        let model = ServiceModel()
        let intent = ServiceIntent(model: model, service: pageStub, energyService: energyStub)
        return (model, intent)
    }

    func testEnergyComponentLoadsOnPageAppearWithLoadingThenContent() {
        let pageStub = ServiceStubService(context: pageContext)
        let energyStub = ServiceEnergyStubService(context: energyContext)
        energyStub.hold = true
        let page = makeEnergyPageState()
        pageStub.enqueue(.success(makeServiceOutcome(page: page, context: pageContext)))
        let (model, intent) = makeIntent(pageStub: pageStub, energyStub: energyStub)

        intent.viewOnAppear()

        XCTAssertEqual(model.contentState, .content)
        XCTAssertEqual(model.page?.releaseId, "sr_energy")
        XCTAssertEqual(model.energyState(for: "sc_energy"), .loading, "进入能源组件先进入加载态")
        XCTAssertEqual(energyStub.calls.count, 1, "进入加载一次能源请求")
        XCTAssertEqual(energyStub.calls[0].config.radiusMeters, 5000)
        XCTAssertFalse(energyStub.calls[0].config.onlyAvailable)
        XCTAssertEqual(energyStub.calls[0].config.sourceScope, .all)

        let expected = makeContentState()
        energyStub.completeHeld(expected)
        XCTAssertEqual(model.energyState(for: "sc_energy"), expected)
        XCTAssertEqual(energyStub.calls.count, 1, "不做定时轮询：完成后再无额外请求")
    }

    func testPageWithoutEnergyComponentDoesNotLoadEnergy() {
        let pageStub = ServiceStubService(context: pageContext)
        let energyStub = ServiceEnergyStubService(context: energyContext)
        pageStub.enqueue(.success(makeServiceOutcome(page: makeServicePageState(), context: pageContext)))
        let (model, intent) = makeIntent(pageStub: pageStub, energyStub: energyStub)

        intent.viewOnAppear()

        XCTAssertEqual(model.contentState, .content)
        XCTAssertTrue(energyStub.calls.isEmpty)
        XCTAssertTrue(model.energyStates.isEmpty)
        XCTAssertNil(model.energyState(for: "sc_energy"))
    }

    func testPageRefreshReloadsEnergyAndPreservesExistingStateUntilResult() {
        let pageStub = ServiceStubService(context: pageContext)
        let energyStub = ServiceEnergyStubService(context: energyContext)
        let firstState = makeContentState(name: "站点 A")
        energyStub.enqueue(firstState)
        pageStub.enqueue(.success(makeServiceOutcome(page: makeEnergyPageState(releaseId: "sr_1"),
                                                     context: pageContext)))
        let (model, intent) = makeIntent(pageStub: pageStub, energyStub: energyStub)
        intent.viewOnAppear()
        XCTAssertEqual(model.energyState(for: "sc_energy"), firstState)
        XCTAssertEqual(energyStub.calls.count, 1)

        // 下拉刷新：页面重载 + 能源数据重新加载；结果未返回期间保留已有内容
        energyStub.hold = true
        pageStub.enqueue(.success(makeServiceOutcome(page: makeEnergyPageState(releaseId: "sr_2"),
                                                     context: pageContext)))
        intent.onRefresh()
        XCTAssertEqual(pageStub.calls.count, 2)
        XCTAssertEqual(energyStub.calls.count, 2)
        XCTAssertEqual(model.page?.releaseId, "sr_2")
        XCTAssertEqual(model.energyState(for: "sc_energy"), firstState, "刷新期间保留已有内容")

        let secondState = makeContentState(name: "站点 B")
        energyStub.completeHeld(secondState)
        XCTAssertEqual(model.energyState(for: "sc_energy"), secondState)
    }

    func testManualEnergyRefreshOnlyReloadsEnergy() {
        let pageStub = ServiceStubService(context: pageContext)
        let energyStub = ServiceEnergyStubService(context: energyContext)
        let firstState = makeContentState(name: "站点 A")
        energyStub.enqueue(firstState)
        pageStub.enqueue(.success(makeServiceOutcome(page: makeEnergyPageState(), context: pageContext)))
        let (model, intent) = makeIntent(pageStub: pageStub, energyStub: energyStub)
        intent.viewOnAppear()
        XCTAssertEqual(energyStub.calls.count, 1)
        XCTAssertEqual(pageStub.calls.count, 1)

        let secondState = makeContentState(name: "站点 B")
        energyStub.enqueue(secondState)
        intent.onEnergyRefresh(componentId: "sc_energy")

        XCTAssertEqual(pageStub.calls.count, 1, "手动刷新能源不重新请求服务页配置")
        XCTAssertEqual(energyStub.calls.count, 2)
        XCTAssertEqual(model.energyState(for: "sc_energy"), secondState)

        // 不存在的组件：零请求
        intent.onEnergyRefresh(componentId: "missing")
        XCTAssertEqual(energyStub.calls.count, 2)
    }

    func testContextChangeClearsEnergyDisplayAndDiscardsLateResponse() {
        let pageStub = ServiceStubService(context: pageContext)
        let energyStub = ServiceEnergyStubService(context: energyContext)
        energyStub.hold = true
        pageStub.enqueue(.success(makeServiceOutcome(page: makeEnergyPageState(), context: pageContext)))
        let (model, intent) = makeIntent(pageStub: pageStub, energyStub: energyStub)
        intent.viewOnAppear()
        XCTAssertEqual(model.energyState(for: "sc_energy"), .loading)
        XCTAssertEqual(energyStub.calls.count, 1)

        // 车辆关系 / 授权上下文变化：清空展示并重新判定
        let newContext = ServiceEnergyContext(isLoggedIn: true,
                                              userId: "user-1",
                                              vin: "LSVAA123456789099")
        energyStub.context = newContext
        intent.onEnergyContextChanged()

        XCTAssertEqual(model.energyState(for: "sc_energy"), .loading, "清空旧展示后进入加载")
        XCTAssertEqual(energyStub.calls.count, 2)
        XCTAssertEqual(energyStub.calls[1].context.vin, "LSVAA123456789099")

        // 旧上下文迟到响应必须丢弃
        let staleState = makeContentState(name: "旧车")
        energyStub.completeHeld(staleState)
        XCTAssertEqual(model.energyState(for: "sc_energy"), .loading, "旧上下文迟到响应不得覆盖")

        let freshState = makeContentState(name: "新车")
        energyStub.completeHeld(freshState)
        XCTAssertEqual(model.energyState(for: "sc_energy"), freshState)
    }

    func testLoginContextChangeClearsEnergyAndReloadsPage() {
        let pageStub = ServiceStubService(context: pageContext)
        let energyStub = ServiceEnergyStubService(context: energyContext)
        energyStub.enqueue(makeContentState())
        pageStub.enqueue(.success(makeServiceOutcome(page: makeEnergyPageState(), context: pageContext)))
        let (model, intent) = makeIntent(pageStub: pageStub, energyStub: energyStub)
        intent.viewOnAppear()
        XCTAssertNotNil(model.energyState(for: "sc_energy"))

        // 撤销授权 / 退出登录场景：上下文变化清空旧能源展示并重载
        let loggedOutPageContext = makeServiceContext(isLoggedIn: false, userId: nil)
        let loggedOutEnergyContext = ServiceEnergyContext(isLoggedIn: false, userId: nil, vin: nil)
        pageStub.context = loggedOutPageContext
        energyStub.context = loggedOutEnergyContext
        pageStub.hold = true
        intent.onContextChanged()

        XCTAssertNil(model.page)
        XCTAssertTrue(model.energyStates.isEmpty, "撤销授权/登录变化清空能源展示")
        XCTAssertEqual(pageStub.calls.count, 2)

        // 重新加载出能源组件后按新上下文重判（未登录 → loginRequired）
        let newPage = makeEnergyPageState(releaseId: "sr_logged_out")
        energyStub.enqueue(.loginRequired)
        pageStub.completeHeld(.success(makeServiceOutcome(page: newPage, context: loggedOutPageContext)))
        XCTAssertEqual(model.page?.releaseId, "sr_logged_out")
        XCTAssertEqual(model.energyState(for: "sc_energy"), .loginRequired)
        XCTAssertEqual(energyStub.calls.count, 2)
    }

    func testUnboundStateAndBindVehicleAction() {
        let pageStub = ServiceStubService(context: pageContext)
        let energyStub = ServiceEnergyStubService(context: ServiceEnergyContext(isLoggedIn: true,
                                                                               userId: "user-1",
                                                                               vin: nil))
        energyStub.enqueue(.unbound)
        pageStub.enqueue(.success(makeServiceOutcome(page: makeEnergyPageState(), context: pageContext)))
        let (model, intent) = makeIntent(pageStub: pageStub, energyStub: energyStub)
        intent.viewOnAppear()
        XCTAssertEqual(model.energyState(for: "sc_energy"), .unbound)
        XCTAssertTrue(model.energyState(for: "sc_energy")?.isBindActionRequired == true)

        let oldTab = AppGlobalState.shared.selectedTab
        intent.onEnergyBindVehicle()
        XCTAssertEqual(AppGlobalState.shared.selectedTab, 2, "401202 / 未绑定引导至车辆绑车入口")
        AppGlobalState.shared.selectedTab = oldTab
    }

    func testFailureStatesAndMessages() {
        let failureStates: [ServiceEnergyState] = [
            .error(.dataSource),
            .error(.unknown),
            .locationUnauthorized,
            .locationUnavailable,
            .empty,
            .noAvailable(radiusStationTotal: 3)
        ]
        let pageStub = ServiceStubService(context: pageContext)
        let energyStub = ServiceEnergyStubService(context: energyContext)
        failureStates.forEach { energyStub.enqueue($0) }
        pageStub.enqueue(.success(makeServiceOutcome(page: makeEnergyPageState(), context: pageContext)))
        let (model, intent) = makeIntent(pageStub: pageStub, energyStub: energyStub)
        intent.viewOnAppear()
        XCTAssertEqual(model.energyState(for: "sc_energy"), failureStates[0])

        for expected in failureStates.dropFirst() {
            intent.onEnergyRefresh(componentId: "sc_energy")
            XCTAssertEqual(model.energyState(for: "sc_energy"), expected)
        }
        XCTAssertEqual(energyStub.calls.count, failureStates.count)
    }

    func testRemovingEnergyComponentClearsEnergyState() {
        let pageStub = ServiceStubService(context: pageContext)
        let energyStub = ServiceEnergyStubService(context: energyContext)
        energyStub.enqueue(makeContentState())
        pageStub.enqueue(.success(makeServiceOutcome(page: makeEnergyPageState(), context: pageContext)))
        let (model, intent) = makeIntent(pageStub: pageStub, energyStub: energyStub)
        intent.viewOnAppear()
        XCTAssertNotNil(model.energyState(for: "sc_energy"))

        pageStub.enqueue(.success(makeServiceOutcome(page: makeServicePageState(releaseId: "sr_grid_only"),
                                                     context: pageContext)))
        intent.onRefresh()
        XCTAssertNil(model.energyState(for: "sc_energy"), "页面移除能源组件后清理旧状态")
        XCTAssertTrue(model.energyStates.isEmpty)
    }
    // MARK: - 可配置跳转位（IOS-APP-DSN-CR-045）

    func testMapTargetClickDispatchesH5AndNativeRoutes() {
        let mapURL = URL(string: "https://example.com/map?from=energy")!
        let h5Config = ServiceEnergyConfig(mapTarget: .h5(mapURL))
        let (h5Spy, h5Intent) = makeRoutingIntent(config: h5Config)
        h5Intent.onEnergyMapTap(componentId: "sc_energy")
        XCTAssertEqual(h5Spy.routedWebURLs, [mapURL])
        XCTAssertNil(h5Spy.toastMessageKey)

        let (nativeSpy, nativeIntent) = makeRoutingIntent(
            config: ServiceEnergyConfig(mapTarget: .native(routeCode: "station.detail",
                                                           params: ["source": "map"])),
            resolver: makeNativeResolver()
        )
        nativeIntent.onEnergyMapTap(componentId: "sc_energy")
        XCTAssertEqual(nativeSpy.routedNativeDestinations,
                       [ServiceNativeDestination(routeCode: "station.detail", params: ["source": "map"])],
                       "地图入口仅执行自身配置，不注入 stationId")
        XCTAssertNil(nativeSpy.toastMessageKey)
    }

    func testMoreTargetClickDispatchesConfiguredRoute() {
        let moreURL = URL(string: "https://example.com/stations?radius=5")!
        let (spy, intent) = makeRoutingIntent(config: ServiceEnergyConfig(moreTarget: .h5(moreURL)))

        intent.onEnergyMoreTap(componentId: "sc_energy")

        XCTAssertEqual(spy.routedWebURLs, [moreURL])
        XCTAssertNil(spy.toastMessageKey)
    }

    func testStationTargetH5InjectsStationIdAndOverridesExistingValue() {
        let configured = URL(string: "https://example.com/station?stationId=configured&foo=bar#detail")!
        let config = ServiceEnergyConfig(stationTarget: .h5(configured))
        let content = makeContentState(config: config, stationId: "42")
        let (spy, intent) = makeRoutingIntent(config: config, content: content)

        intent.onEnergyStationTap(componentId: "sc_energy")

        guard let routed = spy.routedWebURLs.first else {
            return XCTFail("应路由到注入 stationId 后的 H5 URL")
        }
        let components = URLComponents(url: routed, resolvingAgainstBaseURL: false)
        let items = components?.queryItems ?? []
        XCTAssertEqual(items.filter { $0.name == "stationId" }.map(\.value), ["42"],
                       "stationId 取站点 id 字符串并覆盖同名配置值")
        XCTAssertEqual(items.first { $0.name == "foo" }?.value, "bar", "保留其它查询参数")
        XCTAssertEqual(components?.fragment, "detail")
        XCTAssertNil(spy.toastMessageKey)
    }

    func testStationTargetNativeInjectsStationIdAndOverridesConfiguredParam() {
        let config = ServiceEnergyConfig(stationTarget: .native(routeCode: "station.detail",
                                                                params: ["stationId": "configured",
                                                                         "source": "energy"]))
        let content = makeContentState(config: config, stationId: "42")
        let (spy, intent) = makeRoutingIntent(config: config,
                                              content: content,
                                              resolver: makeNativeResolver())

        intent.onEnergyStationTap(componentId: "sc_energy")

        XCTAssertEqual(spy.routedNativeDestinations,
                       [ServiceNativeDestination(routeCode: "station.detail",
                                                 params: ["stationId": "42", "source": "energy"])],
                       "NATIVE params.stationId 必须覆盖同名配置值并保留其它参数")
        XCTAssertNil(spy.toastMessageKey)
    }

    func testStationTargetFallsBackToViewIdentityWhenDTOIdMissing() {
        let config = ServiceEnergyConfig(stationTarget: .native(routeCode: "station.detail", params: [:]))
        let content = makeContentState(config: config, stationId: nil)
        let (spy, intent) = makeRoutingIntent(config: config,
                                              content: content,
                                              resolver: makeNativeResolver())

        intent.onEnergyStationTap(componentId: "sc_energy")

        XCTAssertEqual(spy.routedNativeDestinations.first?.params["stationId"], "ST001")
    }

    func testUnconfiguredOrNoneTargetsAreNotClickableAndNeverToast() {
        // 旧 CRM / CMS 无字段：缺省全部不可点
        let legacyConfig = ServiceEnergyConfig()
        let legacyContent = makeContentState(config: legacyConfig, stationId: "42")
        let (legacySpy, legacyIntent) = makeRoutingIntent(config: legacyConfig,
                                                          content: legacyContent,
                                                          resolver: makeNativeResolver())
        legacyIntent.onEnergyMapTap(componentId: "sc_energy")
        legacyIntent.onEnergyStationTap(componentId: "sc_energy")
        legacyIntent.onEnergyMoreTap(componentId: "sc_energy")
        XCTAssertTrue(legacySpy.routedWebURLs.isEmpty)
        XCTAssertTrue(legacySpy.routedNativeDestinations.isEmpty)
        XCTAssertNil(legacySpy.toastMessageKey, "未配置不可点：不跳转、不报错、不提示占位")

        // 显式 NONE：同样不可点、不提示（能源组件与普通入口 NONE 语义不同）
        let noneConfig = ServiceEnergyConfig(mapTarget: .none,
                                             stationTarget: .none,
                                             moreTarget: .none)
        let noneContent = makeContentState(config: noneConfig, stationId: "42")
        let (noneSpy, noneIntent) = makeRoutingIntent(config: noneConfig,
                                                      content: noneContent,
                                                      resolver: makeNativeResolver())
        noneIntent.onEnergyMapTap(componentId: "sc_energy")
        noneIntent.onEnergyStationTap(componentId: "sc_energy")
        noneIntent.onEnergyMoreTap(componentId: "sc_energy")
        XCTAssertTrue(noneSpy.routedWebURLs.isEmpty)
        XCTAssertTrue(noneSpy.routedNativeDestinations.isEmpty)
        XCTAssertNil(noneSpy.toastMessageKey)
    }

}

/// 记录 Intent 路由 / 提示的测试替身（仅测试使用）。
private final class ServiceEnergyRoutingSpyModel: ServiceModelActionProtocol,
                                                   ServiceModelRouterProtocol,
                                                   ServiceModelStateProtocol {
    var contentState: ServiceTypes.Model.ContentState = .loading
    var page: ServicePageViewState?
    var isRefreshing = false
    var presentationError: ServiceFailure?
    var toastMessageKey: String?
    var lastUpdatedAt: Date?
    var energyStates: [String: ServiceEnergyState] = [:]
    var afterSalesStates: [String: ServiceAfterSalesState] = [:]

    var routedWebURLs: [URL] = []
    var routedNativeDestinations: [ServiceNativeDestination] = []
    var didRouteToVehicleBinding = false

    func energyState(for componentId: String) -> ServiceEnergyState? {
        energyStates[componentId]
    }

    func afterSalesState(for componentId: String) -> ServiceAfterSalesState? {
        afterSalesStates[componentId]
    }

    func displayLoading() {
        contentState = .loading
    }

    func displayError(text: String) {
        contentState = .error(.unknown)
    }

    func displayBlockingError(_ failure: ServiceFailure) {
        contentState = .error(failure)
    }

    func applyPage(_ page: ServicePageViewState, failure: ServiceFailure?) {
        self.page = page
        contentState = .content
        presentationError = failure
    }

    func applyNotModified() {
        isRefreshing = false
    }

    func applyRefreshFailure(_ failure: ServiceFailure) {
        presentationError = failure
    }

    func clearContentForContextChange() {
        page = nil
        energyStates = [:]
        afterSalesStates = [:]
        contentState = .loading
    }

    func setRefreshing(_ refreshing: Bool) {
        isRefreshing = refreshing
    }

    func clearPresentationError() {
        presentationError = nil
    }

    func showToast(messageKey: String) {
        toastMessageKey = messageKey
    }

    func dismissToast() {
        toastMessageKey = nil
    }

    func setEnergyState(_ state: ServiceEnergyState?, for componentId: String) {
        if let state = state {
            energyStates[componentId] = state
        } else {
            energyStates.removeValue(forKey: componentId)
        }
    }

    func clearEnergyStates() {
        energyStates = [:]
    }

    func retainEnergyStates(keeping ids: Set<String>) {}
    func setAfterSalesState(_ state: ServiceAfterSalesState?, for componentId: String) {
        if let state = state {
            afterSalesStates[componentId] = state
        } else {
            afterSalesStates.removeValue(forKey: componentId)
        }
    }
    func clearAfterSalesStates() {
        afterSalesStates = [:]
    }
    func retainAfterSalesStates(keeping ids: Set<String>) {}

    func closeScreen() {}

    func routeToWeb(_ url: URL) {
        routedWebURLs.append(url)
    }

    func routeToNative(_ destination: ServiceNativeDestination) {
        routedNativeDestinations.append(destination)
    }

    func routeToVehicleBinding() {
        didRouteToVehicleBinding = true
    }
}
