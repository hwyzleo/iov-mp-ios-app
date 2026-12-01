//
//  RemoteControlSubmitTests.swift
//  iovTests
//
//  Created by CR IOS-APP-DSN-CR-014 on 2026/11/30.
//
//  TC-014-4 幂等键 / TC-014-6 业务拒绝 / TC-014-26 校验矩阵 /
//  TC-014-27 串行与 401205 / TC-014-28 幂等键纪律 / TC-014-31 限流退避 / TC-014-32 路径分离
//

import XCTest
@testable import iov

final class RemoteControlSubmitTests: XCTestCase {

    // MARK: - TC-014-4 幂等键

    func testIdempotencyKeyShape() {
        let key = IdempotencyKeyFactory.make()
        XCTAssertEqual(key.count, 34)
        XCTAssertTrue(key.hasPrefix("op"))
        XCTAssertTrue(IdempotencyKeyFactory.isValid(key), "字符集必须落在 [A-Za-z0-9_.:-] 且 ≤128")
        XCTAssertTrue(IdempotencyKeyFactory.isCanonical(key))
        XCTAssertLessThanOrEqual(key.count, 128)

        let another = IdempotencyKeyFactory.make()
        XCTAssertNotEqual(key, another, "新意图必须新键")

        // 同一意图对象多次使用返回同一键
        let intent = RemoteControlIntentContext()
        let body = RemoteOperationSubmitRequest(vin: "LSGJA52U1NH000001", operationType: "LOCK")
        XCTAssertEqual(intent.freeze(body).vin, intent.freeze(body).vin)
        XCTAssertEqual(intent.idempotencyKey, intent.idempotencyKey)
        XCTAssertNotEqual(intent.idempotencyKey, RemoteControlIntentContext().idempotencyKey)
    }

    // MARK: - TC-014-6 / TC-014-28 业务拒绝

    func testBusinessRejectionDoesNotEnterSuccessOrStartPolling() {
        let harness = RemoteControlHarness()
        harness.bindContext()
        harness.remote.submitQueue = [.success(FakeRemoteControlService.businessError("401204"))]

        harness.coordinator.submit(kind: .lock, operationType: .unlock)

        XCTAssertEqual(harness.output.failures.last, .requestConflict)
        XCTAssertFalse(harness.scheduler.pendingCount > 0, "业务拒绝不得启动轮询")
        XCTAssertNil(harness.coordinator.operationView)
        XCTAssertTrue(harness.store.records.isEmpty)
    }

    func testIdempotencyConflictTerminatesIntentWithoutResendingOrChangingKey() {
        let harness = RemoteControlHarness()
        harness.bindContext()
        harness.remote.submitQueue = [.success(FakeRemoteControlService.businessError("401110"))]

        harness.coordinator.submit(kind: .lock, operationType: .lock)
        let firstKey = harness.remote.submitCalls.first?.key
        let submitCount = harness.remote.submitCalls.count

        // 终止后不会自动重发
        harness.scheduler.fireAll()
        XCTAssertEqual(harness.remote.submitCalls.count, submitCount, "401110 禁止重发")
        XCTAssertEqual(harness.output.failures.last, .idempotencyConflict)
        XCTAssertNil(harness.coordinator.activeIntent, "意图必须终止")

        // 重新确认 = 新意图 = 新键
        harness.remote.submitQueue = [.success(FakeRemoteControlService.accepted())]
        harness.coordinator.submit(kind: .lock, operationType: .lock)
        XCTAssertNotEqual(harness.remote.submitCalls.last?.key, firstKey, "重新确认必须换新键")
    }

    func testDependencyUnavailableRetriesWithSameKey() {
        let harness = RemoteControlHarness()
        harness.bindContext()
        harness.remote.submitQueue = [
            .success(FakeRemoteControlService.businessError("401206")),
            .success(FakeRemoteControlService.accepted())
        ]

        harness.coordinator.submit(kind: .lock, operationType: .lock)
        let firstKey = harness.remote.submitCalls.first?.key
        harness.scheduler.fireAll()

        XCTAssertEqual(harness.remote.submitCalls.count, 2, "401206 可同键重试")
        XCTAssertEqual(harness.remote.submitCalls.last?.key, firstKey, "键不得变化")
    }

