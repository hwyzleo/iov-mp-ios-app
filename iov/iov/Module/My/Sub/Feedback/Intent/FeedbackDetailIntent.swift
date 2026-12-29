//
//  FeedbackDetailIntent.swift
//  iov
//
//  Created by CR IOS-APP-DSN-CR-046 on 2026/12/29.
//

import Foundation

/// 反馈详情 Intent（IOS-APP-DSN-CR-046 §3）。
///
/// - 内容 / 状态 / 处理结果以服务端为准，不本地伪造；
/// - 刷新失败保留已加载内容（banner 提示）；首屏失败显示可重试错误态；
/// - 账号切换 / 会话失效清空详情并丢弃旧账号迟到响应。
final class FeedbackDetailIntent: MviIntentProtocol, FeedbackDetailIntentProtocol {

    private weak var modelAction: FeedbackDetailModelActionProtocol?
    private weak var modelRouter: FeedbackDetailModelRouterProtocol?
    private let state: FeedbackDetailModelStateProtocol

    private let feedbackNo: String
    private let service: FeedbackServiceProtocol
    private let sessionExpiryHandler: () -> Void
    private let userIdProvider: () -> String?

    private var isLoading = false
    private var generation = 0

    init(model: FeedbackDetailModel,
         feedbackNo: String,
         service: FeedbackServiceProtocol = AppDependencies.shared.feedbackService,
         sessionExpiryHandler: @escaping () -> Void = { AuthEnvironment.shared.handleSessionExpired() },
         userIdProvider: @escaping () -> String? = { AuthEnvironment.shared.sessionRepository.loadSession()?.userId }) {
        self.modelAction = model
        self.modelRouter = model
        self.state = model
        self.feedbackNo = FeedbackPolicy.trimmed(feedbackNo)
        self.service = service
        self.sessionExpiryHandler = sessionExpiryHandler
        self.userIdProvider = userIdProvider
    }

    func viewOnAppear() {
        let userId = userIdProvider()
        modelAction?.setContextUserId(userId)
        guard userId != nil else {
            handleMissingLogin()
            return
        }
        guard !isLoading else { return }
        load(showLoading: state.detail == nil, force: true)
    }

    func close() {
        modelRouter?.routeBack()
    }

    func onRetry() {
        guard userIdProvider() != nil else {
            handleMissingLogin()
            return
        }
        load(showLoading: true, force: true)
    }

    func onRefresh() {
        guard userIdProvider() != nil else {
            handleMissingLogin()
            return
        }
        load(showLoading: false, force: true)
    }

    func onDismissBanner() {
        modelAction?.clearBannerError()
    }

    func onContextChanged() {
        let newUserId = userIdProvider()
        guard newUserId != state.contextUserId else { return }
        generation += 1
        isLoading = false
        modelAction?.resetAll()
        modelAction?.setContextUserId(newUserId)
        guard newUserId != nil else {
            modelAction?.setContentState(.error(.unauthorized))
            return
        }
        load(showLoading: true, force: true)
    }

    // MARK: - 私有流程

    private func handleMissingLogin() {
        modelAction?.setContextUserId(nil)
        modelAction?.setContentState(.error(.unauthorized))
        sessionExpiryHandler()
    }

    private func load(showLoading: Bool, force: Bool) {
        guard force || !isLoading else { return }
        guard !feedbackNo.isEmpty else {
            modelAction?.setContentState(.error(.invalidArgument(.generic)))
            return
        }
        guard let userId = userIdProvider() else {
            handleMissingLogin()
            return
        }
        isLoading = true
        generation += 1
        let requestGeneration = generation
        if showLoading {
            modelAction?.displayLoading()
        } else {
            modelAction?.clearBannerError()
        }
        service.loadDetail(feedbackNo: feedbackNo) { [weak self] result in
            guard let self = self,
                  requestGeneration == self.generation,
                  self.userIdProvider() == userId else { return }
            self.isLoading = false
            switch result {
            case let .success(detail):
                guard detail.isValid else {
                    self.applyFailure(.invalidResponse, showLoading: showLoading)
                    return
                }
                self.modelAction?.setDetail(detail)
                self.modelAction?.clearBannerError()
                self.modelAction?.setContentState(.content)
            case let .failure(failure):
                if failure.requiresLogin {
                    self.sessionExpiryHandler()
                }
                self.applyFailure(failure, showLoading: showLoading)
            }
        }
    }

    private func applyFailure(_ failure: FeedbackFailure, showLoading: Bool) {
        if showLoading || state.detail == nil {
            modelAction?.setContentState(.error(failure))
        } else {
            modelAction?.setBannerError(failure)
        }
    }
}
