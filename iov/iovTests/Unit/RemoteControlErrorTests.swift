//
//  RemoteControlErrorTests.swift
//  iovTests
//
//  Created by CR IOS-APP-DSN-CR-014 on 2026/11/30.
//
//  TC-014-13 错误分类 / TC-014-23 防枚举与引导 / TC-014-30 登录引导分流
//

import XCTest
@testable import iov

final class RemoteControlErrorTests: XCTestCase {

    // MARK: - TC-014-13 请求级码

    func testRequestLevelCodesMapToDistinctClassifications() {
        let cases: [(String, RemoteControlError)] = [
            ("401201", .operationNotFound),
            ("401202", .vehicleNotAuthorized),
            ("401203", .capabilityUnsupported),
            ("401204", .requestConflict),
            ("401205", .inFlight(inFlightOperationId: nil)),
            ("401206", .dependencyUnavailable),
            ("401110", .idempotencyConflict),
            ("401112", .invalidRequest),
            ("701304", .authentication),
            ("701403", .authentication),
            ("SGW-401001", .authentication),
            ("SGW-403001", .forbidden),
            ("SGW-404001", .invalidResponse)
        ]
        for (code, expected) in cases {
            XCTAssertEqual(RemoteControlErrorClassifier.classify(envelopeCode: code), expected, code)
        }
        // 未登记码 → .other（不展示原始码）
        XCTAssertEqual(RemoteControlErrorClassifier.classify(envelopeCode: "999999"), .other(code: "999999"))
        XCTAssertEqual(RemoteControlErrorClassifier.classify(envelopeCode: nil), .invalidResponse)
    }

    func testRateLimitedReadsRetryAfter() {
        let error = RemoteControlErrorClassifier.classify(envelopeCode: "701003", retryAfter: "42")
        XCTAssertEqual(error, .rateLimited(retryAfter: 42))
        if case let .rateLimited(seconds) = error {
            XCTAssertEqual(RemoteControlErrorClassifier.classify(envelopeCode: "701003", retryAfter: "abc"),
                           .rateLimited(retryAfter: 30), "非法头按 30s 兜底")
            XCTAssertEqual(seconds, 42)
        }
    }

    func testInFlightCarriesOperationId() {
        let error = RemoteControlErrorClassifier.classify(envelopeCode: "401205",
                                                          inFlightOperationId: "RMT01J8ZQ4M8W7K3D5F6G7H8J9K0")
        XCTAssertEqual(error, .inFlight(inFlightOperationId: "RMT01J8ZQ4M8W7K3D5F6G7H8J9K0"))
        XCTAssertEqual(error.followUp, .presentWithOperationLookup(operationId: "RMT01J8ZQ4M8W7K3D5F6G7H8J9K0"))
    }

    // MARK: - 结果级受控码（10 + 其它）

    func testControlledReasonCodesMapToDesignTable() {
        let cases: [(String, RemoteControlError)] = [
            ("VEHICLE_SAFETY_REJECTED", .vehicleSafetyRejected),
            ("VEHICLE_PARAM_INVALID", .vehicleParamInvalid),
            ("VEHICLE_IDEMPOTENCY_REJECTED", .vehicleIdempotencyRejected),
            ("CAPABILITY_MISMATCH", .capabilityMismatch),
            ("VEHICLE_CONTROLLER_SLEEPING", .vehicleControllerSleeping),
            ("VEHICLE_EXEC_FAILED", .vehicleExecFailed),
            ("VEHICLE_INTERNAL", .vehicleInternal),
            ("VEHICLE_OPERATION_EXPIRED", .operationExpired),
            ("OPERATION_EXPIRED_BEFORE_DISPATCH", .operationExpired),
            ("RESULT_UNKNOWN", .resultUnknown),
            ("TIMEOUT_NO_RESULT", .timeoutNoResult),
            ("VEHICLE_BUSY", .vehicleBusy),
            ("WAKE_NOT_SUPPORTED", .wakeNotSupported),
            ("WAKE_REJECTED", .wakeRejected),
            ("SESSION_NOT_RESTORED", .sessionNotRestored),
            ("DISPATCH_TECHNICAL_REJECTED", .dispatchRejected),
            ("DEPENDENCY_UNAVAILABLE", .dependencyReason(code: "DEPENDENCY_UNAVAILABLE")),
            ("CAPABILITY_UNKNOWN", .dependencyReason(code: "CAPABILITY_UNKNOWN"))
        ]
        for (code, expected) in cases {
            XCTAssertEqual(RemoteControlErrorClassifier.classify(reasonCode: code), expected, code)
        }
        XCTAssertEqual(RemoteControlErrorClassifier.classify(reasonCode: "BRAND_NEW_CODE"), .other(code: "BRAND_NEW_CODE"))
    }

