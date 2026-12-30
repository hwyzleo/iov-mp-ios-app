//
//  ServiceIntent.swift
//  iov
//
//  Created by hwyz_leo on 2024/9/1.
//

import Foundation

/// 服务 Tab Intent：加载 / 刷新 / 重试 / 代次与上下文校验 / 目标解析。
///
/// 纪律：
/// - `viewOnAppear()` 触发真实加载；请求在途时拒绝重复请求；
/// - 每次加载递增代次，迟到响应与跨上下文（登录态 / 账号切换）响应一律丢弃；
/// - 失败时：首屏无内容展示可重试错误态；已有内容刷新失败保留内容 + 非阻塞提示；
/// - 配置为空 / 全部未知组件回落内置 `ServiceDefaultConfig`；
/// - 页面不比较原始错误码，不自行跳转未知目标。
final class ServiceIntent: MviIntentProtocol {

    private weak var modelAction: ServiceModelActionProtocol?
    private weak var modelRouter: ServiceModelRouterProtocol?
    private weak var modelState: ServiceModelStateProtocol?

    private let service: ServiceServiceProtocol
    private let energyService: ServiceEnergyServiceProtocol
    private let afterSalesService: ServiceAfterSalesServiceProtocol
    private let resolver: ServiceTargetResolver

    private var generation = 0
    private var requestInFlight = false
    private var isManualRefreshing = false
    private var loadedContext: ServicePageContext?
    private var energyGenerations: [String: Int] = [:]
    private var afterSalesGenerations: [String: Int] = [:]

    init(model: ServiceModelActionProtocol & ServiceModelRouterProtocol & ServiceModelStateProtocol,
         service: ServiceServiceProtocol = AppDependencies.shared.serviceService,
         resolver: ServiceTargetResolver = ServiceTargetResolver(),
         energyService: ServiceEnergyServiceProtocol = AppDependencies.shared.serviceEnergyService,
         afterSalesService: ServiceAfterSalesServiceProtocol = AppDependencies.shared.afterSalesService) {
        self.modelAction = model
        self.modelRouter = model
        self.modelState = model
        self.service = service
        self.resolver = resolver
        self.energyService = energyService
        self.afterSalesService = afterSalesService
    }

    /// 页面出现：已有同上下文内容或请求在途时不重复请求
    func viewOnAppear() {
        guard !requestInFlight else { return }
        let context = service.currentContext
        if let page = modelState?.page, page.hasRenderableComponent, loadedContext == context {
            // 已有同上下文内容：仅补充尚未加载的动态组件（不重复请求页面）
            loadEnergyComponents(in: page, force: false)
            loadAfterSalesComponents(in: page, force: false)
            return
        }
        startLoad(isRefresh: modelState?.page != nil)
    }

    // MARK: - 加载编排

    private func startLoad(isRefresh: Bool) {
        generation += 1
        let gen = generation
        requestInFlight = true
        isManualRefreshing = isRefresh
        let requestContext = service.currentContext

        if isRefresh, modelState?.page != nil {
            modelAction?.setRefreshing(true)
        } else {
            modelAction?.displayLoading()
        }

        service.loadCurrentPage(ifNoneMatch: nil) { [weak self] result in
            self?.handle(result,
                         generation: gen,
                         requestContext: requestContext,
                         isRefresh: isRefresh)
        }
    }