    // MARK: - TC-014-26 校验矩阵

    func testWindowTargetsValidationMatrixIsLocallyBlocked() {
        let harness = RemoteControlHarness()
        harness.bindContext()

        let cases: [[TargetVo]?] = [
            nil,                                                                       // 缺省
            [],                                                                        // 空数组
            (0..<9).map { TargetVo(targetKey: "WINDOW:FRONT_LEFT", action: "OPEN", positionPercent: $0) }, // 9 项
            [TargetVo(targetKey: "WINDOW:FRONT_LEFT", action: "OPEN"),
             TargetVo(targetKey: "WINDOW:FRONT_LEFT", action: "OPEN")],                // 重复键
            [TargetVo(targetKey: "WINDOW:ALL", action: "OPEN"),
             TargetVo(targetKey: "WINDOW:FRONT_LEFT", action: "OPEN")],                // ALL + 具体窗
            [TargetVo(targetKey: "WINDOW:SUNROOF", action: "OPEN")],                   // 非白名单
            [TargetVo(targetKey: "WINDOW:FRONT_LEFT", action: "CLOSE")],               // action 不一致
            [TargetVo(targetKey: "WINDOW:FRONT_LEFT", action: "OPEN", positionPercent: 101)] // 越界
        ]
        for targets in cases {
            harness.coordinator.submit(kind: .window,
                                       operationType: .windowOpen,
                                       targets: targets)
        }
        XCTAssertTrue(harness.remote.submitCalls.isEmpty, "本地校验失败必须零请求")
        XCTAssertEqual(harness.output.failures.last, .requestConflict)
    }

    func testWindowCloseWithPositionIsRejected() {
        let request = RemoteOperationSubmitRequest(vin: "LSGJA52U1NH000001",
                                                   operationType: "WINDOW_CLOSE",
                                                   targets: [TargetVo(targetKey: "WINDOW:ALL",
                                                                      action: "CLOSE",
                                                                      positionPercent: 30)])
        let violations = RemoteRequestValidator.validate(request)
        XCTAssertTrue(violations.contains { if case .positionNotAllowed = $0 { return true }; return false })
    }

    func testNonWindowOperationsMustOmitTargets() {
        for type in [RemoteOperationType.lock, .unlock, .findVehicle, .climateOn, .climateOff, .stateRefresh] {
            let request = RemoteOperationSubmitRequest(vin: "LSGJA52U1NH000001",
                                                      operationType: type.rawValue,
                                                      targets: [TargetVo(targetKey: "WINDOW:ALL")])
            XCTAssertTrue(RemoteRequestValidator.validate(request).contains(.targetsNotAllowed), type.rawValue)
        }
    }

    func testRequestedFieldsOnlyAllowedForStateRefresh() {
        let denied = RemoteOperationSubmitRequest(vin: "LSGJA52U1NH000001",
                                                  operationType: "LOCK",
                                                  requestedFields: ["LOCK_STATE"])
        XCTAssertTrue(RemoteRequestValidator.validate(denied).contains(.requestedFieldsNotAllowed))

        let allowed = RemoteOperationSubmitRequest(vin: "LSGJA52U1NH000001",
                                                   operationType: "STATE_REFRESH",
                                                   requestedFields: ["LOCK_STATE", "CLIMATE_CABIN_TEMP"])
        XCTAssertTrue(RemoteRequestValidator.validate(allowed).isEmpty)

        let unknownField = RemoteOperationSubmitRequest(vin: "LSGJA52U1NH000001",
                                                        operationType: "STATE_REFRESH",
                                                        requestedFields: ["TIRE_PRESSURE"])
        XCTAssertTrue(RemoteRequestValidator.validate(unknownField).contains(.unknownRequestedField("TIRE_PRESSURE")))
    }

    func testUnknownParameterKeysAreRejected() {
        let request = RemoteOperationSubmitRequest(vin: "LSGJA52U1NH000001",
                                                   operationType: "LOCK",
                                                   parameters: RemoteOperationParametersDTO(zone: "ALL"))
        XCTAssertTrue(RemoteRequestValidator.validate(request).contains(.unknownParameterKey("zone")))

        let climate = RemoteOperationSubmitRequest(vin: "LSGJA52U1NH000001",
                                                   operationType: "CLIMATE_ON",
                                                   parameters: RemoteOperationParametersDTO(durationSeconds: 10))
        XCTAssertTrue(RemoteRequestValidator.validate(climate).contains(.unknownParameterKey("durationSeconds")))
    }

