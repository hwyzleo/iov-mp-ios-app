//
//  RemoteOperationPoller.swift
//  iov
//
//  Created by CR IOS-APP-DSN-CR-014 on 2026/11/30.
//
//  轮询与停止条件（IOS-APP-DSN-CR-014 §5.2 / D-014-5 / INV-014-9）
//
//  参数**冻结**（C-014-9 裁决）：
//    delays = [1, 2, 4, 8, 15, 30]   // 合计 60s，maxAttempts = 6
//    车窗追加 [30]                    // 合计 90s，maxAttempts = 7
//    ackAlertAfter = 30s             // 仅追加提示，不判失败、不落终态
//
//  停止条件（全部实现）：① 命中终态（含 unknown）；② 认证类错误；
//  ③ 达次数上限（保持「结果未知」+ pollingExhausted）；④ 进后台；
//  ⑤ 用户离开页面 / 取消展示；⑥ 上下文代次变化。
//
//  **取舍铁律**：App 停止轮询 ≠ 云端超时。
//

import Foundation

final class RemoteOperationPoller {

    struct Config: Equatable {
        /// 退避序列（秒）
        var delays: [TimeInterval] = [1, 2, 4, 8, 15, 30]
        /// 车窗类追加的退避（与云端 `result-timeout` PT90S 等长）
        var windowExtension: [TimeInterval] = [30]
        /// 仅追加「车辆已收到但执行较慢」提示，不判失败
        var ackAlertAfter: TimeInterval = 30

        /// 按操作类型解析冻结参数
        static func forOperation(_ type: RemoteOperationType) -> Config {
            var config = Config()
            if type.isWindowOperation {
                config.delays += config.windowExtension
            }
            return config
        }

        var maxAttempts: Int { delays.count }

        var totalDuration: TimeInterval { delays.reduce(0, +) }
    }

    enum StopReason: String, Equatable {
        /// 命中业务终态（SUCCEEDED / PARTIAL / FAILED / TIMED_OUT / unknown）
        case terminal
        /// 认证类错误（交全局会话失效，不再自动轮询）
        case authentication
        /// 达次数上限：保持「结果未知」，置 `pollingExhausted`
        case exhausted
        /// 用户离开页面 / 取消展示
        case cancelled
        /// `scenePhase == .background`
        case background
        /// 上下文代次变化（accountId / vehicleId / vin 任一变化）
        case contextChanged
    }

    enum TickDecision: Equatable {
        case keepPolling
        case stop(StopReason)
    }

    typealias TickHandler = (_ attempt: Int) -> TickDecision

    private let scheduler: PollerScheduling
    private let now: () -> Date

    private(set) var config: Config
    private var handler: TickHandler?
    private var pending: PollerCancellable?
    private var startedAt: Date?

    private(set) var attempt = 0
    private(set) var isRunning = false
    private(set) var lastStopReason: StopReason?
    /// 达到上限而停止（界面为「结果未知，可手动刷新」，不是「执行超时」）
    private(set) var pollingExhausted = false
    /// `ack 30s` 告警是否已发出（仅提示一次）
    private(set) var ackAlertFired = false
    /// `timeline.acknowledgedAt != nil` 时由调用方标记，避免误报
    private(set) var acknowledged = false

    var onStop: ((StopReason) -> Void)?
    /// 30s 仍未确认收到 → 追加 `remote_op_ack_slow` 提示
    var onAckSlow: (() -> Void)?

    init(config: Config = Config(),
         scheduler: PollerScheduling = DispatchPollerScheduler(),
         now: @escaping () -> Date = Date.init) {
        self.config = config
        self.scheduler = scheduler
        self.now = now
    }

    deinit {
        pending?.cancel()
        pending = nil
    }

    var delays: [TimeInterval] { config.delays }
    var maxAttempts: Int { config.maxAttempts }
    var totalDuration: TimeInterval { config.totalDuration }

    /// 开始轮询（第一 tick 在 `delays[0]` 之后）
    func start(operationType: RemoteOperationType, onTick: @escaping TickHandler) {
        config = Config.forOperation(operationType)
        reset()
        handler = onTick
        isRunning = true
        startedAt = now()
        schedule(after: config.delays[0])
    }

    /// 用同一冻结参数重开一轮（手动刷新「稍后再查」），失败计数清零
    func restart(operationType: RemoteOperationType, onTick: @escaping TickHandler) {
        start(operationType: operationType, onTick: onTick)
    }

    func markAcknowledged() {
        acknowledged = true
    }

    func stop(_ reason: StopReason) {
        guard isRunning || pending != nil else { return }
        pending?.cancel()
        pending = nil
        isRunning = false
        lastStopReason = reason
        pollingExhausted = (reason == .exhausted)
        handler = nil
        onStop?(reason)
    }

    /// 用户取消 / 离开页面
    func cancel() { stop(.cancelled) }

    /// 进入后台
    func pauseForBackground() { stop(.background) }

    /// 上下文变化
    func invalidateForContextChange() { stop(.contextChanged) }

    // MARK: - Private

    private func reset() {
        pending?.cancel()
        pending = nil
        attempt = 0
        lastStopReason = nil
        pollingExhausted = false
        ackAlertFired = false
        acknowledged = false
        startedAt = nil
    }

    private func schedule(after delay: TimeInterval) {
        pending = scheduler.schedule(after: delay) { [weak self] in
            self?.fire()
        }
    }

    private func fire() {
        guard isRunning, let handler else { return }
        pending = nil
        attempt += 1

        maybeFireAckAlert()

        switch handler(attempt) {
        case let .stop(reason):
            stop(reason)
        case .keepPolling:
            // handler 内部可能已因命中终态而 stop（异步回调是同步执行的）
            guard isRunning else { return }
            if attempt >= config.maxAttempts {
                // 达上限：保持「结果未知」，可通过刷新按钮再查
                stop(.exhausted)
                return
            }
            let index = min(attempt, config.delays.count - 1)
            schedule(after: config.delays[index])
        }
    }

    private func maybeFireAckAlert() {
        guard !ackAlertFired, !acknowledged, let startedAt else { return }
        guard now().timeIntervalSince(startedAt) >= config.ackAlertAfter else { return }
        ackAlertFired = true
        onAckSlow?()
    }
}
