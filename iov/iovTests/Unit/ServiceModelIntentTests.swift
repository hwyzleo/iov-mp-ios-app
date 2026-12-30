//
//  ServiceModelIntentTests.swift
//  iovTests
//
//  Created by CR IOS-APP-DSN-CR-044 on 2026/12/25.
//

import XCTest
@testable import iov

/// CR-044：服务页 MVI（加载 / 刷新 / 失败保留 / 重试 / 代次与上下文丢弃 / 目标解析 / 登录门禁）。
final class ServiceModelIntentTests: XCTestCase {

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

    // MARK: - 加载 / 防重复 / 刷新

    func testViewOnAppearLoadsAndRepeatedAppearDoesNotDuplicate() {
        let model = ServiceModel()
        let stub = ServiceStubService()
        let page = makeServicePageState(releaseId: "sr_1")
        stub.enqueue(.success(makeServiceOutcome(page: page, context: stub.context)))
        let intent = ServiceIntent(model: model, service: stub)

        intent.viewOnAppear()
        XCTAssertEqual(stub.calls.count, 1)
        XCTAssertEqual(model.contentState, .content)
        XCTAssertEqual(model.page?.releaseId, "sr_1")
        XCTAssertNil(model.presentationError)

        // 已有同上下文内容：重复 appear 不重复请求
        intent.viewOnAppear()
        XCTAssertEqual(stub.calls.count, 1)

        // 下拉刷新：真实发起请求并应用新版本
        stub.enqueue(.success(makeServiceOutcome(page: makeServicePageState(releaseId: "sr_2"),
                                                 context: stub.context)))
        intent.onRefresh()
        XCTAssertEqual(stub.calls.count, 2)
        XCTAssertEqual(model.page?.releaseId, "sr_2")
        XCTAssertFalse(model.isRefreshing)
    }

    func testInFlightRefreshPreventsDuplicateRequest() {
        let model = ServiceModel()
        let stub = ServiceStubService()
        stub.hold = true
        let intent = ServiceIntent(model: model, service: stub)

        intent.viewOnAppear()
        XCTAssertEqual(stub.calls.count, 1)
        XCTAssertEqual(model.contentState, .loading)
        intent.viewOnAppear()
        XCTAssertEqual(stub.calls.count, 1, "首屏请求在途时重复 appear 不重复请求")

        stub.completeHeld(.success(makeServiceOutcome(page: makeServicePageState(releaseId: "sr_1"),
                                                      context: stub.context)))
        XCTAssertEqual(model.page?.releaseId, "sr_1")

        stub.hold = true
        intent.onRefresh()
        XCTAssertEqual(stub.calls.count, 2)
        XCTAssertTrue(model.isRefreshing)
        intent.onRefresh()
        XCTAssertEqual(stub.calls.count, 2, "刷新请求在途时重复下拉不重复请求")
        stub.completeHeld(.success(makeServiceOutcome(page: makeServicePageState(releaseId: "sr_2"),
                                                      context: stub.context)))
        XCTAssertEqual(model.page?.releaseId, "sr_2")
    }

    // MARK: - 错误 / 重试 / 刷新失败保留

    func testFirstScreenErrorAndRetry() {
        let model = ServiceModel()
        let stub = ServiceStubService()
        stub.enqueue(.failure(.network))
        let intent = ServiceIntent(model: model, service: stub)

        intent.viewOnAppear()
        XCTAssertEqual(model.contentState, .error(.network))
        XCTAssertNil(model.page)

        stub.enqueue(.success(makeServiceOutcome(page: makeServicePageState(releaseId: "sr_retry"),
                                                 context: stub.context)))
        intent.onRetry()
        XCTAssertEqual(model.contentState, .content)
        XCTAssertEqual(model.page?.releaseId, "sr_retry")
        XCTAssertEqual(stub.calls.count, 2)
    }