    private func handle(_ result: Result<ServicePageLoadOutcome, ServiceFailure>,
                        generation gen: Int,
                        requestContext: ServicePageContext,
                        isRefresh: Bool) {
        guard gen == generation else { return }
        let currentContext = service.currentContext
        requestInFlight = false
        isManualRefreshing = false

        // 登录态 / 账号 / 受控上下文变化：丢弃迟到响应，不串用上下文
        guard currentContext == requestContext else {
            loadedContext = nil
            return
        }

        switch result {
        case let .failure(failure):
            if let existing = modelState?.page {
                modelAction?.applyRefreshFailure(failure)
                // 刷新失败保留内容时仍重新拉取动态组件数据（配置未变）
                loadEnergyComponents(in: existing, force: true)
                loadAfterSalesComponents(in: existing, force: true)
            } else {
                modelAction?.displayBlockingError(failure)
            }

        case let .success(outcome):
            guard outcome.context == requestContext, outcome.context == currentContext else {
                return
            }
            if outcome.isNotModified {
                loadedContext = currentContext
                if let existing = modelState?.page, existing.releaseId == outcome.page.releaseId {
                    modelAction?.applyNotModified()
                    loadEnergyComponents(in: existing, force: false)
                    loadAfterSalesComponents(in: existing, force: false)
                } else {
                    // 304 命中同上下文缓存但页面尚无内容 / releaseId 不一致：应用缓存页，避免空态或旧页残留
                    modelAction?.applyPage(outcome.page, failure: nil)
                    loadEnergyComponents(in: outcome.page, force: true)
                    loadAfterSalesComponents(in: outcome.page, force: true)
                }
                return
            }

            var page = outcome.page
            if !page.hasRenderableComponent {
                page = ServiceDefaultConfig.page
            }
            loadedContext = currentContext

            if (isRefresh || modelState?.page != nil), let failure = outcome.failure {
                // 已有内容刷新失败：保留已有内容 + 非阻塞提示
                modelAction?.applyRefreshFailure(failure)
                if let existing = modelState?.page {
                    loadEnergyComponents(in: existing, force: true)
                    loadAfterSalesComponents(in: existing, force: true)
                }
            } else {
                modelAction?.applyPage(page, failure: outcome.failure)
                loadEnergyComponents(in: page, force: true)
                loadAfterSalesComponents(in: page, force: true)
            }
        }
    }

    // MARK: - 能源组件编排

    /// 为页面内每个 `SERVICE_ENERGY` 组件加载动态数据；页面无能源组件时清理旧状态。
    private func loadEnergyComponents(in page: ServicePageViewState, force: Bool) {
        var ids = Set<String>()
        let components = page.components
        for component in components {
            guard case let .energy(config) = component.content else { continue }
            ids.insert(component.id)
            if force || modelState?.energyState(for: component.id) == nil {
                loadEnergy(componentId: component.id, config: config, force: force)
            }
        }
        modelAction?.retainEnergyStates(keeping: ids)
    }

    private func loadEnergy(componentId: String, config: ServiceEnergyConfig, force: Bool) {
        let nextGeneration = (energyGenerations[componentId] ?? 0) + 1
        energyGenerations[componentId] = nextGeneration
        let requestContext = energyService.currentContext
        let hasExisting = modelState?.energyState(for: componentId) != nil
        if !force || !hasExisting {
            modelAction?.setEnergyState(.loading, for: componentId)
        }
        energyService.loadEnergy(config: config) { [weak self] state in
            guard let self = self else { return }
            guard self.energyGenerations[componentId] == nextGeneration else { return }
            // 账号 / 车辆 / 登录态变化：丢弃迟到响应
            guard self.energyService.currentContext == requestContext else { return }
            self.modelAction?.setEnergyState(state, for: componentId)
        }
    }

    private func energyConfig(for componentId: String) -> ServiceEnergyConfig? {
        guard let components = modelState?.page?.components else { return nil }
        for component in components where component.id == componentId {
            if case let .energy(config) = component.content {
                return config
            }
        }
        return nil
    }

    // MARK: - 售后服务组件编排

    /// 为页面内每个 `SERVICE_AFTER_SALES` 组件加载动态数据；页面无该组件时清理旧状态。
    private func loadAfterSalesComponents(in page: ServicePageViewState, force: Bool) {
        var ids = Set<String>()
        for component in page.components {
            guard case let .afterSales(config) = component.content else { continue }
            ids.insert(component.id)
            if force || modelState?.afterSalesState(for: component.id) == nil {
                loadAfterSales(componentId: component.id, config: config, force: force)
            }
        }
        modelAction?.retainAfterSalesStates(keeping: ids)
    }

