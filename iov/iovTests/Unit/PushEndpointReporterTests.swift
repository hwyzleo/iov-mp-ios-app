//
//  PushEndpointReporterTests.swift
//  iovTests
//
//  Created by CR IOS-APP-DSN-CR-015 on 2026/12/1.
//
//  TC-015-1～TC-015-9（IOS-APP-DSN-CR-015 §23.7）：上报编排、去重、清除、权限与失败分级。
//

import XCTest
@testable import iov

final class PushEndpointReporterTests: XCTestCase {

    private var state: InMemoryPushStateStore!
    private var registration: StubRegistrationProvider!
    private var permission: StubPermissionProvider!
    private var sender: RecordingPushSender!
    private var scheduler: ImmediateScheduler!

    override func setUp() {
        super.setUp()
        state = InMemoryPushStateStore()
        registration = StubRegistrationProvider(registrationID: "registration-id-1234")
        permission = StubPermissionProvider(authorized: true)
        scheduler = ImmediateScheduler()
    }

    private func makeReporter(sender: RecordingPushSender,
                              loggedIn: Bool = true,
                              deviceId: String = "device-015",
                              appId: String = "iphone-capp") -> PushEndpointReporter {
        return PushEndpointReporter(
            registration: registration,
            permission: permission,
            sender: sender,
            state: state,
            isLoggedIn: { loggedIn },
            deviceId: { deviceId },
            appId: { appId },
            osVersion: { "iOS 18.2" },
            schedule: { [weak self] delay, work in self?.scheduler.schedule(delay, work) }
        )
    }

    // MARK: - TC-015-1 上报成功

    func testLoginReportsEndpointWithContractFields() {
        sender = RecordingPushSender(results: [.success])
        let reporter = makeReporter(sender: sender)

        reporter.reportIfNeeded(.login)

        XCTAssertEqual(sender.requests.count, 1)
        let request = try! XCTUnwrap(sender.requests.first)
        XCTAssertEqual(request.deviceId, "device-015")
        XCTAssertEqual(request.pushToken, "registration-id-1234")
        XCTAssertEqual(request.channel, "JPUSH")
        XCTAssertEqual(request.appId, "iphone-capp")
        XCTAssertEqual(request.os, "iOS 18.2")
        XCTAssertEqual(state.lastReportedFingerprint, "device-015|registration-id-1234|0")
        XCTAssertFalse(state.pendingReport)
        XCTAssertFalse(state.pendingClear)
    }

    // MARK: - TC-015-2 指纹去重

    func testSameFingerprintIsNotReportedTwice() {
        sender = RecordingPushSender(results: [.success])
        let reporter = makeReporter(sender: sender)

        reporter.reportIfNeeded(.login)
        reporter.reportIfNeeded(.foreground)
        reporter.reportIfNeeded(.foreground)

        XCTAssertEqual(sender.requests.count, 1, "相同指纹不得重复上报")
    }

    // MARK: - TC-015-3 registrationID 变化后重发

    func testRegistrationChangeTriggersNewReport() {
        sender = RecordingPushSender(results: [.success])
        let reporter = makeReporter(sender: sender)

        reporter.reportIfNeeded(.login)
        registration.registrationID = "registration-id-5678"
        reporter.reportIfNeeded(.foreground)

        XCTAssertEqual(sender.requests.count, 2)
        XCTAssertEqual(sender.requests.last?.pushToken, "registration-id-5678")
        XCTAssertEqual(state.lastReportedFingerprint, "device-015|registration-id-5678|0")
    }

    // MARK: - TC-015-4 登出清除