    func testRefreshFailureKeepsExistingContentAndShowsNonBlockingError() {
        let model = ServiceModel()
        let stub = ServiceStubService()
        let existing = makeServicePageState(releaseId: "sr_existing")
        stub.enqueue(.success(makeServiceOutcome(page: existing, context: stub.context)))
        let intent = ServiceIntent(model: model, service: stub)
        intent.viewOnAppear()
        XCTAssertEqual(model.contentState, .content)

        // 刷新返回兜底缓存但携带失败 → 保留已有内容 + 非阻塞错误
        stub.enqueue(.success(makeServiceOutcome(page: makeServicePageState(releaseId: "sr_other"),
                                                 source: .cache,
                                                 failure: .network,
                                                 context: stub.context)))
        intent.onRefresh()
        XCTAssertEqual(model.contentState, .content)
        XCTAssertEqual(model.page?.releaseId, "sr_existing")
        XCTAssertEqual(model.presentationError, .network)

        intent.onDismissPresentationError()
        XCTAssertNil(model.presentationError)

        // 刷新直接失败同样保留内容
        stub.enqueue(.failure(.temporarilyUnavailable))
        intent.onRefresh()
        XCTAssertEqual(model.contentState, .content)
        XCTAssertEqual(model.page?.releaseId, "sr_existing")
        XCTAssertEqual(model.presentationError, .temporarilyUnavailable)
        XCTAssertFalse(model.isRefreshing)
    }

    // MARK: - 304 命中缓存

    func testNotModifiedWithoutExistingPageAppliesCachedPage() {
        let model = ServiceModel()
        let stub = ServiceStubService()
        let cachedPage = makeServicePageState(releaseId: "sr_cached")
        stub.enqueue(.success(makeServiceOutcome(page: cachedPage,
                                                 source: .cache,
                                                 isNotModified: true,
                                                 context: stub.context)))
        let intent = ServiceIntent(model: model, service: stub)

        intent.viewOnAppear()

        XCTAssertEqual(model.contentState, .content, "304 命中缓存时不得因 Model 无页面而进入 empty")
        XCTAssertEqual(model.page, cachedPage)
        XCTAssertEqual(model.page?.releaseId, "sr_cached")
        XCTAssertNil(model.presentationError)
    }

    func testNotModifiedReplacesExistingPageWithDifferentReleaseId() {
        let model = ServiceModel()
        let stub = ServiceStubService()
        let oldPage = makeServicePageState(releaseId: "sr_old")
        let cachedPage = makeServicePageState(releaseId: "sr_cached")
        stub.enqueue(.success(makeServiceOutcome(page: oldPage, context: stub.context)))
        let intent = ServiceIntent(model: model, service: stub)
        intent.viewOnAppear()
        XCTAssertEqual(model.page?.releaseId, "sr_old")
        XCTAssertEqual(model.contentState, .content)

        stub.enqueue(.success(makeServiceOutcome(page: cachedPage,
                                                 source: .cache,
                                                 isNotModified: true,
                                                 context: stub.context)))
        intent.onRefresh()

        XCTAssertEqual(model.contentState, .content)
        XCTAssertEqual(model.page, cachedPage, "releaseId 不一致时 304 缓存页必须替换旧页")
        XCTAssertEqual(model.page?.releaseId, "sr_cached")
        XCTAssertNil(model.presentationError)
    }

    func testEmptyOrAllUnknownOutcomeFallsBackToDefaultConfig() {
        let model = ServiceModel()
        let stub = ServiceStubService()
        stub.enqueue(.success(makeServiceOutcome(page: .empty, context: stub.context)))
        let intent = ServiceIntent(model: model, service: stub)

        intent.viewOnAppear()
        XCTAssertEqual(model.contentState, .content)
        XCTAssertEqual(model.page?.components.count, ServiceDefaultConfig.page.components.count)
        XCTAssertEqual(model.page?.components.map(\.titleKey),
                       ["convenient_service", "vehicle_service", "vehicle_tools"])
    }

    // MARK: - 代次 / 上下文丢弃