    func testClimateParameterRangeAndStepValidation() {
        let bad = RemoteOperationSubmitRequest(vin: "LSGJA52U1NH000001",
                                               operationType: "CLIMATE_ON",
                                               parameters: RemoteOperationParametersDTO(targetTempCelsius: 31))
        XCTAssertTrue(RemoteRequestValidator.validate(bad).contains(.parameterOutOfRange(key: "targetTempCelsius")))

        let badStep = RemoteOperationSubmitRequest(vin: "LSGJA52U1NH000001",
                                                   operationType: "CLIMATE_ON",
                                                   parameters: RemoteOperationParametersDTO(targetTempCelsius: 24.3))
        XCTAssertTrue(RemoteRequestValidator.validate(badStep).contains(.parameterOutOfRange(key: "targetTempCelsius")))

        let good = RemoteOperationSubmitRequest(vin: "LSGJA52U1NH000001",
                                                operationType: "CLIMATE_ON",
                                                parameters: RemoteOperationParametersDTO(targetTempCelsius: 24.5))
        XCTAssertTrue(RemoteRequestValidator.validate(good).isEmpty)
    }

    // MARK: - TC-014-27 串行与 401205

    func testSecondClickWhileInFlightSendsNoRequest() {
        let harness = RemoteControlHarness()
        harness.bindContext()
        harness.remote.submitQueue = [.success(FakeRemoteControlService.accepted())]
        let executing = RemoteControlFixtures.operationPayload(state: "EXECUTING")
        harness.remote.queryQueue = Array(repeating: .success(FakeRemoteControlService.operation(executing)),
                                          count: 6)

        harness.coordinator.submit(kind: .lock, operationType: .lock)
        let firstCount = harness.remote.submitCalls.count

        harness.coordinator.submit(kind: .lock, operationType: .unlock)

        XCTAssertEqual(harness.remote.submitCalls.count, firstCount, "同 VIN 在途时二次点击必须零请求")
        if case .inFlight = harness.output.failures.last {} else {
            XCTFail("本地串行应给出 inFlight 分类")
        }
    }

    func testServerInFlightForwardsToInFlightOperationWithoutResending() {
        let harness = RemoteControlHarness()
        harness.bindContext()
        let detail: [String: Any] = ["inFlightOperationId": "RMT01J8ZQ4M8W7K3D5F6G7H8J9K7"]
        harness.remote.submitQueue = [
            .success(FakeRemoteControlService.businessError("401205",
                                                            rawData: RemoteControlFixtures.envelope(data: detail)))
        ]
        harness.remote.queryQueue = [.success(FakeRemoteControlService.operation())]

        harness.coordinator.submit(kind: .lock, operationType: .lock)
        harness.scheduler.fireNext()

        XCTAssertEqual(harness.remote.submitCalls.count, 1, "401205 零重发、零排队")
        XCTAssertEqual(harness.remote.queryCalls, ["RMT01J8ZQ4M8W7K3D5F6G7H8J9K7"],
                       "401205 必须转查在飞操作")
    }

    // MARK: - TC-014-31 / TC-014-32 限流与幂等冲突路径分离

    func testRateLimitedBacksOffAndRetriesWithSameKey() {
        let harness = RemoteControlHarness()
        harness.bindContext()
        harness.remote.submitQueue = [
            .success(FakeRemoteControlService.businessError("701003", headers: ["Retry-After": "12"])),
            .success(FakeRemoteControlService.accepted())
        ]

        harness.coordinator.submit(kind: .lock, operationType: .lock)
        let key = harness.remote.submitCalls.first?.key

        XCTAssertEqual(harness.coordinator.rateLimitedUntil,
                       harness.now.addingTimeInterval(12), "Retry-After 必须被消费")
        XCTAssertEqual(harness.scheduler.delays.first, 12)
        XCTAssertEqual(harness.output.rateLimited.last, harness.now.addingTimeInterval(12))

        harness.scheduler.fireNext()

        XCTAssertEqual(harness.remote.submitCalls.count, 2)
        XCTAssertEqual(harness.remote.submitCalls.last?.key, key, "退避到期必须同键重试")
        XCTAssertNil(harness.coordinator.rateLimitedUntil, "倒计时结束应恢复")
    }

