//
//  FeedbackListIntent.swift
//  iov
//
//  Created by CR IOS-APP-DSN-CR-046 on 2026/12/29.
//

import Foundation

/// 我的反馈列表 Intent（IOS-APP-DSN-CR-046 §3）。
///
/// 纪律：
/// - page 0 基、size 默认 10；顺序以服务端为准，不本地重排；
/// - 按 feedbackNo 去重；分页代次 + userId 上下文校验丢弃迟到响应；
/// - 401 走既有会话失效流程；退出 / 切换账号清空数据并丢弃旧账号响应。
final class FeedbackListIntent: MviIntentProtocol, FeedbackListIntentProtocol {

    private weak var modelAction: FeedbackListModelActionProtocol?
    private weak var modelRouter: FeedbackListModelRouterProtocol?
    private let state: FeedbackListModelStateProtocol

    private let service: FeedbackServiceProtocol
    private let sessionExpiryHandler: () -> Void
    private let userIdProvider: () -> String?

    private var isLoadingFirstPage = false
    private var generation = 0

    init(model: FeedbackListModel,
         service: FeedbackServiceProtocol = AppDependencies.shared.feedbackService,
         sessionExpiryHandler: @escaping () -> Void = { AuthEnvironment.shared.handleSessionExpired() },
         userIdProvider: @escaping () -> String? = { AuthEnvironment.shared.sessionRepository.loadSession()?.userId }) {
        self.modelAction = model
        self.modelRouter = model
        self.state = model
        self.service = service
        self.sessionExpiryHandler = sessionExpiryHandler
        self.userIdProvider = userIdProvider
    }

    // MARK: - 生命周期

    func viewOnAppear() {
        let userId = userIdProvider()
        modelAction?.setContextUserId(userId)
        guard userId != nil else {
            handleMissingLogin()
            return
        }
        guard !isLoadingFirstPage else { return }
        loadFirstPage(showLoading: state.items.isEmpty)
    }

    func close() {
        modelRouter?.routeBack()
    }

    func onRetry() {
        guard userIdProvider() != nil else {
            handleMissingLogin()
            return
        }
        loadFirstPage(showLoading: true, force: true)
    }

    func onRefresh() {
        guard userIdProvider() != nil else {
            handleMissingLogin()
            return
        }
        loadFirstPage(showLoading: false, force: true)
    }

    func onLoadMore() {
        guard let userId = userIdProvider() else {
            handleMissingLogin()
            return
        }
        guard state.hasMore, !state.isLoadingMore else { return }
        let nextPage = state.currentPage + 1
        let requestGeneration = generation
        modelAction?.setLoadingMore(true)
        service.loadList(page: nextPage, size: FeedbackTypes.Paging.pageSize) { [weak self] result in
            guard let self = self,
                  requestGeneration == self.generation,
                  self.userIdProvider() == userId else { return }
            self.modelAction?.setLoadingMore(false)
            switch result {
            case let .success(pageBean):
                self.modelAction?.appendItems(pageBean.items)
                let size = pageBean.size > 0 ? pageBean.size : FeedbackTypes.Paging.pageSize
                let page = max(nextPage, pageBean.page)
                self.modelAction?.setPaging(page: page,
                                            hasMore: FeedbackViewStateMapper.hasMore(page: page,
                                                                                     size: size,
                                                                                     total: pageBean.total))
                if self.state.items.isEmpty {
                    self.modelAction?.setContentState(.empty)
                } else {
                    self.modelAction?.setContentState(.content)
                }
            case let .failure(failure):
                if failure.requiresLogin {
                    self.sessionExpiryHandler()
                }
                // 已有内容：非阻塞提示，保留已加载列表
                self.modelAction?.setBannerError(failure)
            }
        }
    }

    func onTapItem(_ feedbackNo: String) {
        let no = FeedbackPolicy.trimmed(feedbackNo)
        guard !no.isEmpty else { return }
        modelRouter?.routeToDetail(feedbackNo: no)
    }

    func onDismissBanner() {
        modelAction?.clearBannerError()
    }

    // MARK: - 账号隔离

    func onContextChanged() {
        let newUserId = userIdProvider()
        guard newUserId != state.contextUserId else { return }
        generation += 1
        isLoadingFirstPage = false
        modelAction?.resetAll()
        modelAction?.setContextUserId(newUserId)
        guard newUserId != nil else {
            modelAction?.setContentState(.empty)
            return
        }
        loadFirstPage(showLoading: true, force: true)
    }

    // MARK: - 私有流程

    private func handleMissingLogin() {
        modelAction?.setContextUserId(nil)
        modelAction?.setContentState(.error(.unauthorized))
        sessionExpiryHandler()
    }

    private func loadFirstPage(showLoading: Bool, force: Bool = false) {
        guard force || !isLoadingFirstPage else { return }
        guard let userId = userIdProvider() else {
            handleMissingLogin()
            return
        }
        isLoadingFirstPage = true
        generation += 1
        let requestGeneration = generation
        if showLoading {
            modelAction?.displayLoading()
        } else {
            modelAction?.clearBannerError()
        }
        service.loadList(page: 0, size: FeedbackTypes.Paging.pageSize) { [weak self] result in
            guard let self = self,
                  requestGeneration == self.generation,
                  self.userIdProvider() == userId else { return }
            self.isLoadingFirstPage = false
            switch result {
            case let .success(pageBean):
                self.modelAction?.setItems(pageBean.items)
                let size = pageBean.size > 0 ? pageBean.size : FeedbackTypes.Paging.pageSize
                let page = max(pageBean.page, 0)
                self.modelAction?.setPaging(page: page,
                                            hasMore: FeedbackViewStateMapper.hasMore(page: page,
                                                                                     size: size,
                                                                                     total: pageBean.total))
                self.modelAction?.clearBannerError()
                if self.state.items.isEmpty {
                    self.modelAction?.setContentState(.empty)
                } else {
                    self.modelAction?.setContentState(.content)
                }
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