    private func loadAfterSales(componentId: String, config: ServiceAfterSalesConfig, force: Bool) {
        let nextGeneration = (afterSalesGenerations[componentId] ?? 0) + 1
        afterSalesGenerations[componentId] = nextGeneration
        let requestContext = afterSalesService.currentContext
        let hasExisting = modelState?.afterSalesState(for: componentId) != nil
        if !force || !hasExisting {
            modelAction?.setAfterSalesState(.loading, for: componentId)
        }
        afterSalesService.loadNearby(config: config) { [weak self] state in
            guard let self = self else { return }
            guard self.afterSalesGenerations[componentId] == nextGeneration else { return }
            // 账号 / 车辆 / 登录态变化：丢弃迟到响应
            guard self.afterSalesService.currentContext == requestContext else { return }
            self.modelAction?.setAfterSalesState(state, for: componentId)
        }
    }

    private func afterSalesConfig(for componentId: String) -> ServiceAfterSalesConfig? {
        guard let components = modelState?.page?.components else { return nil }
        for component in components where component.id == componentId {
            if case let .afterSales(config) = component.content {
                return config
            }
        }
        return nil
    }

    private func nearestAfterSalesStore(for componentId: String) -> ServiceAfterSalesStore? {
        guard case let .content(content)? = modelState?.afterSalesState(for: componentId) else {
            return nil
        }
        return content.nearestStore
    }
}

extension ServiceIntent: ServiceIntentProtocol {

    func onRefresh() {
        // 防重复刷新；首屏加载在途时手动刷新可开启新代次（旧响应按代次丢弃）
        if requestInFlight && isManualRefreshing { return }
        startLoad(isRefresh: true)
    }

    func onRetry() {
        guard !requestInFlight else { return }
        startLoad(isRefresh: modelState?.page != nil)
    }

    /// 兼容命名
    func refresh() {
        onRefresh()
    }

    /// 兼容命名
    func retry() {
        onRetry()
    }

    func onTapItem(_ item: ServiceItemViewState) {
        performTarget(item.target)
    }

    /// 复用统一 target 解析 / 路由执行逻辑（NATIVE routeCode+params / H5 url / NONE 占位）
    private func performTarget(_ target: ServiceTargetViewState) {
        switch resolver.resolve(target) {
        case let .success(.web(url)):
            modelRouter?.routeToWeb(url)
        case let .success(.native(destination)):
            modelRouter?.routeToNative(destination)
        case .success(.comingSoon):
            // NONE：明确占位轻提示，不跳转、不伪造成功
            modelAction?.showToast(messageKey: "service_coming_soon")
        case let .failure(error):
            switch error {
            case .insecureURL, .unsupportedNativeRoute, .invalidNativeParameters:
                // 未登记 NATIVE / 非法 H5：本地化拒绝提示，不跳转
                modelAction?.showToast(messageKey: "service_target_unavailable")
            case .invalidTarget:
                // 未知目标类型：忽略不跳转
                break
            }
        }
    }

    func onDismissPresentationError() {
        modelAction?.clearPresentationError()
    }

    func onDismissToast() {
        modelAction?.dismissToast()
    }

    func onContextChanged() {
        generation += 1
        requestInFlight = false
        isManualRefreshing = false
        loadedContext = nil
        energyGenerations.removeAll()
        afterSalesGenerations.removeAll()
        modelAction?.clearContentForContextChange()
        startLoad(isRefresh: false)
    }

    func onEnergyRefresh(componentId: String) {
        guard let config = energyConfig(for: componentId) else { return }
        // 手动刷新重读 TSP 状态快照与 nearby；STALE 按车辆最后位置正常查询附近站点
        loadEnergy(componentId: componentId, config: config, force: true)
    }

    func onEnergyBindVehicle() {
        modelRouter?.routeToVehicleBinding()
    }

    func onEnergyMapTap(componentId: String) {
        performConfiguredTarget(energyConfig(for: componentId)?.mapTarget)
    }

    func onEnergyStationTap(componentId: String) {
        guard let stationTarget = energyConfig(for: componentId)?.stationTarget,
              case let .content(content)? = modelState?.energyState(for: componentId),
              let station = content.station else {
            return
        }
        let stationId = station.stationId ?? station.id
        performConfiguredTarget(ServiceEnergyTargetInjector.stationTarget(stationTarget,
                                                                          stationId: stationId))
    }

