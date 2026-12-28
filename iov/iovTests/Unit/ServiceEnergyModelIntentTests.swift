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
                                  radiusStationTotal: Int = 3) -> ServiceEnergyState {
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
                                                    longitude: 121.48)
        return .content(ServiceEnergyContentState(config: ServiceEnergyConfig(),
                                                  location: location,
                                                  station: station,
                                                  total: total,
                                                  radiusStationTotal: radiusStationTotal))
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
            .locationStale(ServiceEnergyLocation(latitude: 31.23, longitude: 121.47,
                                                 quality: .stale,
                                                 collectedAt: Date(timeIntervalSince1970: 1_800_000_000),
                                                 expiresAt: Date(timeIntervalSince1970: 1_799_999_000))),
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
}
