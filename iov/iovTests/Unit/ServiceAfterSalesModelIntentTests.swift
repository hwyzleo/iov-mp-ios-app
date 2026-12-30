//
//  ServiceAfterSalesModelIntentTests.swift
//  iovTests
//
//  Created by CR IOS-APP-DSN-CR-048 on 2026/12/30.
//

import XCTest
@testable import iov

/// CR-048：售后组件 MVI 编排、位置上下文丢弃、四跳转位、预约禁用与原生路由分派。
final class ServiceAfterSalesModelIntentTests: XCTestCase {

    private let pageContext = makeServiceContext(isLoggedIn: true, userId: "user-1")
    private let afterSalesContext = makeAfterSalesContext()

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

    // MARK: - 夹具

    private func makeContentState(stores: [ServiceAfterSalesStore] = [makeAfterSalesStore()],
                                  config: ServiceAfterSalesConfig = ServiceAfterSalesConfig(),
                                  stale: Bool = false) -> ServiceAfterSalesState {
        let location = ServiceEnergyLocation(
            latitude: 31.2304,
            longitude: 121.4737,
            quality: stale ? .stale : .valid,
            collectedAt: Date(timeIntervalSince1970: 1_800_000_000),
            expiresAt: Date(timeIntervalSince1970: 1_800_003_600)
        )
        return .content(ServiceAfterSalesContentState(config: config,
                                                      location: location,
                                                      stores: stores))
    }

    private func makeIntent(pageStub: ServiceStubService,
                            afterSalesStub: ServiceAfterSalesStubService) -> (ServiceModel, ServiceIntent) {
        let model = ServiceModel()
        let intent = ServiceIntent(model: model,
                                   service: pageStub,
                                   afterSalesService: afterSalesStub)
        return (model, intent)
    }

    private func makeRoutingIntent(config: ServiceAfterSalesConfig,
                                   state: ServiceAfterSalesState?,
                                   context: ServiceAfterSalesContext = makeAfterSalesContext())
        -> (AfterSalesRoutingSpyModel, ServiceIntent) {
        let spy = AfterSalesRoutingSpyModel()
        spy.page = makeAfterSalesPageState(config: config)
        spy.afterSalesStates["sc_after_sales"] = state
        let pageStub = ServiceStubService(context: pageContext)
        let afterSalesStub = ServiceAfterSalesStubService(context: context)
        let intent = ServiceIntent(model: spy,
                                   service: pageStub,
                                   afterSalesService: afterSalesStub)
        return (spy, intent)
    }

    // MARK: - 进入加载 / 刷新 / 无轮询

    func testAfterSalesLoadsOnPageAppearWithLoadingThenContentAndNoPolling() {
        let pageStub = ServiceStubService(context: pageContext)
        let afterSalesStub = ServiceAfterSalesStubService(context: afterSalesContext)
        afterSalesStub.holdNearby = true
        let page = makeAfterSalesPageState()
        pageStub.enqueue(.success(makeServiceOutcome(page: page, context: pageContext)))
        let (model, intent) = makeIntent(pageStub: pageStub, afterSalesStub: afterSalesStub)

        intent.viewOnAppear()

        XCTAssertEqual(model.contentState, .content)
        XCTAssertEqual(model.page?.releaseId, "sr_after_sales")
        XCTAssertEqual(model.afterSalesState(for: "sc_after_sales"), .loading, "进入售后组件先进入加载态")
        XCTAssertEqual(afterSalesStub.nearbyCalls.count, 1)
        XCTAssertEqual(afterSalesStub.nearbyCalls[0].config.radiusMeters, 5000)
        let expected = makeContentState()
        afterSalesStub.completeHeldNearby(expected)
        XCTAssertEqual(model.afterSalesState(for: "sc_after_sales"), expected)
        XCTAssertEqual(afterSalesStub.nearbyCalls.count, 1, "不做定时轮询：完成后再无额外请求")

        // 重复 appear 不重复请求
        intent.viewOnAppear()
        XCTAssertEqual(afterSalesStub.nearbyCalls.count, 1)
    }