    func onEnergyMoreTap(componentId: String) {
        performConfiguredTarget(energyConfig(for: componentId)?.moreTarget)
    }

    /// 能源组件可配置跳转位：缺省 / NONE / 未知 / 非法 → 不可点（不跳转、不提示、不报错）
    private func performConfiguredTarget(_ target: ServiceTargetViewState?) {
        guard let target = target else { return }
        switch target {
        case .native, .h5:
            performTarget(target)
        case .none, .unknown, .invalid:
            break
        }
    }

    func onEnergyContextChanged() {
        // 车辆关系 / 定位授权 / 车辆切换：清空展示并重新判定（代次作废旧响应）
        energyGenerations.removeAll()
        modelAction?.clearEnergyStates()
        guard let page = modelState?.page else { return }
        loadEnergyComponents(in: page, force: true)
    }

    // MARK: - 售后服务组件动作

    func onAfterSalesRefresh(componentId: String) {
        guard let config = afterSalesConfig(for: componentId) else { return }
        // 进入加载 + 手动刷新：重读 TSP 状态快照与附近门店；STALE 按车辆最后位置正常查询；不做定时轮询
        loadAfterSales(componentId: componentId, config: config, force: true)
    }

    func onAfterSalesLogin(componentId: String) {
        guard let config = afterSalesConfig(for: componentId) else { return }
        // 登录门禁成功后自动续跑一次
        loadAfterSales(componentId: componentId, config: config, force: true)
    }

    func onAfterSalesImageTap(componentId: String) {
        guard let config = afterSalesConfig(for: componentId),
              let target = config.imageTarget else { return }
        performAfterSalesTarget(target, store: nearestAfterSalesStore(for: componentId))
    }

    func onAfterSalesStoreTap(componentId: String) {
        guard let config = afterSalesConfig(for: componentId),
              let target = config.storeTarget,
              let store = nearestAfterSalesStore(for: componentId) else { return }
        performAfterSalesTarget(target, store: store)
    }

    func onAfterSalesBookingTap(componentId: String) {
        guard let config = afterSalesConfig(for: componentId),
              let target = config.bookingTarget,
              let store = nearestAfterSalesStore(for: componentId),
              store.isBookingAvailable else { return }
        performAfterSalesTarget(target, store: store)
    }

    func onAfterSalesMoreTap(componentId: String) {
        guard let config = afterSalesConfig(for: componentId),
              let target = config.moreTarget else { return }
        performAfterSalesTarget(target, store: nearestAfterSalesStore(for: componentId))
    }

    func onAfterSalesContextChanged() {
        // 车辆关系 / 定位授权 / 车辆切换：清空展示并重新判定（代次作废旧响应）
        afterSalesGenerations.removeAll()
        modelAction?.clearAfterSalesStates()
        guard let page = modelState?.page else { return }
        loadAfterSalesComponents(in: page, force: true)
    }

    /// 售后组件目标执行：有门店的 NATIVE 注入 / 覆盖 dealershipCode；H5 不追加；
    /// 无门店的 NATIVE 缺必填参数 / 未登记 / 非法时不跳并提示 `service_after_sales_target_unavailable`。
    private func performAfterSalesTarget(_ target: ServiceTargetViewState,
                                         store: ServiceAfterSalesStore?) {
        let effective = ServiceAfterSalesTargetInjector.target(target, store: store) ?? target
        switch resolver.resolve(effective) {
        case let .success(.web(url)):
            modelRouter?.routeToWeb(url)
        case let .success(.native(destination)):
            modelRouter?.routeToNative(destination)
        case .success(.comingSoon):
            modelAction?.showToast(messageKey: "service_coming_soon")
        case let .failure(error):
            switch error {
            case .insecureURL, .unsupportedNativeRoute, .invalidNativeParameters:
                modelAction?.showToast(messageKey: "service_after_sales_target_unavailable")
            case .invalidTarget:
                break
            }
        }
    }
}