    func testControllerSleepingIsRetryableWithSameKeyAndSoftCopy() {
        let error = RemoteControlError.vehicleControllerSleeping
        XCTAssertTrue(error.allowsAutomaticRetry)
        XCTAssertEqual(error.retryBackoff, [5, 15, 30])
        XCTAssertEqual(error.messageKey, "remote_reason_vehicle_controller_sleeping")
        XCTAssertFalse(error.isIntentTerminal)
    }

    func testNetworkAndInvalidResponseHaveDifferentCopy() {
        XCTAssertEqual(RemoteControlError.network.messageKey, "remote_op_network")
        XCTAssertEqual(RemoteControlError.invalidResponse.messageKey, "remote_op_invalid_response")
        XCTAssertNotEqual(RemoteControlError.network.messageKey, RemoteControlError.invalidResponse.messageKey)

        let networkError = RemoteControlErrorClassifier.classify(
            transportError: NSError(domain: NSURLErrorDomain, code: NSURLErrorNotConnectedToInternet))
        XCTAssertEqual(networkError, .network)
        let decodingError = RemoteControlErrorClassifier.classify(
            transportError: NSError(domain: "RemoteControlDecoding", code: 1))
        XCTAssertEqual(decodingError, .invalidResponse)
    }

    func testUnknownResultCopyIsNeverExecutionFailure() {
        XCTAssertEqual(RemoteControlError.resultUnknown.messageKey, "remote_op_result_unknown")
        XCTAssertEqual(RemoteControlError.timeoutNoResult.messageKey, "remote_op_result_unknown")
        XCTAssertNotEqual(RemoteControlError.resultUnknown.messageKey, RemoteControlError.vehicleExecFailed.messageKey)
        XCTAssertFalse(RemoteControlError.resultUnknown.allowsAutomaticRetry,
                       "结果未知不得自动重发")
    }

    func testUnregisteredReasonCodeCopyDoesNotExposeRawCode() {
        let error = RemoteControlError.other(code: "SECRET_INTERNAL_CODE")
        XCTAssertEqual(error.messageKey, "remote_reason_other")
        XCTAssertFalse(error.messageKey.contains("SECRET"))
    }

    // MARK: - TC-014-23 / TC-014-30 引导分流

    func testOperationNotFoundNeverGuidesToLogin() {
        let error = RemoteControlError.operationNotFound
        XCTAssertEqual(error.messageKey, "remote_op_not_found")
        XCTAssertEqual(error.followUp, .presentMessage)
        XCTAssertNil(error.rateLimitedUntil(now: Date()))
        XCTAssertFalse(error.requiresBindingEntry)
        XCTAssertNotEqual(error.messageKey, "remote_op_authentication_required")
        XCTAssertNotEqual(error.messageKey, "remote_op_need_binding")
    }

    func testVehicleNotAuthorizedGuidesToBindingOnly() {
        let error = RemoteControlError.vehicleNotAuthorized
        XCTAssertEqual(error.messageKey, "remote_op_need_binding")
        XCTAssertTrue(error.requiresBindingEntry)
        XCTAssertEqual(error.followUp, .presentWithBindingEntry)
        XCTAssertNotEqual(error.messageKey, "remote_op_authentication_required")
    }

