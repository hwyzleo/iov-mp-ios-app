//
//  PushEndpointReporter.swift
//  iov
//
//  Created by CR IOS-APP-DSN-CR-015 on 2026/12/1.
//
//  设备推送端点上报编排（IOS-APP-DSN-CR-015 D-015-5 / D-015-6 / D-015-7）。
//
//  纪律：
//  - 单一标识源：deviceId 取 `getDeviceId()`（= 登录 X-Device-Id = CIAM ciam_device.device_id），
//    appId 取 `AppConfig.tspClientId`（= X-Client-Id）；此处**不得**出现第二份字面量；
//  - 指纹去重：`deviceId|registrationID|清除位`，成功才落盘，避免每次前台重复上报；
//  - 失败分级：701303 / 701001 / 701324 不重试且不清除成功指纹；701302 保留 pending；
//    网络 / 701002 / 解码失败指数退避（1s / 2s / 4s）最多 3 次；
//  - 日志只出现 registrationID 后 4 位（D-015-9）。
//

import Foundation
import UIKit

// MARK: - 触发点

/// 上报触发点（用于日志与断言，不参与业务分支）
enum PushReportTrigger: String {
    case login
    case foreground
    case registrationChanged
    case permissionChanged
    case logout
}

// MARK: - 发送结果分级

/// 单次发送的结果分类（唯一分类入口，页面与编排只消费分类结果）
enum PushEndpointSendResult: Equatable {
    /// 业务成功（code = 000000）
    case success
    /// 配置 / 参数类拒绝：701001、701303、701324 → 停止重试，不清除成功指纹
    case rejected(code: String)
    /// 未认证 / 会话失效：701302 → 保留 pending，交由既有会话流程
    case unauthorized(code: String)
    /// 传输、服务端 701002 或解码失败 → 退避重试
    case transient
}

// MARK: - 依赖抽象

/// 推送端点上报的网络出口
protocol PushEndpointSending {
    func send(_ request: DevicePushReportRequest, completion: @escaping (PushEndpointSendResult) -> Void)
}

/// 上报状态持久化（仅非敏感标记）
protocol PushReportingStateStoring: AnyObject {
    /// 最近一次成功上报的指纹
    var lastReportedFingerprint: String? { get set }
    /// 是否存在待上报（未登录 / 未取到 registrationID / 失败重试）
    var pendingReport: Bool { get set }
    /// 是否存在待清除（登出或通知权限关闭后清除失败）
    var pendingClear: Bool { get set }
}

/// 触发点可消费的能力（供 LoginIntent / SettingIntent / IovApp 注入）
protocol PushEndpointReporting: AnyObject {
    func reportIfNeeded(_ trigger: PushReportTrigger)
    /// 登出前清除端点；无论清除是否成功，`completion` 最多回调一次且不会阻塞超过 `timeout`
    func clearBeforeLogout(timeout: TimeInterval, completion: @escaping () -> Void)
    /// 通知权限变化（系统授权回调后立即同步一次）
    func handlePermissionResult(granted: Bool)
}

// MARK: - 持久化实现

/// 基于 UserDefaults 的状态存储（只存指纹与布尔标记，不含 token 明文）
final class UserDefaultsPushStateStore: PushReportingStateStoring {

    private enum Key {
        static let fingerprint = "push_endpoint_last_reported_fingerprint"
        static let pendingReport = "push_endpoint_pending_report"
        static let pendingClear = "push_endpoint_pending_clear"
    }

    private let defaults: UserDefaults

    init(defaults: UserDefaults = .standard) {
        self.defaults = defaults
    }

    var lastReportedFingerprint: String? {
        get { defaults.string(forKey: Key.fingerprint) }
        set {
            if let newValue {
                defaults.set(newValue, forKey: Key.fingerprint)
            } else {
                defaults.removeObject(forKey: Key.fingerprint)
            }
        }
    }

    var pendingReport: Bool {
        get { defaults.bool(forKey: Key.pendingReport) }
        set { defaults.set(newValue, forKey: Key.pendingReport) }
    }

    var pendingClear: Bool {
        get { defaults.bool(forKey: Key.pendingClear) }
        set { defaults.set(newValue, forKey: Key.pendingClear) }
    }
}

// MARK: - 网络出口实现

/// 走 `PushAPI` / `APIClient` 的真实出口（自动附带既有公共头与 token 刷新能力）
final class TspApiPushEndpointSender: PushEndpointSending {

    private let api: PushAPI

    init(api: PushAPI = AppDependencies.shared.pushAPI) {
        self.api = api
    }