    func testClearBeforeLogoutSendsEmptyTokenAndCompletes() {
        sender = RecordingPushSender(results: [.success])
        let reporter = makeReporter(sender: sender)
        reporter.reportIfNeeded(.login)

        var completed = false
        reporter.clearBeforeLogout(timeout: 3) { completed = true }

        XCTAssertTrue(completed, "清除完成后必须立即回调，不得阻塞登出")
        XCTAssertEqual(sender.requests.count, 2)
        let clearRequest = try! XCTUnwrap(sender.requests.last)
        XCTAssertEqual(clearRequest.pushToken, "", "清除必须传显式空 token（字段存在）")
        XCTAssertEqual(clearRequest.channel, "JPUSH")
        XCTAssertEqual(clearRequest.appId, "iphone-capp")
        XCTAssertEqual(state.lastReportedFingerprint, "device-015||1")
        XCTAssertFalse(state.pendingClear)
    }

    func testClearBeforeLogoutCompletesEvenWhenNetworkFails() {
        sender = RecordingPushSender(results: [.success, .transient])
        let reporter = makeReporter(sender: sender)
        reporter.reportIfNeeded(.login)

        var completed = false
        reporter.clearBeforeLogout(timeout: 3) { completed = true }

        XCTAssertTrue(completed, "清除失败也必须回调，登出流程不得被阻塞")
        XCTAssertEqual(sender.lastPushToken, "")
        XCTAssertTrue(state.pendingClear, "清除失败保留待清除标记，供下次重试")
    }

    // MARK: - TC-015-5 通知权限

    func testDeniedPermissionWithoutPriorReportSendsNothing() {
        permission.authorized = false
        sender = RecordingPushSender(results: [.success])
        let reporter = makeReporter(sender: sender)

        reporter.reportIfNeeded(.foreground)

        XCTAssertTrue(sender.requests.isEmpty, "从未上报且未授权时不得上报空 token")
        XCTAssertFalse(state.pendingReport)
    }

    func testDeniedPermissionClearsPreviouslyReportedEndpoint() {
        sender = RecordingPushSender(results: [.success])
        let reporter = makeReporter(sender: sender)
        reporter.reportIfNeeded(.login)
        XCTAssertEqual(sender.requests.count, 1)

        permission.authorized = false
        reporter.reportIfNeeded(.foreground)

        XCTAssertEqual(sender.requests.count, 2)
        XCTAssertEqual(sender.lastPushToken, "", "权限关闭必须清除已上报端点")
        XCTAssertEqual(state.lastReportedFingerprint, "device-015||1")
    }

    func testHandlePermissionResultGrantedReportsImmediately() {
        sender = RecordingPushSender(results: [.success])
        let reporter = makeReporter(sender: sender)

        reporter.handlePermissionResult(granted: true)

        XCTAssertEqual(sender.requests.count, 1)
    }

    // MARK: - TC-015-6 拒绝类错误：不重试、不覆盖成功指纹

    func testRejectedCodeStopsRetryAndKeepsFingerprint() {
        state.lastReportedFingerprint = "device-015|old-registration|0"
        sender = RecordingPushSender(results: [.rejected(code: "701303")])
        let reporter = makeReporter(sender: sender)

        reporter.reportIfNeeded(.login)

        XCTAssertEqual(sender.requests.count, 1, "701303 不得重试")
        XCTAssertEqual(state.lastReportedFingerprint, "device-015|old-registration|0",
                       "拒绝类错误不得覆盖成功指纹，避免误判已上报")
        XCTAssertTrue(scheduler.delays.isEmpty)
        XCTAssertFalse(state.pendingReport)
    }

    func testInvalidParamCodeStopsRetry() {
        sender = RecordingPushSender(results: [.rejected(code: "701001")])
        let reporter = makeReporter(sender: sender)

        reporter.reportIfNeeded(.login)

        XCTAssertEqual(sender.requests.count, 1)
        XCTAssertTrue(scheduler.delays.isEmpty)
    }

    func testUnauthorizedKeepsPendingForNextTrigger() {
        sender = RecordingPushSender(results: [.unauthorized(code: "701302")])
        let reporter = makeReporter(sender: sender)

        reporter.reportIfNeeded(.login)

        XCTAssertEqual(sender.requests.count, 1)
        XCTAssertTrue(state.pendingReport)
        XCTAssertNil(state.lastReportedFingerprint)
    }

