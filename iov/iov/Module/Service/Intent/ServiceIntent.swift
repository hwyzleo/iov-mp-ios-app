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
    private let resolver: ServiceTargetResolver

    private var generation = 0
    private var requestInFlight = false
    private var isManualRefreshing = false
    private var loadedContext: ServicePageContext?

    init(model: ServiceModelActionProtocol & ServiceModelRouterProtocol & ServiceModelStateProtocol,
         service: ServiceServiceProtocol = AppDependencies.shared.serviceService,
         resolver: ServiceTargetResolver = ServiceTargetResolver()) {
        self.modelAction = model
        self.modelRouter = model
        self.modelState = model
        self.service = service
        self.resolver = resolver
    }

    /// 页面出现：已有同上下文内容或请求在途时不重复请求
    func viewOnAppear() {
        guard !requestInFlight else { return }
        let context = service.currentContext
        if let page = modelState?.page, page.hasRenderableComponent, loadedContext == context {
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
            if modelState?.page != nil {
                modelAction?.applyRefreshFailure(failure)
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
                } else {
                    // 304 命中同上下文缓存但页面尚无内容 / releaseId 不一致：应用缓存页，避免空态或旧页残留
                    modelAction?.applyPage(outcome.page, failure: nil)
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
            } else {
                modelAction?.applyPage(page, failure: outcome.failure)
            }
        }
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
        switch resolver.resolve(item.target) {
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
        modelAction?.clearContentForContextChange()
        startLoad(isRefresh: false)
    }
}