    func send(_ request: DevicePushReportRequest, completion: @escaping (PushEndpointSendResult) -> Void) {
        Task { @MainActor in
            let result = await api.reportDevicePush(request)
            switch result {
            case let .success(response):
                completion(Self.classify(code: response.code))
            case .failure:
                completion(.transient)
            }
        }
    }

    /// 服务端码 → 分级（与设计 §23.4 错误表一一对应）
    static func classify(code: String) -> PushEndpointSendResult {
        switch code {
        case "000000":
            return .success
        case "701001", "701303", "701324":
            return .rejected(code: code)
        case "701302", "701304":
            return .unauthorized(code: code)
        default:
            // 701002 及其它未登记码：保守按可重试的传输/服务失败处理
            return .transient
        }
    }
}

// MARK: - 编排

/// 推送端点上报编排器。
///
/// 所有依赖可注入，便于在模拟器与单测中完整覆盖（真实 JPush / 网络在测试中被替身替换）。
final class PushEndpointReporter: PushEndpointReporting {

    static let shared = PushEndpointReporter(
        registration: JPushRegistrationProvider.shared,
        permission: SystemPushPermissionProvider(),
        sender: TspApiPushEndpointSender(),
        state: UserDefaultsPushStateStore(),
        isLoggedIn: { AuthEnvironment.shared.sessionRepository.hasSession() },
        deviceId: { getDeviceId() },
        appId: { AppConfig.tspClientId },
        osVersion: { "iOS \(UIDevice.current.systemVersion)" }
    )

    /// 退避序列（D-015-7）：1s / 2s / 4s，即最多重试 3 次
    static let retryDelays: [TimeInterval] = [1, 2, 4]

    private let registration: PushRegistrationProviding
    private let permission: PushPermissionProviding
    private let sender: PushEndpointSending
    private let state: PushReportingStateStoring
    /// 登录态判定（注入闭包以保持可测；真实实现读 Keychain 会话）
    private let isLoggedIn: () -> Bool
    private let deviceId: () -> String
    private let appId: () -> String
    private let osVersion: () -> String
    private let schedule: (TimeInterval, @escaping () -> Void) -> Void

    private var attempt = 0
    private var inFlight = false

    init(registration: PushRegistrationProviding,
         permission: PushPermissionProviding,
         sender: PushEndpointSending,
         state: PushReportingStateStoring,
         isLoggedIn: @escaping () -> Bool,
         deviceId: @escaping () -> String,
         appId: @escaping () -> String,
         osVersion: @escaping () -> String,
         schedule: @escaping (TimeInterval, @escaping () -> Void) -> Void = { delay, work in
             DispatchQueue.main.asyncAfter(deadline: .now() + delay, execute: work)
         }) {
        self.registration = registration
        self.permission = permission
        self.sender = sender
        self.state = state
        self.isLoggedIn = isLoggedIn
        self.deviceId = deviceId
        self.appId = appId
        self.osVersion = osVersion
        self.schedule = schedule
    }

    // MARK: - 上报

    func reportIfNeeded(_ trigger: PushReportTrigger) {
        guard isLoggedIn() else {
            // 未登录：不上报、不请求，仅保留 pending 供登录后补发（FR-IOS-015-08 的上报侧）
            state.pendingReport = true
            return
        }
        permission.fetchAuthorization { [weak self] granted in
            guard let self else { return }
            guard granted else {
                self.handleDeniedPermission()
                return
            }
            self.registration.fetchRegistrationID { [weak self] registrationID in
                guard let self else { return }
                let normalizedRegistrationID = registrationID?
                    .trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
                guard !normalizedRegistrationID.isEmpty else {
                    // registrationID 未就绪（模拟器 / 未注册成功）：挂起，等待下次触发补发
                    self.state.pendingReport = true
                    return
                }
                let registrationID = normalizedRegistrationID
                let fingerprint = self.fingerprint(registrationID: registrationID, clearing: false)
                if fingerprint == self.state.lastReportedFingerprint {
                    self.state.pendingReport = false
                    return
                }
                self.sendReport(registrationID: registrationID, fingerprint: fingerprint, trigger: trigger)
            }
        }
    }

    func handlePermissionResult(granted: Bool) {
        if granted {
            state.pendingReport = true
            reportIfNeeded(.permissionChanged)
        } else {
            handleDeniedPermission()
        }
    }

    // MARK: - 清除