    func testPageWithoutAfterSalesComponentDoesNotLoad() {
        let pageStub = ServiceStubService(context: pageContext)
        let afterSalesStub = ServiceAfterSalesStubService(context: afterSalesContext)
        pageStub.enqueue(.success(makeServiceOutcome(page: makeServicePageState(), context: pageContext)))
        let (model, intent) = makeIntent(pageStub: pageStub, afterSalesStub: afterSalesStub)

        intent.viewOnAppear()

        XCTAssertEqual(model.contentState, .content)
        XCTAssertTrue(afterSalesStub.nearbyCalls.isEmpty)
        XCTAssertTrue(model.afterSalesStates.isEmpty)
        XCTAssertNil(model.afterSalesState(for: "sc_after_sales"))
    }

    func testManualRefreshReloadsOnlyAfterSalesAndPageRefreshReloadsBoth() {
        let pageStub = ServiceStubService(context: pageContext)
        let afterSalesStub = ServiceAfterSalesStubService(context: afterSalesContext)
        let first = makeContentState(stores: [makeAfterSalesStore(dealershipCode: "DC1")])
        let second = makeContentState(stores: [makeAfterSalesStore(dealershipCode: "DC2")])
        afterSalesStub.enqueueNearby(first)
        pageStub.enqueue(.success(makeServiceOutcome(page: makeAfterSalesPageState(releaseId: "sr_1"),
                                                     context: pageContext)))
        let (model, intent) = makeIntent(pageStub: pageStub, afterSalesStub: afterSalesStub)
        intent.viewOnAppear()
        XCTAssertEqual(model.afterSalesState(for: "sc_after_sales"), first)

        afterSalesStub.enqueueNearby(second)
        intent.onAfterSalesRefresh(componentId: "sc_after_sales")
        XCTAssertEqual(pageStub.calls.count, 1, "售后手动刷新不重请求服务页配置")
        XCTAssertEqual(afterSalesStub.nearbyCalls.count, 2)
        XCTAssertEqual(model.afterSalesState(for: "sc_after_sales"), second)

        // 页面下拉刷新：服务页 + 售后动态数据一并重载
        afterSalesStub.enqueueNearby(first)
        pageStub.enqueue(.success(makeServiceOutcome(page: makeAfterSalesPageState(releaseId: "sr_2"),
                                                     context: pageContext)))
        intent.onRefresh()
        XCTAssertEqual(pageStub.calls.count, 2)
        XCTAssertEqual(afterSalesStub.nearbyCalls.count, 3)
        XCTAssertEqual(model.afterSalesState(for: "sc_after_sales"), first)

        // 不存在的组件零请求
        intent.onAfterSalesRefresh(componentId: "missing")
        XCTAssertEqual(afterSalesStub.nearbyCalls.count, 3)
    }

    func testRemovingAfterSalesComponentClearsState() {
        let pageStub = ServiceStubService(context: pageContext)
        let afterSalesStub = ServiceAfterSalesStubService(context: afterSalesContext)
        afterSalesStub.enqueueNearby(makeContentState())
        pageStub.enqueue(.success(makeServiceOutcome(page: makeAfterSalesPageState(), context: pageContext)))
        let (model, intent) = makeIntent(pageStub: pageStub, afterSalesStub: afterSalesStub)
        intent.viewOnAppear()
        XCTAssertNotNil(model.afterSalesState(for: "sc_after_sales"))

        pageStub.enqueue(.success(makeServiceOutcome(page: makeServicePageState(releaseId: "sr_grid_only"),
                                                     context: pageContext)))
        intent.onRefresh()
        XCTAssertNil(model.afterSalesState(for: "sc_after_sales"))
        XCTAssertTrue(model.afterSalesStates.isEmpty)
    }

    // MARK: - 上下文 / 迟到响应

