//
//  CommunityLoginCoordinator.swift
//  iov
//
//  Created by CR IOS-APP-DSN-CR-026 on 2026/12/08.
//

import Combine
import Foundation

/// 社区写操作登录门禁协调器（IOS-APP-SPEC设计 §34.8）。
///
/// 语义：
/// - 浏览（页面 / 社区流 / 帖子详情 / 社群 / 评论列表）匿名可用；
/// - 发表评论、回复、删除评论在动作前调用 `requireLogin(then:)`；
/// - 未登录时展示全屏登录页，并在**登录成功后自动续跑一次**原动作；
/// - 用户取消登录时丢弃待续跑动作（草稿文本由视图内存持有，不落盘、不打印）。
final class CommunityLoginCoordinator: ObservableObject {

    @Published var showLogin = false

    private let gate: LoginGateProviding
    private var pendingAction: (() -> Void)?
    private var cancellable: AnyCancellable?

    init(gate: LoginGateProviding = AppLoginGate.shared) {
        self.gate = gate
        // 登录态由 AppGlobalState 在主线程发布，这里不再二次调度，保证「登录成功 → 续跑」顺序确定
        cancellable = gate.loginState
            .sink { [weak self] isLoggedIn in
                guard let self = self else { return }
                if isLoggedIn {
                    self.consumePendingActionIfPossible()
                }
            }
    }

    var isLoggedIn: Bool { gate.isLoggedIn }

    /// 需要登录：已登录立即执行并返回 `true`；未登录展示登录页并暂存动作，返回 `false`。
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

    private func consumePendingActionIfPossible() {
        guard let action = pendingAction else { return }
        pendingAction = nil
        showLogin = false
        action()
    }
}