    // MARK: - TC-015-7 传输失败退避重试（最多 3 次）

    func testTransientFailureRetriesThreeTimesThenKeepsPending() {
        sender = RecordingPushSender(results: [.transient, .transient, .transient, .transient])
        let reporter = makeReporter(sender: sender)

        reporter.reportIfNeeded(.login)

        XCTAssertEqual(sender.requests.count, 4, "首次 + 3 次重试")
        XCTAssertEqual(scheduler.delays, [1, 2, 4], "退避序列必须为 1s / 2s / 4s")
        XCTAssertTrue(state.pendingReport)
        XCTAssertNil(state.lastReportedFingerprint)
    }

    func testTransientFailureThenSuccessRecordsFingerprint() {
        sender = RecordingPushSender(results: [.transient, .success])
        let reporter = makeReporter(sender: sender)

        reporter.reportIfNeeded(.login)

        XCTAssertEqual(sender.requests.count, 2)
        XCTAssertEqual(state.lastReportedFingerprint, "device-015|registration-id-1234|0")
        XCTAssertFalse(state.pendingReport)
    }

    // MARK: - TC-015-8 未登录 / registrationID 未就绪

    func testNotLoggedInSendsNothingButKeepsPending() {
        sender = RecordingPushSender(results: [.success])
        let reporter = makeReporter(sender: sender, loggedIn: false)

        reporter.reportIfNeeded(.login)

        XCTAssertTrue(sender.requests.isEmpty)
        XCTAssertTrue(state.pendingReport, "未登录只保留 pending，登录后补发")
    }

    func testRegistrationUnavailableSendsNothingButKeepsPending() {
        registration.registrationID = nil
        sender = RecordingPushSender(results: [.success])
        let reporter = makeReporter(sender: sender, loggedIn: true)

        reporter.reportIfNeeded(.login)

        XCTAssertTrue(sender.requests.isEmpty, "registrationID 未就绪不得上报空 token")
        XCTAssertTrue(state.pendingReport)
    }

    func testSimulatorStyleEmptyRegistrationTreatedAsUnavailable() {
        registration.registrationID = "   "
        sender = RecordingPushSender(results: [.success])
        let reporter = makeReporter(sender: sender)

        reporter.reportIfNeeded(.login)

        XCTAssertTrue(sender.requests.isEmpty)
        XCTAssertTrue(state.pendingReport)
    }

    // MARK: - TC-015-9 日志脱敏

    func testPushTokenMaskingKeepsOnlySuffix() {
        XCTAssertEqual(SafeLog.maskPushToken("registration-id-1234"), "****1234")
        XCTAssertEqual(SafeLog.maskPushToken("abc"), "****")
        XCTAssertEqual(SafeLog.maskPushToken(""), "-")
        XCTAssertEqual(SafeLog.maskPushToken(nil), "-")
        XCTAssertFalse(SafeLog.maskPushToken("registration-id-1234").contains("registration"))
    }

    // MARK: - 服务端码分级

    func testServerCodeClassification() {
        XCTAssertEqual(TspApiPushEndpointSender.classify(code: "000000"), .success)
        XCTAssertEqual(TspApiPushEndpointSender.classify(code: "701001"), .rejected(code: "701001"))
        XCTAssertEqual(TspApiPushEndpointSender.classify(code: "701303"), .rejected(code: "701303"))
        XCTAssertEqual(TspApiPushEndpointSender.classify(code: "701324"), .rejected(code: "701324"))
        XCTAssertEqual(TspApiPushEndpointSender.classify(code: "701302"), .unauthorized(code: "701302"))
        XCTAssertEqual(TspApiPushEndpointSender.classify(code: "701002"), .transient)
        XCTAssertEqual(TspApiPushEndpointSender.classify(code: "999999"), .transient)
    }
}