    func testContextChangeClearsAfterSalesAndDiscardsLateResponse() {
        let pageStub = ServiceStubService(context: pageContext)
        let afterSalesStub = ServiceAfterSalesStubService(context: afterSalesContext)
        afterSalesStub.holdNearby = true
        pageStub.enqueue(.success(makeServiceOutcome(page: makeAfterSalesPageState(), context: pageContext)))
        let (model, intent) = makeIntent(pageStub: pageStub, afterSalesStub: afterSalesStub)
        intent.viewOnAppear()
        XCTAssertEqual(model.afterSalesState(for: "sc_after_sales"), .loading)
        XCTAssertEqual(afterSalesStub.nearbyCalls.count, 1)

        let newContext = makeAfterSalesContext(vin: "LSVAA123456789099")
        afterSalesStub.context = newContext
        intent.onAfterSalesContextChanged()
        XCTAssertEqual(model.afterSalesState(for: "sc_after_sales"), .loading, "清空旧展示后进入加载")
        XCTAssertEqual(afterSalesStub.nearbyCalls.count, 2)

        let staleState = makeContentState(stores: [makeAfterSalesStore(dealershipCode: "OLD")])
        afterSalesStub.completeHeldNearby(staleState)
        XCTAssertEqual(model.afterSalesState(for: "sc_after_sales"), .loading, "旧上下文迟到响应不得覆盖")

        let freshState = makeContentState(stores: [makeAfterSalesStore(dealershipCode: "NEW")])
        afterSalesStub.completeHeldNearby(freshState)
        XCTAssertEqual(model.afterSalesState(for: "sc_after_sales"), freshState)
    }

    func testResponseForChangedContextIsDiscardedEvenSameGeneration() {
        let pageStub = ServiceStubService(context: pageContext)
        let afterSalesStub = ServiceAfterSalesStubService(context: afterSalesContext)
        afterSalesStub.holdNearby = true
        pageStub.enqueue(.success(makeServiceOutcome(page: makeAfterSalesPageState(), context: pageContext)))
        let (model, intent) = makeIntent(pageStub: pageStub, afterSalesStub: afterSalesStub)
        intent.viewOnAppear()
        afterSalesStub.context = makeAfterSalesContext(userId: "user-2")
        afterSalesStub.completeHeldNearby(makeContentState())
        XCTAssertEqual(model.afterSalesState(for: "sc_after_sales"), .loading,
                       "上下文已变化时迟到响应必须丢弃")
    }

    func testLoginContextChangeClearsAfterSalesAndRecomputes() {
        let pageStub = ServiceStubService(context: pageContext)
        let afterSalesStub = ServiceAfterSalesStubService(context: afterSalesContext)
        afterSalesStub.enqueueNearby(makeContentState())
        pageStub.enqueue(.success(makeServiceOutcome(page: makeAfterSalesPageState(), context: pageContext)))
        let (model, intent) = makeIntent(pageStub: pageStub, afterSalesStub: afterSalesStub)
        intent.viewOnAppear()
        XCTAssertNotNil(model.afterSalesState(for: "sc_after_sales"))

        let loggedOutPageContext = makeServiceContext(isLoggedIn: false, userId: nil)
        let loggedOutAfterSalesContext = makeAfterSalesContext(isLoggedIn: false, vin: nil)
        pageStub.context = loggedOutPageContext
        afterSalesStub.context = loggedOutAfterSalesContext
        afterSalesStub.enqueueNearby(.loginRequired)
        pageStub.hold = true
        intent.onContextChanged()

        XCTAssertNil(model.page)
        XCTAssertTrue(model.afterSalesStates.isEmpty, "登录态变化清空售后展示")
        XCTAssertEqual(pageStub.calls.count, 2)

        afterSalesStub.enqueueNearby(.loginRequired)
        pageStub.completeHeld(.success(makeServiceOutcome(page: makeAfterSalesPageState(releaseId: "sr_out"),
                                                          context: loggedOutPageContext)))
        XCTAssertEqual(model.afterSalesState(for: "sc_after_sales"), .loginRequired)
    }