    func testLateResponseFromPreviousGenerationIsDiscarded() {
        let model = ServiceModel()
        let stub = ServiceStubService()
        stub.hold = true
        let intent = ServiceIntent(model: model, service: stub)

        intent.viewOnAppear() // 第 1 代（首屏加载）
        XCTAssertEqual(stub.calls.count, 1)

        // 首屏加载在途时手动刷新，开启第 2 代
        intent.onRefresh()
        XCTAssertEqual(stub.calls.count, 2)

        // 第 1 代迟到成功响应：必须丢弃
        stub.completeHeld(.success(makeServiceOutcome(page: makeServicePageState(releaseId: "sr_old"),
                                                      context: stub.context)))
        XCTAssertNil(model.page)
        XCTAssertEqual(model.contentState, .loading)

        // 第 2 代响应正常应用
        stub.completeHeld(.success(makeServiceOutcome(page: makeServicePageState(releaseId: "sr_new"),
                                                      context: stub.context)))
        XCTAssertEqual(model.page?.releaseId, "sr_new")
        XCTAssertEqual(model.contentState, .content)
    }

    func testContextSwitchDiscardsLateResponseAndReloads() {
        let model = ServiceModel()
        let oldContext = makeServiceContext(isLoggedIn: true, userId: "user-a")
        let newContext = makeServiceContext(isLoggedIn: true, userId: "user-b")
        let stub = ServiceStubService(context: oldContext)
        stub.hold = true
        let intent = ServiceIntent(model: model, service: stub)

        intent.viewOnAppear()
        XCTAssertEqual(stub.calls.count, 1)

        // 账号切换：清空旧账号内容并开启新请求
        stub.context = newContext
        intent.onContextChanged()
        XCTAssertEqual(stub.calls.count, 2)
        XCTAssertNil(model.page)
        XCTAssertEqual(model.contentState, .loading)

        // 旧账号迟到响应必须丢弃
        stub.completeHeld(.success(makeServiceOutcome(page: makeServicePageState(releaseId: "sr_old"),
                                                      context: oldContext)))
        XCTAssertNil(model.page)
        XCTAssertEqual(model.contentState, .loading)

        // 新账号响应应用
        stub.completeHeld(.success(makeServiceOutcome(page: makeServicePageState(releaseId: "sr_new"),
                                                      context: newContext)))
        XCTAssertEqual(model.page?.releaseId, "sr_new")
        XCTAssertEqual(model.contentState, .content)
    }

    func testResponseWithMismatchedContextIsDiscarded() {
        let model = ServiceModel()
        let context = makeServiceContext(isLoggedIn: true, userId: "user-a")
        let other = makeServiceContext(isLoggedIn: true, userId: "user-b")
        let stub = ServiceStubService(context: context)
        stub.enqueue(.success(makeServiceOutcome(page: makeServicePageState(releaseId: "sr_wrong"),
                                                 context: other)))
        let intent = ServiceIntent(model: model, service: stub)

        intent.viewOnAppear()
        XCTAssertNil(model.page)
        XCTAssertEqual(model.contentState, .loading)
        XCTAssertEqual(stub.calls.count, 1)
    }

    // MARK: - 目标解析 / 占位 / 白名单

    func testTargetResolverPolicyAndNativeWhitelistRegistersAfterSalesRoutes() {
        XCTAssertFalse(ServiceNativeRouteRegistry.production.isEmpty, "CR-048 起服务域 NATIVE 注册表登记三个售后落地页")
        let resolver = ServiceTargetResolver()

        let unknownNative = resolver.resolve(.native(routeCode: "service.any", params: ["id": "1"]))
        XCTAssertEqual(unknownNative.serviceFailureValue, .unsupportedNativeRoute)

        let store = resolver.resolve(.native(routeCode: "service.aftersales.store",
                                             params: ["dealershipCode": "DC001"]))
        XCTAssertEqual(store, .success(.native(ServiceNativeDestination(
            routeCode: "service.aftersales.store",
            params: ["dealershipCode": "DC001"]
        ))))
        let storeList = resolver.resolve(.native(routeCode: "service.aftersales.storeList", params: [:]))
        XCTAssertEqual(storeList, .success(.native(ServiceNativeDestination(
            routeCode: "service.aftersales.storeList",
            params: [:]
        ))))
        let booking = resolver.resolve(.native(routeCode: "service.aftersales.booking",
                                               params: ["dealershipCode": "DC001"]))
        XCTAssertEqual(booking, .success(.native(ServiceNativeDestination(
            routeCode: "service.aftersales.booking",
            params: ["dealershipCode": "DC001"]
        ))))

        let h5 = URL(string: "https://example.com/page")!
        XCTAssertEqual(resolver.resolve(.h5(h5)), .success(.web(h5)))
        XCTAssertEqual(resolver.resolve(.h5(URL(string: "http://example.com/page")!)),
                       .failure(.insecureURL))
        XCTAssertEqual(resolver.resolve(.h5(URL(string: "https://user:pass@example.com/page")!)),
                       .failure(.insecureURL))
        XCTAssertEqual(resolver.resolve(.none), .success(.comingSoon))
        XCTAssertEqual(resolver.resolve(.invalid), .failure(.invalidTarget))
    }

