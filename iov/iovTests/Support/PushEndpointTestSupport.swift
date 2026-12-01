//
//  PushEndpointTestSupport.swift
//  iovTests
//
//  Created by CR IOS-APP-DSN-CR-015 on 2026/12/1.
//
//  推送端点上报的测试替身（IOS-APP-DSN-CR-015 §23.7）：
//  不依赖真实 JPush / 网络 / 系统权限，全部通过注入替身驱动。
//

import Foundation
@testable import iov

// MARK: - 状态存储

final class InMemoryPushStateStore: PushReportingStateStoring {
    var lastReportedFingerprint: String?
    var pendingReport: Bool = false
    var pendingClear: Bool = false
}

// MARK: - registrationID 来源

final class StubRegistrationProvider: PushRegistrationProviding {
    /// 当前可用的 registrationID（nil 表示未就绪 / 模拟器不可用）
    var registrationID: String?
    private(set) var fetchCount = 0

    init(registrationID: String? = "reg-1234-abcd") {
        self.registrationID = registrationID
    }

    func fetchRegistrationID(_ completion: @escaping (String?) -> Void) {
        fetchCount += 1
        completion(registrationID)
    }
}

// MARK: - 通知权限来源

final class StubPermissionProvider: PushPermissionProviding {
    var authorized: Bool = true
    private(set) var fetchCount = 0

    init(authorized: Bool = true) {
        self.authorized = authorized
    }

    func fetchAuthorization(_ completion: @escaping (Bool) -> Void) {
        fetchCount += 1
        completion(authorized)
    }
}

// MARK: - 发送出口

/// 记录发送请求并按队列返回结果；队列耗尽后重复最后一个结果。
final class RecordingPushSender: PushEndpointSending {
    private(set) var requests: [DevicePushReportRequest] = []
    private var results: [PushEndpointSendResult]

    init(results: [PushEndpointSendResult] = [.success]) {
        self.results = results
    }

    func send(_ request: DevicePushReportRequest, completion: @escaping (PushEndpointSendResult) -> Void) {
        requests.append(request)
        let result: PushEndpointSendResult
        if results.count > 1 {
            result = results.removeFirst()
        } else {
            result = results.first ?? .success
        }
        completion(result)
    }

    var lastPushToken: String? { requests.last?.pushToken }
}

// MARK: - 即时调度器

/// 不等待真实时间的调度器：记录延迟并立即执行（用于断言退避序列与重试次数）
final class ImmediateScheduler {
    private(set) var delays: [TimeInterval] = []
    private(set) var pending: [() -> Void] = []

    /// `runPending = true` 时立即执行；`false` 时仅记录（用于观察退避而不递归）
    let runPending: Bool

    init(runPending: Bool = true) {
        self.runPending = runPending
    }

    func schedule(_ delay: TimeInterval, _ work: @escaping () -> Void) {
        delays.append(delay)
        if runPending {
            work()
        } else {
            pending.append(work)
        }
    }

    func flush() {
        let work = pending
        pending.removeAll()
        work.forEach { $0() }
    }
}

// MARK: - 便捷构造

func makePushReporter(registration: StubRegistrationProvider = StubRegistrationProvider(),
                      permission: StubPermissionProvider = StubPermissionProvider(),
                      sender: RecordingPushSender,
                      state: InMemoryPushStateStore = InMemoryPushStateStore(),
                      loggedIn: Bool = true,
                      deviceId: String = "device-015",
                      appId: String = "test-capp",
                      scheduler: ImmediateScheduler) -> PushEndpointReporter {
    return PushEndpointReporter(
        registration: registration,
        permission: permission,
        sender: sender,
        state: state,
        isLoggedIn: { loggedIn },
        deviceId: { deviceId },
        appId: { appId },
        osVersion: { "iOS 18.2" },
        schedule: { delay, work in scheduler.schedule(delay, work) }
    )
}