    func testAfterSalesLoginResumesOnceAfterLoginGate() {
        let pageStub = ServiceStubService(context: pageContext)
        let afterSalesStub = ServiceAfterSalesStubService(context: makeAfterSalesContext(isLoggedIn: false,
                                                                                         userId: nil,
                                                                                         vin: nil))
        afterSalesStub.enqueueNearby(.loginRequired)
        pageStub.enqueue(.success(makeServiceOutcome(page: makeAfterSalesPageState(), context: pageContext)))
        let (model, intent) = makeIntent(pageStub: pageStub, afterSalesStub: afterSalesStub)
        intent.viewOnAppear()
        XCTAssertEqual(model.afterSalesState(for: "sc_after_sales"), .loginRequired)
        XCTAssertEqual(afterSalesStub.nearbyCalls.count, 1)

        let gate = ServiceFakeLoginGate(isLoggedIn: false)
        let coordinator = ServiceLoginCoordinator(gate: gate)
        let handled = coordinator.requireLogin {
            afterSalesStub.context = makeAfterSalesContext()
            afterSalesStub.enqueueNearby(self.makeContentState())
            intent.onAfterSalesLogin(componentId: "sc_after_sales")
        }
        XCTAssertFalse(handled)
        XCTAssertEqual(afterSalesStub.nearbyCalls.count, 1)

        gate.completeLogin()
        XCTAssertEqual(afterSalesStub.nearbyCalls.count, 2, "登录成功后自动续跑一次")
        XCTAssertEqual(model.afterSalesState(for: "sc_after_sales"),
                       makeContentState(), "续跑后应用新状态")
        gate.completeLogin()
        XCTAssertEqual(afterSalesStub.nearbyCalls.count, 2, "重复登录事件不重复续跑")
    }

    // MARK: - 四跳转位 / 无门店 / 预约禁用

    func testWithStoreAllFourTargetsInjectOrOverrideDealershipCodeForNative() {
        let config = ServiceAfterSalesConfig(
            imageTarget: .native(routeCode: "service.aftersales.store",
                                 params: ["dealershipCode": "configured"]),
            storeTarget: .native(routeCode: "service.aftersales.store",
                                 params: ["dealershipCode": "configured"]),
            bookingTarget: .native(routeCode: "service.aftersales.booking",
                                   params: ["dealershipCode": "configured"]),
            moreTarget: .native(routeCode: "service.aftersales.storeList",
                                params: ["dealershipCode": "configured"])
        )
        let state = makeContentState(config: config)
        let (spy, intent) = makeRoutingIntent(config: config, state: state)

        intent.onAfterSalesImageTap(componentId: "sc_after_sales")
        intent.onAfterSalesStoreTap(componentId: "sc_after_sales")
        intent.onAfterSalesBookingTap(componentId: "sc_after_sales")
        intent.onAfterSalesMoreTap(componentId: "sc_after_sales")

        XCTAssertEqual(spy.routedNativeDestinations, [
            ServiceNativeDestination(routeCode: "service.aftersales.store",
                                     params: ["dealershipCode": "DC001"]),
            ServiceNativeDestination(routeCode: "service.aftersales.store",
                                     params: ["dealershipCode": "DC001"]),
            ServiceNativeDestination(routeCode: "service.aftersales.booking",
                                     params: ["dealershipCode": "DC001"]),
            ServiceNativeDestination(routeCode: "service.aftersales.storeList",
                                     params: ["dealershipCode": "DC001"])
        ], "四跳转位互不覆盖；NATIVE 统一写入 / 覆盖 dealershipCode")
        XCTAssertNil(spy.toastMessageKey)
        XCTAssertTrue(spy.routedWebURLs.isEmpty)
    }

    func testH5TargetsAreNotAppendedWithDealershipCode() {
        let imageURL = URL(string: "https://example.com/image?x=1")!
        let storeURL = URL(string: "https://example.com/store?x=2")!
        let bookingURL = URL(string: "https://example.com/booking?x=3")!
        let moreURL = URL(string: "https://example.com/more?x=4")!
        let config = ServiceAfterSalesConfig(imageTarget: .h5(imageURL),
                                             storeTarget: .h5(storeURL),
                                             bookingTarget: .h5(bookingURL),
                                             moreTarget: .h5(moreURL))
        let state = makeContentState(config: config)
        let (spy, intent) = makeRoutingIntent(config: config, state: state)

        intent.onAfterSalesImageTap(componentId: "sc_after_sales")
        intent.onAfterSalesStoreTap(componentId: "sc_after_sales")
        intent.onAfterSalesBookingTap(componentId: "sc_after_sales")
        intent.onAfterSalesMoreTap(componentId: "sc_after_sales")

        XCTAssertEqual(spy.routedWebURLs, [imageURL, storeURL, bookingURL, moreURL],
                       "H5 保持原 URL，不追加 dealershipCode query")
        XCTAssertNil(spy.toastMessageKey)
    }