    func testAfterSalesNativeRoutesDispatchValidateParametersAndRejectInvalid() {
        XCTAssertFalse(ServiceNativeRouteRegistry.production.isEmpty)
        let model = ServiceModel()
        let resolver = ServiceTargetResolver()

        // 参数缺失 / 空白 / 多余参数均拒绝，不跳空页
        XCTAssertEqual(resolver.resolve(.native(routeCode: "service.aftersales.store", params: [:])),
                       .failure(.invalidNativeParameters))
        XCTAssertEqual(resolver.resolve(.native(routeCode: "service.aftersales.store",
                                                params: ["dealershipCode": " "])),
                       .failure(.invalidNativeParameters))
        XCTAssertEqual(resolver.resolve(.native(routeCode: "service.aftersales.booking", params: [:])),
                       .failure(.invalidNativeParameters))
        XCTAssertEqual(resolver.resolve(.native(routeCode: "service.aftersales.storeList",
                                                params: ["dealershipCode": "DC001", "extra": "x"])),
                       .failure(.invalidNativeParameters))

        // Model.routeToNative 类型化分派
        model.routeToNative(ServiceNativeDestination(routeCode: "service.aftersales.store",
                                                     params: ["dealershipCode": " DC001 "]))
        XCTAssertEqual(AppRouter.shared.routeStack.last,
                       .service(.afterSalesStore(dealershipCode: "DC001")))
        model.routeToNative(ServiceNativeDestination(routeCode: "service.aftersales.storeList",
                                                     params: ["dealershipCode": "DC001"]))
        XCTAssertEqual(AppRouter.shared.routeStack.last,
                       .service(.afterSalesStoreList(highlightDealershipCode: "DC001")))
        model.routeToNative(ServiceNativeDestination(routeCode: "service.aftersales.storeList", params: [:]))
        XCTAssertEqual(AppRouter.shared.routeStack.last,
                       .service(.afterSalesStoreList(highlightDealershipCode: nil)))
        model.routeToNative(ServiceNativeDestination(routeCode: "service.aftersales.booking",
                                                     params: ["dealershipCode": "DC002"]))
        XCTAssertEqual(AppRouter.shared.routeStack.last,
                       .service(.afterSalesBooking(dealershipCode: "DC002")))

        // 缺参 / 未知路由不跳并提示新文案
        let count = AppRouter.shared.routeStack.count
        model.routeToNative(ServiceNativeDestination(routeCode: "service.aftersales.store", params: [:]))
        XCTAssertEqual(model.toastMessageKey, "service_after_sales_target_unavailable")
        XCTAssertEqual(AppRouter.shared.routeStack.count, count)
        model.dismissToast()
        model.routeToNative(ServiceNativeDestination(routeCode: "service.future", params: [:]))
        XCTAssertEqual(model.toastMessageKey, "service_after_sales_target_unavailable")
        XCTAssertEqual(AppRouter.shared.routeStack.count, count)
    }

