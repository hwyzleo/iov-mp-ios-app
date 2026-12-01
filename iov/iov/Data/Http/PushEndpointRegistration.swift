//
//  PushEndpointRegistration.swift
//  iov
//
//  Created by CR IOS-APP-DSN-CR-015 on 2026/12/1.
//
//  推送端点上报的“事实来源”适配层（IOS-APP-DSN-CR-015 D-015-2 / D-015-6）：
//  - PushRegistrationProviding：向 JPush 取 registrationID（不是 APNs deviceToken）
//  - PushPermissionProviding：读取系统通知授权状态（唯一的用户开关）
//
//  纪律：本层不拼接请求、不做去重、不写业务状态，全部由 PushEndpointReporter 统一编排。
//

import Foundation
import UIKit
import UserNotifications

// MARK: - 抽象

/// 推送 token 来源
protocol PushRegistrationProviding: AnyObject {
    /// 取当前设备的 JPush registrationID；不可用（模拟器 / 未注册成功）时回调 nil
    func fetchRegistrationID(_ completion: @escaping (String?) -> Void)
}

/// 通知授权状态来源
protocol PushPermissionProviding {
    /// 是否已获得通知展示授权（authorized / provisional / ephemeral 视为已授权）
    func fetchAuthorization(_ completion: @escaping (Bool) -> Void)
}

// MARK: - JPush 实现

/// JPush registrationID 提供者。
///
/// - 缓存最近一次成功读取的值，避免每次触发都回调 SDK；
/// - APNs deviceToken 更新后（`DidRegisterRemoteNotification`）主动刷新缓存，
///   因为 registrationID 可能随之变化（D-015-2）；
/// - 模拟器上 JPush 返回 `resCode = 1011` 且 registrationID 为 nil，按“不可用”处理，
///   不产生任何上报请求。
final class JPushRegistrationProvider: PushRegistrationProviding {

    static let shared = JPushRegistrationProvider()

    /// 最近一次成功读取的 registrationID（仅内存，不落盘）
    private let lock = NSLock()
    private var cached: String?

    init() {
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(handleDeviceTokenRegistered),
            name: Notification.Name("DidRegisterRemoteNotification"),
            object: nil
        )
    }

    deinit {
        NotificationCenter.default.removeObserver(self)
    }

    @objc private func handleDeviceTokenRegistered() {
        // APNs token 更新后 registrationID 可能变化：清缓存后按需重新读取
        store(nil)
        fetchRegistrationID { _ in }
    }

    func fetchRegistrationID(_ completion: @escaping (String?) -> Void) {
        if let value = currentCached(), !value.isEmpty {
            completion(value)
            return
        }
        JPUSHService.registrationIDCompletionHandler { [weak self] resCode, registrationID in
            let normalized = Self.normalize(registrationID)
            if resCode == 0, let normalized {
                self?.store(normalized)
            }
            DispatchQueue.main.async {
                completion(normalized)
            }
        }
    }

    // MARK: - Private

    private func currentCached() -> String? {
        lock.lock(); defer { lock.unlock() }
        return cached
    }

    private func store(_ value: String?) {
        lock.lock(); defer { lock.unlock() }
        cached = value
    }

    /// registrationID 归一：去空白；空串视为不可用
    static func normalize(_ raw: String?) -> String? {
        guard let raw = raw?.trimmingCharacters(in: .whitespacesAndNewlines), !raw.isEmpty else {
            return nil
        }
        return raw
    }
}

// MARK: - 系统通知权限

/// 系统通知授权状态读取实现（不申请权限，只读取当前状态）
final class SystemPushPermissionProvider: PushPermissionProviding {

    func fetchAuthorization(_ completion: @escaping (Bool) -> Void) {
        UNUserNotificationCenter.current().getNotificationSettings { settings in
            let granted: Bool
            switch settings.authorizationStatus {
            case .authorized, .provisional, .ephemeral:
                granted = true
            default:
                granted = false
            }
            DispatchQueue.main.async {
                completion(granted)
            }
        }
    }
}
