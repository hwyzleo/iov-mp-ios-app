//
//  MyPointsIntent.swift
//  iov
//
//  Created by hwyz_leo on 2024/9/1.
//  Updated by CR IOS-APP-DSN-CR-024 on 2026/12/06.
//

import Foundation

/// 我的积分 Intent（IOS-APP-DSN-CR-024 §D-024-3）。
///
/// 纪律：
/// - 余额 / 累计获取 / 累计消耗 / 状态全部以服务端为准，不本地计算、不伪造；
/// - 107005（账户不存在）按 0 积分展示，不是错误态；
/// - 401 / 107011 走既有会话失效流程；其余失败首屏可重试，刷新失败保留已有内容。
final class MyPointsIntent: MviIntentProtocol, MyPointsIntentProtocol {

    private weak var modelAction: MyPointsModelActionProtocol?
    private weak var modelRouter: MyPointsModelRouterProtocol?
    private let state: MyPointsModelStateProtocol

    private let service: PointsServiceProtocol
    private let sessionExpiryHandler: () -> Void

    /// 已成功完成首屏加载
    private var didLoad = false
    /// 首屏 / 刷新在途（防止重复触发并发请求）
    private var isLoading = false

    init(model: MyPointsModel,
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
        load(showLoading: true)
    }

    func onRetry() {
        load(showLoading: true)
    }

    func onRefresh() {
        load(showLoading: false)
    }

    func onOpenLedger() {
        modelRouter?.routeToLedger()
    }

    // MARK: - 私有流程

    private func load(showLoading: Bool) {
        guard !isLoading else { return }
        isLoading = true
        if showLoading {
            modelAction?.displayLoading()
        }
        service.account { [weak self] result in
            guard let self = self else { return }
            self.isLoading = false
            switch result {
            case let .success(account):
                self.modelAction?.setAccount(account)
                self.modelAction?.setContentState(.content)
            case let .failure(failure):
                self.handle(failure)
            }
        }
    }

    private func handle(_ failure: PointsError) {
        if failure.requiresLogin {
            sessionExpiryHandler()
            modelAction?.setContentState(.error(failure))
            return
        }
        if failure.isAccountNotFound {
            // 服务端不隐式开户：App 侧按 0 积分 + 空账户展示
            modelAction?.setAccount(nil)
            modelAction?.setContentState(.content)
            return
        }
        // 刷新失败且已有内容：保留上一次服务端快照，不把页面打回错误态
        if state.contentState == .content, state.account != nil {
            return
        }
        modelAction?.setContentState(.error(failure))
    }
}