    func testTapTargetActionsPlaceholderAndRejections() {
        let model = ServiceModel()
        let stub = ServiceStubService()
        let intent = ServiceIntent(model: model, service: stub)

        // NONE：明确占位轻提示，不跳转
        intent.onTapItem(makeServiceItem(entryKey: "data_service", target: .none))
        XCTAssertEqual(model.toastMessageKey, "service_coming_soon")
        XCTAssertNil(AppRouter.shared.presentedItem)
        XCTAssertTrue(AppRouter.shared.routeStack.isEmpty)
        intent.onDismissToast()
        XCTAssertNil(model.toastMessageKey)

        // H5 合法：走受控 H5 路由
        let url = URL(string: "https://example.com/help")!
        intent.onTapItem(makeServiceItem(entryKey: "edit", target: .h5(url)))
        XCTAssertEqual(AppRouter.shared.presentedItem, .service(.web(url)))
        XCTAssertNil(model.toastMessageKey)
        AppRouter.shared.dismiss()

        // NATIVE 未登记：拒绝并本地化提示，不跳转
        intent.onTapItem(makeServiceItem(entryKey: "edit",
                                         target: .native(routeCode: "service.future", params: [:])))
        XCTAssertEqual(model.toastMessageKey, "service_target_unavailable")
        XCTAssertNil(AppRouter.shared.presentedItem)
        intent.onDismissToast()

        // H5 非法：拒绝并本地化提示
        intent.onTapItem(makeServiceItem(entryKey: "edit", target: .h5(URL(string: "http://example.com")!)))
        XCTAssertEqual(model.toastMessageKey, "service_target_unavailable")
        XCTAssertNil(AppRouter.shared.presentedItem)
        intent.onDismissToast()

        // 未知 target：忽略不跳转
        intent.onTapItem(makeServiceItem(entryKey: "edit", target: .invalid))
        XCTAssertNil(model.toastMessageKey)
        XCTAssertNil(AppRouter.shared.presentedItem)
    }

    // MARK: - 登录门禁

    func testLoginGateRunsImmediatelyWhenLoggedIn() {
        let gate = ServiceFakeLoginGate(isLoggedIn: true)
        let coordinator = ServiceLoginCoordinator(gate: gate)
        var runs = 0

        let handled = coordinator.requireLogin { runs += 1 }
        XCTAssertTrue(handled)
        XCTAssertEqual(runs, 1)
        XCTAssertFalse(coordinator.showLogin)
    }

    func testLoginGateDefersThenResumesOnceAfterLogin() {
        let gate = ServiceFakeLoginGate(isLoggedIn: false)
        let coordinator = ServiceLoginCoordinator(gate: gate)
        var runs = 0

        let handled = coordinator.requireLogin { runs += 1 }
        XCTAssertFalse(handled)
        XCTAssertEqual(runs, 0)
        XCTAssertTrue(coordinator.showLogin)

        gate.completeLogin()
        XCTAssertEqual(runs, 1, "登录成功后自动续跑一次")
        XCTAssertFalse(coordinator.showLogin)

        gate.completeLogin()
        XCTAssertEqual(runs, 1, "重复登录事件不得重复续跑")
    }

    func testLoginGateDismissOrCancelWithoutLoginDropsPendingAction() {
        let gate = ServiceFakeLoginGate(isLoggedIn: false)
        let coordinator = ServiceLoginCoordinator(gate: gate)
        var runs = 0

        coordinator.requireLogin { runs += 1 }
        coordinator.handleLoginDismissed()
        gate.completeLogin()
        XCTAssertEqual(runs, 0, "取消登录后不得续跑")

        let cancelGate = ServiceFakeLoginGate(isLoggedIn: false)
        let cancelCoordinator = ServiceLoginCoordinator(gate: cancelGate)
        var cancelledRuns = 0
        cancelCoordinator.requireLogin { cancelledRuns += 1 }
        cancelCoordinator.cancel()
        cancelGate.completeLogin()
        XCTAssertEqual(cancelledRuns, 0)
        XCTAssertFalse(cancelCoordinator.showLogin)
    }

    func testLoginGateLatestActionWinsWhilePending() {
        let gate = ServiceFakeLoginGate(isLoggedIn: false)
        let coordinator = ServiceLoginCoordinator(gate: gate)
        var first = 0
        var second = 0

        coordinator.requireLogin { first += 1 }
        coordinator.requireLogin { second += 1 }
        gate.completeLogin()

        XCTAssertEqual(first, 0)
        XCTAssertEqual(second, 1)
    }
}

private extension Result {
    var serviceFailureValue: Failure? {
        if case let .failure(error) = self { return error }
        return nil
    }
}