    func testRateLimitFallbacksToThirtySeconds() {
        for header in [nil, "abc", "0", "-3"] as [String?] {
            XCTAssertEqual(RateLimitPolicy.retryAfter(from: header), 30, "非法 Retry-After 一律兜底 30s")
        }
        XCTAssertEqual(RateLimitPolicy.retryAfter(from: "1"), 1)
        XCTAssertEqual(RateLimitPolicy.retryAfter(from: "60"), 60)
    }

    func testRateLimitAndIdempotencyConflictDoNotShareBranch() {
        // 701003：同键重试（键不变，允许重试）
        let rateHarness = RemoteControlHarness()
        rateHarness.bindContext()
        rateHarness.remote.submitQueue = [
            .success(FakeRemoteControlService.businessError("701003", headers: ["Retry-After": "5"])),
            .success(FakeRemoteControlService.accepted())
        ]
        rateHarness.coordinator.submit(kind: .lock, operationType: .lock)
        let rateKey = rateHarness.remote.submitCalls.first?.key
        rateHarness.scheduler.fireNext()
        XCTAssertEqual(rateHarness.remote.submitCalls.count, 2)
        XCTAssertEqual(rateHarness.remote.submitCalls.last?.key, rateKey)

        // 401110：零重发 + 意图终止
        let conflictHarness = RemoteControlHarness()
        conflictHarness.bindContext()
        conflictHarness.remote.submitQueue = [.success(FakeRemoteControlService.businessError("401110"))]
        conflictHarness.coordinator.submit(kind: .lock, operationType: .lock)
        conflictHarness.scheduler.fireAll()
        XCTAssertEqual(conflictHarness.remote.submitCalls.count, 1, "401110 与 701003 不共用分支")
    }

    // MARK: - 其它前置校验

    func testCapabilityUnsupportedIsFailClosedAndDisablesEntry() {
        let harness = RemoteControlHarness()
        harness.bindContext()
        harness.snapshotService.snapshotQueue = [
            FakeSnapshotService.snapshot([
                "vin": "LSGJA52U1NH000001",
                "overallQuality": "FRESH",
                "capabilities": [
                    "version": "v1",
                    "supportedOperations": ["STATE_REFRESH", "LOCK"],
                    "supportedFields": ["LOCK_STATE"],
                    "unsupportedFields": []
                ],
                "fields": []
            ])
        ]
        harness.coordinator.loadSnapshot()

        harness.coordinator.submit(kind: .find, operationType: .findVehicle)
        XCTAssertTrue(harness.remote.submitCalls.isEmpty, "能力目录不含 FIND_VEHICLE 时入口不可用")
        XCTAssertEqual(harness.output.failures.last, .capabilityUnsupported)
    }

    func testMissingVinBlocksSubmit() {
        let harness = RemoteControlHarness()
        harness.bindContext(RemoteControlPageContext(accountId: "account-1",
                                                     vehicleId: "vehicle-1",
                                                     vin: nil))
        harness.coordinator.submit(kind: .lock, operationType: .lock)
        XCTAssertTrue(harness.remote.submitCalls.isEmpty)
        XCTAssertEqual(harness.output.failures.last, .invalidRequest, "VIN 非法归 .invalidRequest（401112）")
    }

    func testBusyFlagIsRaisedAndClearedAroundSubmit() {
        let harness = RemoteControlHarness()
        harness.bindContext()
        harness.remote.submitQueue = [.success(FakeRemoteControlService.accepted())]
        harness.coordinator.submit(kind: .lock, operationType: .lock)

        // busy 事件必须成对出现（提交期间即时禁用 + loading）
        XCTAssertEqual(harness.output.busy.count, 2)
        XCTAssertEqual(harness.output.busy.first?.0, .lock)
        XCTAssertEqual(harness.output.busy.first?.1, true)
        XCTAssertEqual(harness.output.busy.last?.1, false)
    }
}