    func testBookingDisabledWhenCanInitiateBookingFalseNilOrUnknown() {
        for bookingFlag in [false, nil] as [Bool?] {
            let config = ServiceAfterSalesConfig(
                bookingTarget: .h5(URL(string: "https://example.com/booking")!)
            )
            let store = makeAfterSalesStore(dealershipCode: "DC001", canInitiateBooking: bookingFlag)
            let state = makeContentState(stores: [store], config: config)
            let (spy, intent) = makeRoutingIntent(config: config, state: state)

            intent.onAfterSalesBookingTap(componentId: "sc_after_sales")

            XCTAssertTrue(spy.routedWebURLs.isEmpty, "canInitiateBooking=\(String(describing: bookingFlag)) 禁用不跳")
            XCTAssertTrue(spy.routedNativeDestinations.isEmpty)
            XCTAssertNil(spy.toastMessageKey)
        }
    }

    func testNoStoreDisablesStoreAndBookingButKeepsImageAndMore() {
        let imageURL = URL(string: "https://example.com/image")!
        let moreURL = URL(string: "https://example.com/more")!
        let h5Config = ServiceAfterSalesConfig(
            imageTarget: .native(routeCode: "service.aftersales.store", params: [:]),
            storeTarget: .h5(URL(string: "https://example.com/store")!),
            bookingTarget: .h5(URL(string: "https://example.com/booking")!),
            moreTarget: .h5(moreURL)
        )
        let emptyState = ServiceAfterSalesState.empty
        let (h5Spy, h5Intent) = makeRoutingIntent(config: h5Config, state: emptyState)
        h5Intent.onAfterSalesImageTap(componentId: "sc_after_sales")
        h5Intent.onAfterSalesStoreTap(componentId: "sc_after_sales")
        h5Intent.onAfterSalesBookingTap(componentId: "sc_after_sales")
        h5Intent.onAfterSalesMoreTap(componentId: "sc_after_sales")
        XCTAssertTrue(h5Spy.routedNativeDestinations.isEmpty)
        XCTAssertEqual(h5Spy.routedWebURLs, [moreURL],
                       "store/booking 无门店禁用；无门店 NATIVE image 缺必填参数不跳空页；H5 more 仍可跳")
        XCTAssertEqual(h5Spy.toastMessageKey, "service_after_sales_target_unavailable")

        // H5 image / more 无门店仍按配置可跳转
        let h5OnlyConfig = ServiceAfterSalesConfig(
            imageTarget: .h5(imageURL),
            storeTarget: .h5(URL(string: "https://example.com/store")!),
            bookingTarget: .h5(URL(string: "https://example.com/booking")!),
            moreTarget: .h5(moreURL)
        )
        let (h5OnlySpy, h5OnlyIntent) = makeRoutingIntent(config: h5OnlyConfig, state: .empty)
        h5OnlyIntent.onAfterSalesImageTap(componentId: "sc_after_sales")
        h5OnlyIntent.onAfterSalesStoreTap(componentId: "sc_after_sales")
        h5OnlyIntent.onAfterSalesBookingTap(componentId: "sc_after_sales")
        h5OnlyIntent.onAfterSalesMoreTap(componentId: "sc_after_sales")
        XCTAssertEqual(h5OnlySpy.routedWebURLs, [imageURL, moreURL],
                       "无门店 image/more 仍按配置；store/booking 禁用")
        XCTAssertNil(h5OnlySpy.toastMessageKey)
    }

