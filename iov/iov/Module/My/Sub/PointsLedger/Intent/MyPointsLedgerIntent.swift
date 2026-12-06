//
//  MyPointsLedgerIntent.swift
//  iov
//
//  Created by CR IOS-APP-DSN-CR-024 on 2026/12/06.
//

import Foundation

/// 积分明细 Intent（IOS-APP-DSN-CR-024 §D-024-4）。
///
/// 纪律：
/// - 顺序、金额、余额全部以服务端为准，不本地重排 / 不本地推算；
/// - 方向切换重置到 page 0，并作废在途响应（代次）；
/// - 加载更多只按 page 递增追加并按 `ledgerId` 去重；
/// - 401 / 107011 走既有会话失效流程；失败统一经 `PointsError` 分类。
final class MyPointsLedgerIntent: MviIntentProtocol, MyPointsLedgerIntentProtocol {

    private weak var modelAction: MyPointsLedgerModelActionProtocol?
    private weak var modelRouter: MyPointsLedgerModelRouterProtocol?
    private let state: MyPointsLedgerModelStateProtocol

    private let service: PointsServiceProtocol
    private let sessionExpiryHandler: () -> Void

    /// 已成功完成首屏加载
    private var didLoad = false
    /// 首屏 / 刷新在途
    private var isLoadingFirstPage = false
    /// 请求代次：方向切换 / 重载会作废在途响应
    private var generation = 0

    init(model: MyPointsLedgerModel,
         service: PointsServiceProtocol = RealPointsService(),
         sessionExpiryHandler: @escaping () -> Void = { AuthEnvironment.shared.handleSessionExpired() }) {
        self.modelAction = model
        self.modelRouter = model
        self.state = model
        self.service = service
        self.sessionExpiryHandler = sessionExpiryHandler
    }

    // MARK: - 生命周期

    func viewOnAppear() {
        guard !didLoad else { return }
        didLoad = true
        loadFirstPage(showLoading: true)
    }

    func onRetry() {
        loadFirstPage(showLoading: true)
    }

    func onRefresh() {
        loadFirstPage(showLoading: false)
    }

    func onSelectDirection(_ direction: PointsDirection?) {
        guard state.selectedDirection != direction else { return }
        // 作废在途首屏 / 分页响应，避免旧方向数据串入新方向
        generation += 1
        isLoadingFirstPage = false
        modelAction?.setSelectedDirection(direction)
        modelAction?.setItems([])
        modelAction?.setPaging(page: 0, hasMore: false)
        modelAction?.setLoadingMore(false)
        modelAction?.clearBannerError()
        loadFirstPage(showLoading: true)
    }

    func onLoadMore() {
        guard state.hasMore, !state.isLoadingMore else { return }
        let nextPage = state.currentPage + 1
        let requestGeneration = generation
        modelAction?.setLoadingMore(true)
        service.ledgers(direction: state.selectedDirection,
                        page: nextPage,
                        size: PointsPaging.defaultPageSize) { [weak self] result in
            guard let self = self, requestGeneration == self.generation else { return }
            self.modelAction?.setLoadingMore(false)
            switch result {
            case let .success(page):
                self.modelAction?.appendItems(page.items)
                self.modelAction?.setPaging(page: nextPage, hasMore: page.hasMore)
            case let .failure(failure):
                if failure.requiresLogin {
                    self.sessionExpiryHandler()
                }
                // 已有内容：非阻塞提示，保留列表
                self.modelAction?.setBannerError(failure)
            }
        }
    }

    func onDismissBanner() {
        modelAction?.clearBannerError()
    }

    // MARK: - 私有流程

    private func loadFirstPage(showLoading: Bool) {
        guard !isLoadingFirstPage else { return }
        isLoadingFirstPage = true
        let requestGeneration = generation
        if showLoading {
            modelAction?.displayLoading()
        } else {
            modelAction?.clearBannerError()
        }
        service.ledgers(direction: state.selectedDirection,
                        page: 0,
                        size: PointsPaging.defaultPageSize) { [weak self] result in
            guard let self = self, requestGeneration == self.generation else { return }
            self.isLoadingFirstPage = false
            switch result {
            case let .success(page):
                self.modelAction?.setItems(page.items)
                self.modelAction?.setPaging(page: 0, hasMore: page.hasMore)
                self.modelAction?.clearBannerError()
                self.modelAction?.setContentState(.content)
            case let .failure(failure):
                if failure.requiresLogin {
                    self.sessionExpiryHandler()
                    self.modelAction?.setContentState(.error(failure))
                    return
                }
                if showLoading || self.state.items.isEmpty {
                    self.modelAction?.setContentState(.error(failure))
                } else {
                    self.modelAction?.setBannerError(failure)
                }
            }
        }
    }
}