    func testCapabilityUnsupportedDisablesEntryAndRefreshesCapabilities() {
        let error = RemoteControlError.capabilityUnsupported
        XCTAssertEqual(error.followUp, .presentAndDisableEntry)
        XCTAssertTrue(error.requiresCapabilityRefresh)
        XCTAssertFalse(error.allowsAutomaticRetry)
    }

    func testRequestConflictDoesNotRetry() {
        let error = RemoteControlError.requestConflict
        XCTAssertEqual(error.followUp, .terminateIntent)
        XCTAssertFalse(error.allowsAutomaticRetry)
        XCTAssertEqual(error.messageKey, "remote_op_request_conflict")
    }

    func testDependencyUnavailableRetriesWithSameKeyButNotNewKey() {
        let error = RemoteControlError.dependencyUnavailable
        XCTAssertTrue(error.allowsAutomaticRetry)
        XCTAssertEqual(error.followUp, .retryWithSameKey)
        XCTAssertFalse(error.isIntentTerminal)
    }

    func testIdempotencyConflictTerminatesAndRateLimitRetries() {
        // 两条路径必须分开（§9.4）
        XCTAssertEqual(RemoteControlError.idempotencyConflict.followUp, .terminateIntent)
        XCTAssertFalse(RemoteControlError.idempotencyConflict.allowsAutomaticRetry)

        XCTAssertEqual(RemoteControlError.rateLimited(retryAfter: 12).followUp, .retryWithSameKey)
        XCTAssertTrue(RemoteControlError.rateLimited(retryAfter: 12).allowsAutomaticRetry)
        XCTAssertFalse(RemoteControlError.rateLimited(retryAfter: 12).isIntentTerminal)

        let now = Date(timeIntervalSince1970: 1_800_000_000)
        XCTAssertEqual(RemoteControlError.rateLimited(retryAfter: 12).rateLimitedUntil(now: now),
                       now.addingTimeInterval(12))
    }

    func testRateLimitDoesNotChangeStateOrConsumeContext() {
        let harness = RemoteControlHarness()
        harness.bindContext()
        harness.remote.submitQueue = [
            .success(FakeRemoteControlService.businessError("701003", headers: ["Retry-After": "12"])),
            .success(FakeRemoteControlService.accepted())
        ]
        harness.coordinator.submit(kind: .lock, operationType: .lock)
        XCTAssertNil(harness.coordinator.operationView, "限流不改变操作状态、不落终态")

        harness.scheduler.fireNext()
        XCTAssertEqual(harness.remote.submitCalls.count, 2)
        XCTAssertEqual(harness.remote.submitCalls.first?.key, harness.remote.submitCalls.last?.key,
                       "限流不消耗幂等键")
    }

    func testCopyPolicyDetectsRawCodes() {
        XCTAssertTrue(RemoteControlCopyPolicy.looksLikeRawCode("401201"))
        XCTAssertTrue(RemoteControlCopyPolicy.looksLikeRawCode("SGW-403001"))
        XCTAssertTrue(RemoteControlCopyPolicy.looksLikeRawCode("VEHICLE_INTERNAL"))
        XCTAssertFalse(RemoteControlCopyPolicy.looksLikeRawCode("请稍后重试"))
        XCTAssertFalse(RemoteControlCopyPolicy.looksLikeRawCode(""))
        // 设计要求的固定文案 key
        XCTAssertEqual(RemoteControlCopyPolicy.unknownResultKey, "remote_op_result_unknown")
        XCTAssertEqual(RemoteControlCopyPolicy.pollingExhaustedKey, "remote_op_polling_exhausted")
        XCTAssertEqual(RemoteControlCopyPolicy.timedOutKey, "remote_op_state_timed_out")
    }
}
