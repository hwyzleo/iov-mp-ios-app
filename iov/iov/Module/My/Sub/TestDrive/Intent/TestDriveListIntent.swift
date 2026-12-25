//
//  TestDriveListIntent.swift
//  iov
//
//  Created by CR IOS-APP-DSN-CR-043 on 2026/12/24.
//

import Foundation

/// 我的预约列表 Intent（IOS-APP-DSN-CR-043 §51.4）。
///
/// 纪律：
/// - 顺序、状态、分页全部以服务端为准，不本地重排 / 不本地推算；
/// - 加载更多按 page+1 追加并按 `appointmentNo` 去重，防重复请求；
/// - 代次校验丢弃迟到响应；401 走既有会话失效流程；
/// - 旧单「已改期」关系由已加载列表推导，点击旧单跳新单；未加载到新单不伪造。
final class TestDriveListIntent: MviIntentProtocol, TestDriveListIntentProtocol {

    private weak var modelAction: TestDriveListModelActionProtocol?
    private weak var modelRouter: TestDriveListModelRouterProtocol?
    private let state: TestDriveListModelStateProtocol

    private let service: CrmServiceProtocol
    private let sessionExpiryHandler: () -> Void

    /// 首屏 / 刷新在途
    private var isLoadingFirstPage = false
    /// 请求代次：刷新 / 重载会作废在途响应
    private var generation = 0

    init(model: TestDriveListModel,
         service: CrmServiceProtocol = AppDependencies.shared.crmService,
         sessionExpiryHandler: @escaping () -> Void = { AuthEnvironment.shared.handleSessionExpired() }) {
        self.modelAction = model
        self.modelRouter = model
        self.state = model
        self.service = service
        self.sessionExpiryHandler = sessionExpiryHandler
    }

    // MARK: - 生命周期

    /// 每次出现都刷新首屏（取消/改期/新建返回后保持最新）；已有内容时不显示整页 loading
    func viewOnAppear() {
        loadFirstPage(showLoading: state.items.isEmpty)
    }

    func onRetry() {
        loadFirstPage(showLoading: true)
    }

    func onRefresh() {
        loadFirstPage(showLoading: false)
    }

    func onLoadMore() {
        guard state.hasMore, !state.isLoadingMore else { return }
        let nextPage = state.currentPage + 1
        let requestGeneration = generation
        modelAction?.setLoadingMore(true)
        service.loadAppointments(page: nextPage, size: TestDriveTypes.Paging.pageSize) { [weak self] result in
            guard let self = self, requestGeneration == self.generation else { return }
            self.modelAction?.setLoadingMore(false)
            switch result {
            case let .success(pageBean):
                self.modelAction?.appendItems(pageBean.items)
                let size = pageBean.size > 0 ? pageBean.size : TestDriveTypes.Paging.pageSize
                self.modelAction?.setPaging(page: nextPage,
                                            hasMore: CrmPresenter.hasMore(page: nextPage,
                                                                          size: size,
                                                                          total: pageBean.total))
            case let .failure(failure):
                if failure.requiresLogin {
                    self.sessionExpiryHandler()
                }
                // 已有内容：非阻塞提示，保留列表
                self.modelAction?.setBannerError(failure)
            }
        }
    }

    func onTapCreate() {
        modelRouter?.routeToCreate()
    }

    func onTapAppointment(_ appointmentNo: String) {
        let target: String
        if let item = state.items.first(where: { $0.appointmentNo == appointmentNo }) {
            target = CrmPresenter.tapTargetNo(for: item, in: state.items)
        } else {
            target = appointmentNo
        }
        guard !target.isEmpty else { return }
        modelRouter?.routeToDetail(appointmentNo: target)
    }

    func onDismissBanner() {
        modelAction?.clearBannerError()
    }

    // MARK: - 私有流程

    private func loadFirstPage(showLoading: Bool) {
        guard !isLoadingFirstPage else { return }
        isLoadingFirstPage = true
        generation += 1
        let requestGeneration = generation
        if showLoading {
            modelAction?.displayLoading()
        } else {
            modelAction?.clearBannerError()
        }
        service.loadAppointments(page: 0, size: TestDriveTypes.Paging.pageSize) { [weak self] result in
            guard let self = self, requestGeneration == self.generation else { return }
            self.isLoadingFirstPage = false
            switch result {
            case let .success(pageBean):
                self.modelAction?.setItems(pageBean.items)
                let size = pageBean.size > 0 ? pageBean.size : TestDriveTypes.Paging.pageSize
                self.modelAction?.setPaging(page: 0,
                                            hasMore: CrmPresenter.hasMore(page: 0,
                                                                          size: size,
                                                                          total: pageBean.total))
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