    func clearBeforeLogout(timeout: TimeInterval, completion: @escaping () -> Void) {
        var finished = false
        let finish = {
            guard !finished else { return }
            finished = true
            completion()
        }
        // 超时兜底：清除失败/超时都不得阻塞登出流程（FR-IOS-015-11）
        schedule(timeout) { finish() }
        performClear(reason: PushReportTrigger.logout.rawValue, completion: finish)
    }

    // MARK: - 内部

    private func handleDeniedPermission() {
        // 通知权限未授权：不上报空 token（避免误清除其它端/历史 token，FR-IOS-015-08）；
        // 若此前确实上报过非清除指纹，则清除本设备端点（FR-IOS-015-10）。
        if let fingerprint = state.lastReportedFingerprint, !fingerprint.hasSuffix("|1") {
            state.pendingClear = true
            performClear(reason: "permission-denied", completion: nil)
        } else {
            state.pendingReport = false
        }
    }

    private func sendReport(registrationID: String, fingerprint: String, trigger: PushReportTrigger) {
        guard !inFlight else {
            state.pendingReport = true
            return
        }
        inFlight = true
        attempt += 1
        let request = DevicePushReportRequest(
            deviceId: deviceId(),
            pushToken: registrationID,
            channel: DevicePushReportRequest.channelJPush,
            appId: appId(),
            os: osVersion()
        )
        sender.send(request) { [weak self] result in
            guard let self else { return }
            self.inFlight = false
            self.handle(result: result,
                        fingerprint: fingerprint,
                        attempt: { self.sendReport(registrationID: registrationID, fingerprint: fingerprint, trigger: trigger) },
                        logSuffix: SafeLog.maskPushToken(registrationID),
                        action: "上报",
                        isClear: false)
        }
    }

    private func performClear(reason: String, completion: (() -> Void)?) {
        guard !inFlight else {
            state.pendingClear = true
            completion?()
            return
        }
        let fingerprint = fingerprint(registrationID: "", clearing: true)
        if fingerprint == state.lastReportedFingerprint {
            // 已处于清除态
            state.pendingClear = false
            state.pendingReport = false
            completion?()
            return
        }
        inFlight = true
        attempt += 1
        let request = DevicePushReportRequest(
            deviceId: deviceId(),
            pushToken: "",
            channel: DevicePushReportRequest.channelJPush,
            appId: appId(),
            os: osVersion()
        )
        sender.send(request) { [weak self] result in
            guard let self else { return }
            self.inFlight = false
            self.handle(result: result,
                        fingerprint: fingerprint,
                        attempt: { self.performClear(reason: reason, completion: completion) },
                        logSuffix: "-",
                        action: "清除",
                        isClear: true,
                        completion: completion)
        }
    }

    private func handle(result: PushEndpointSendResult,
                        fingerprint: String,
                        attempt retry: @escaping () -> Void,
                        logSuffix: String,
                        action: String,
                        isClear: Bool,
                        completion: (() -> Void)? = nil) {
        switch result {
        case .success:
            state.lastReportedFingerprint = fingerprint
            state.pendingReport = false
            state.pendingClear = false
            self.attempt = 0
            SafeLog.log("[push] 端点\(action)成功 suffix=\(logSuffix)")
            completion?()
        case let .rejected(code):
            // 客户端标识/参数不一致属配置缺陷：停止重试，但绝不清除成功指纹与本地 token
            self.attempt = 0
            if isClear {
                // 清除被拒：保留待清除标记，供后续触发重试（绝不阻塞登出）
                state.pendingClear = true
            } else {
                // 上报被拒：停止重试，但不改动成功指纹与本地 token
                state.pendingReport = false
            }
            SafeLog.log("[push] 端点\(action)被拒绝 code=\(code) suffix=\(logSuffix)")
            completion?()
        case let .unauthorized(code):
            self.attempt = 0
            if isClear {
                state.pendingClear = true
            } else {
                state.pendingReport = true
            }
            SafeLog.log("[push] 端点\(action)未认证 code=\(code)")
            completion?()
        case .transient:
            if self.attempt <= Self.retryDelays.count {
                let delay = Self.retryDelays[max(0, self.attempt - 1)]
                schedule(delay) { retry() }
                return
            }
            self.attempt = 0
            if isClear {
                state.pendingClear = true
            } else {
                state.pendingReport = true
            }
            SafeLog.log("[push] 端点\(action)失败（已重试 \(Self.retryDelays.count) 次）suffix=\(logSuffix)")
            completion?()
        }
    }

    private func fingerprint(registrationID: String, clearing: Bool) -> String {
        "\(deviceId())|\(registrationID)|\(clearing ? 1 : 0)"
    }
}