    func testNoneAndUnknownTargetsAreNotClickable() {
        let config = ServiceAfterSalesConfig(imageTarget: .none,
                                             storeTarget: .none,
                                             bookingTarget: .none,
                                             moreTarget: .none)
        let state = makeContentState(config: config)
        let (spy, intent) = makeRoutingIntent(config: config, state: state)
        intent.onAfterSalesImageTap(componentId: "sc_after_sales")
        intent.onAfterSalesStoreTap(componentId: "sc_after_sales")
        intent.onAfterSalesBookingTap(componentId: "sc_after_sales")
        intent.onAfterSalesMoreTap(componentId: "sc_after_sales")
        XCTAssertTrue(spy.routedWebURLs.isEmpty)
        XCTAssertTrue(spy.routedNativeDestinations.isEmpty)
        XCTAssertNil(spy.toastMessageKey)
    }

    // MARK: - 原生路由注册表 / routeToNative

    func testProductionRegistryRegistersThreeAfterSalesRoutesWithParamValidation() {
        XCTAssertFalse(ServiceNativeRouteRegistry.production.isEmpty)
        let resolver = ServiceTargetResolver()

        let store = resolver.resolve(.native(routeCode: "service.aftersales.store",
                                             params: ["DealershipCode": "  DC001  "]))
        XCTAssertEqual(store, .success(.native(ServiceNativeDestination(
            routeCode: "service.aftersales.store",
            params: ["dealershipCode": "DC001"]
        ))))

        XCTAssertEqual(resolver.resolve(.native(routeCode: "service.aftersales.store", params: [:])),
                       .failure(.invalidNativeParameters))
        XCTAssertEqual(resolver.resolve(.native(routeCode: "service.aftersales.store",
                                                params: ["dealershipCode": "  "])),
                       .failure(.invalidNativeParameters))
        XCTAssertEqual(resolver.resolve(.native(routeCode: "service.aftersales.store",
                                                params: ["dealershipCode": "DC1", "extra": "x"])),
                       .failure(.invalidNativeParameters))

        let booking = resolver.resolve(.native(routeCode: "service.aftersales.booking",
                                               params: ["dealershipCode": " DC002 "]))
        XCTAssertEqual(booking, .success(.native(ServiceNativeDestination(
            routeCode: "service.aftersales.booking",
            params: ["dealershipCode": "DC002"]
        ))))
        XCTAssertEqual(resolver.resolve(.native(routeCode: "service.aftersales.booking", params: [:])),
                       .failure(.invalidNativeParameters))

        let listWithout = resolver.resolve(.native(routeCode: "service.aftersales.storeList", params: [:]))
        XCTAssertEqual(listWithout, .success(.native(ServiceNativeDestination(
            routeCode: "service.aftersales.storeList",
            params: [:]
        ))))
        let listBlank = resolver.resolve(.native(routeCode: "service.aftersales.storeList",
                                                 params: ["dealershipCode": "   "]))
        XCTAssertEqual(listBlank, .success(.native(ServiceNativeDestination(
            routeCode: "service.aftersales.storeList",
            params: [:]
        ))), "storeList 空参数归一 nil 允许")
        let listHighlight = resolver.resolve(.native(routeCode: "service.aftersales.storeList",
                                                     params: ["DealershipCode": " DC003 "]))
        XCTAssertEqual(listHighlight, .success(.native(ServiceNativeDestination(
            routeCode: "service.aftersales.storeList",
            params: ["dealershipCode": "DC003"]
        ))))
        XCTAssertEqual(resolver.resolve(.native(routeCode: "service.aftersales.storeList",
                                                params: ["extra": "x"])),
                       .failure(.invalidNativeParameters))

        XCTAssertEqual(resolver.resolve(.native(routeCode: "service.unknown", params: [:])),
                       .failure(.unsupportedNativeRoute))
    }

