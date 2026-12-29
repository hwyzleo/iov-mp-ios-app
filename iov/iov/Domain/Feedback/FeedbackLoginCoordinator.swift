//
//  FeedbackLoginCoordinator.swift
//  iov
//
//  Created by CR IOS-APP-DSN-CR-046 on 2026/12/29.
//

import Combine
import Foundation

/// 意见反馈登录门禁协调器（仿 `CommunityLoginCoordinator` / `ServiceLoginCoordinator`）。
///
/// 语义：
/// - 已登录：立即执行目标动作；
/// - 未登录：展示全屏登录页并暂存一次动作，登录成功后自动续跑一次；
/// - 取消登录（登录页关闭且仍无会话）：丢弃待续跑动作并回调提示，不伪造成功。
final class FeedbackLoginCoordinator: ObservableObject {

    @Published var showLogin = false

    private let gate: LoginGateProviding
    private var pendingAction: (() -> Void)?
    private var cancellable: AnyCancellable?

    /// 取消登录 / 失败时回调（用于展示明确提示）
    var onLoginCancelled: (() -> Void)?

    init(gate: LoginGateProviding = AppLoginGate.shared) {
        self.gate = gate
        cancellable = gate.loginState
            .sink { [weak self] isLoggedIn in
                guard let self = self else { return }
                if isLoggedIn {
                    self.consumePendingActionIfPossible()
                }
            }
    }

    var isLoggedIn: Bool { gate.isLoggedIn }

    /// 需要登录：已登录立即执行并返回 `true`；未登录暂存动作并展示登录页，返回 `false`。
    @discardableResult
    func requireLogin(then action: @escaping () -> Void) -> Bool {
        if gate.isLoggedIn {
            action()
            return true
        }
        pendingAction = action
        showLogin = true
        return false
    }

    /// 登录页关闭：仍无会话则丢弃待续跑动作并回调取消提示
    func handleLoginDismissed() {
        if !gate.isLoggedIn {
            let hadPending = pendingAction != nil
            pendingAction = nil
            if hadPending {
                onLoginCancelled?()
            }
        }
    }

    /// 会话失效 / 退出登录 / 账号切换：清空待续跑动作
    func cancel() {
        pendingAction = nil
        showLogin = false
    }

    private func consumePendingActionIfPossible() {
        guard let action = pendingAction else { return }
        pendingAction = nil
        showLogin = false
        action()
    }
}
