//
//  ServiceLoginCoordinator.swift
//  iov
//
//  Created by CR IOS-APP-DSN-CR-044 on 2026/12/25.
//

import Combine
import Foundation

/// 服务页入口登录门禁协调器（复用既有 `LoginGateProviding` 范式）。
///
/// 语义：
/// - `loginRequired=true` 且已登录：立即执行目标动作；
/// - 未登录：展示全屏登录页并暂存动作，登录成功后自动续跑一次；
/// - 取消登录（登录页关闭且仍无会话）：丢弃待续跑动作，不伪造成功；
/// - 登录态变化由 `AppGlobalState` 主线程发布，保证续跑顺序确定。
final class ServiceLoginCoordinator: ObservableObject {

    @Published var showLogin = false

    private let gate: LoginGateProviding
    private var pendingAction: (() -> Void)?
    private var cancellable: AnyCancellable?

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

    /// 登录页关闭：仍无会话则丢弃待续跑动作
    func handleLoginDismissed() {
        if !gate.isLoggedIn {
            pendingAction = nil
        }
    }

    /// 取消登录 / 上下文切换时显式丢弃待续跑动作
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