    func testModelRouteToNativeDispatchesTypedRoutesAndRejectsInvalidParams() {
        let model = ServiceModel()

        model.routeToNative(ServiceNativeDestination(routeCode: "service.aftersales.store",
                                                     params: ["dealershipCode": " DC001 "]))
        XCTAssertEqual(AppRouter.shared.routeStack.last,
                       .service(.afterSalesStore(dealershipCode: "DC001")))

        model.routeToNative(ServiceNativeDestination(routeCode: "service.aftersales.storeList",
                                                     params: ["dealershipCode": "DC001"]))
        XCTAssertEqual(AppRouter.shared.routeStack.last,
                       .service(.afterSalesStoreList(highlightDealershipCode: "DC001")))

        model.routeToNative(ServiceNativeDestination(routeCode: "service.aftersales.storeList",
                                                     params: [:]))
        XCTAssertEqual(AppRouter.shared.routeStack.last,
                       .service(.afterSalesStoreList(highlightDealershipCode: nil)))

        model.routeToNative(ServiceNativeDestination(routeCode: "service.aftersales.booking",
                                                     params: ["dealershipCode": "DC002"]))
        XCTAssertEqual(AppRouter.shared.routeStack.last,
                       .service(.afterSalesBooking(dealershipCode: "DC002")))

        let stackCount = AppRouter.shared.routeStack.count
        model.routeToNative(ServiceNativeDestination(routeCode: "service.aftersales.store", params: [:]))
        XCTAssertEqual(model.toastMessageKey, "service_after_sales_target_unavailable")
        XCTAssertEqual(AppRouter.shared.routeStack.count, stackCount)
        model.dismissToast()

        model.routeToNative(ServiceNativeDestination(routeCode: "service.aftersales.booking",
                                                     params: ["dealershipCode": "  "]))
        XCTAssertEqual(model.toastMessageKey, "service_after_sales_target_unavailable")
        XCTAssertEqual(AppRouter.shared.routeStack.count, stackCount)
        model.dismissToast()

        model.routeToNative(ServiceNativeDestination(routeCode: "service.aftersales.store",
                                                     params: ["dealershipCode": "DC001", "extra": "1"]))
        XCTAssertEqual(model.toastMessageKey, "service_after_sales_target_unavailable")
        XCTAssertEqual(AppRouter.shared.routeStack.count, stackCount)
        model.dismissToast()

        model.routeToNative(ServiceNativeDestination(routeCode: "service.unknown", params: [:]))
        XCTAssertEqual(model.toastMessageKey, "service_after_sales_target_unavailable")
        XCTAssertEqual(AppRouter.shared.routeStack.count, stackCount)
    }
}

/// 记录 Intent 路由 / 提示的售后测试替身（仅测试使用）。
private final class AfterSalesRoutingSpyModel: ServiceModelActionProtocol,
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

    func energyState(for componentId: String) -> ServiceEnergyState? {
        energyStates[componentId]
    }

    func afterSalesState(for componentId: String) -> ServiceAfterSalesState? {
        afterSalesStates[componentId]
    }

    func displayLoading() { contentState = .loading }
    func displayError(text: String) { contentState = .error(.unknown) }
    func displayBlockingError(_ failure: ServiceFailure) { contentState = .error(failure) }
    func applyPage(_ page: ServicePageViewState, failure: ServiceFailure?) {
        self.page = page
        contentState = .content
        presentationError = failure
    }
    func applyNotModified() { isRefreshing = false }
    func applyRefreshFailure(_ failure: ServiceFailure) { presentationError = failure }
    func clearContentForContextChange() {
        page = nil
        energyStates = [:]
        afterSalesStates = [:]
        contentState = .loading
    }
    func setRefreshing(_ refreshing: Bool) { isRefreshing = refreshing }
    func clearPresentationError() { presentationError = nil }
    func showToast(messageKey: String) { toastMessageKey = messageKey }
    func dismissToast() { toastMessageKey = nil }
    func setEnergyState(_ state: ServiceEnergyState?, for componentId: String) {
        if let state = state { energyStates[componentId] = state } else { energyStates.removeValue(forKey: componentId) }
    }
    func clearEnergyStates() { energyStates = [:] }
    func retainEnergyStates(keeping ids: Set<String>) {}
    func setAfterSalesState(_ state: ServiceAfterSalesState?, for componentId: String) {
        if let state = state { afterSalesStates[componentId] = state } else { afterSalesStates.removeValue(forKey: componentId) }
    }
    func clearAfterSalesStates() { afterSalesStates = [:] }
    func retainAfterSalesStates(keeping ids: Set<String>) {}
    func closeScreen() {}
    func routeToWeb(_ url: URL) { routedWebURLs.append(url) }
    func routeToNative(_ destination: ServiceNativeDestination) { routedNativeDestinations.append(destination) }
    func routeToVehicleBinding() {}
}
