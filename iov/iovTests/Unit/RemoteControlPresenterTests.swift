//
//  RemoteControlPresenterTests.swift
//  iovTests
//
//  Created by CR IOS-APP-DSN-CR-014 on 2026/11/30.
//
//  TC-014-9 九态渲染 / TC-014-10 PARTIAL 逐目标 / TC-014-11 迟到结果 /
//  TC-014-22 取值类型 / TC-014-36 质量命名空间分离
//

import XCTest
@testable import iov

final class RemoteControlPresenterTests: XCTestCase {

    // MARK: - TC-014-9 九态渲染

    func testEveryStateMapsToDistinctHeadlineAndNeverPromotesIntermediateToSuccess() {
        let states: [RemoteOperationState] = [
            .created, .waitingConnection, .dispatched, .acknowledged, .executing,
            .succeeded, .partial, .failed, .timedOut, .unknown(raw: "FUTURE")
        ]
        let keys = states.map { RemoteOperationPresenter.headlineKey(for: $0) }
        XCTAssertEqual(Set(keys).count, 10, "九态 + unknown 各自独立文案")

        for state in states {
            let view = RemoteOperationPresenter.make(operationId: "op-1",
                                                    operationTypeRaw: "UNLOCK",
                                                    state: state)
            if state == .succeeded {
                XCTAssertEqual(view.tone, .success)
                XCTAssertEqual(view.headlineKey, "remote_op_state_succeeded")
                XCTAssertEqual(view.toastKey, "remote_op_toast_succeeded")
            } else {
                XCTAssertNotEqual(view.tone, .success, "\(state) 不得使用成功色调")
                XCTAssertNil(view.toastKey, "\(state) 不得出现成功提示")
            }
            if state.isTerminal {
                XCTAssertFalse(view.allowsPolling)
            } else {
                XCTAssertTrue(view.allowsPolling)
                XCTAssertFalse(view.isTerminal)
            }
        }

        // 中间态明确不渲染为成功
        for raw in ["ACKNOWLEDGED", "DISPATCHED", "EXECUTING", "WAITING_CONNECTION", "CREATED"] {
            let view = RemoteOperationPresenter.make(operationId: "op-1",
                                                    operationTypeRaw: "LOCK",
                                                    state: RemoteOperationState.parse(raw))
            XCTAssertFalse(view.state.isSuccess, raw)
            XCTAssertNotEqual(view.tone, .success, raw)
        }
    }

    func testResultOutcomeCannotPromoteState() {
        // state=EXECUTING，但 result.outcome=SUCCEEDED：state 仍是唯一权威
        let view = RemoteOperationPresenter.make(
            operationId: "op-1",
            operationTypeRaw: "LOCK",
            state: .executing,
            result: RemoteOperationResultDTO(outcome: "SUCCEEDED", reasonCode: nil)
        )
        XCTAssertEqual(view.state, .executing)
        XCTAssertEqual(view.tone, .neutral)
        XCTAssertNil(view.toastKey)
        XCTAssertNil(view.outcomeNoteKey, "非终态不渲染结果结论")
    }

    func testTimedOutDistinguishesNotDispatchedFromUnknownResult() {
        let notDispatched = RemoteOperationPresenter.make(
            operationId: "op-1",
            operationTypeRaw: "UNLOCK",
            state: .timedOut,
            dispatch: RemoteDispatchInfoDTO(technicalStatus: "OFFLINE", gatewayTraceId: nil, dispatchedAt: nil, reason: "VEHICLE_OFFLINE"),
            wake: RemoteWakeInfoDTO(requested: true, state: "REJECTED", reasonCode: "WAKE_REJECTED")
        )
        XCTAssertEqual(notDispatched.detailKey, "remote_op_timed_out_not_dispatched")

        let unknown = RemoteOperationPresenter.make(
            operationId: "op-2",
            operationTypeRaw: "UNLOCK",
            state: .timedOut,
            dispatch: RemoteDispatchInfoDTO(technicalStatus: "ACCEPTED", gatewayTraceId: nil, dispatchedAt: nil, reason: nil),
            wake: RemoteWakeInfoDTO(requested: true, state: "SESSION_RESTORED", reasonCode: nil)
        )
        XCTAssertEqual(unknown.detailKey, "remote_op_timed_out_unknown")
        XCTAssertEqual(unknown.headlineKey, "remote_op_state_timed_out")
        XCTAssertEqual(unknown.tone, .warning, "超时是警告，不是失败")
        XCTAssertNotEqual(unknown.headlineKey, "remote_op_state_failed")
    }

    func testWakeAndDispatchFactsAreNotesOnly() {
        let view = RemoteOperationPresenter.make(
            operationId: "op-1",
            operationTypeRaw: "LOCK",
            state: .waitingConnection,
            dispatch: RemoteDispatchInfoDTO(technicalStatus: "REJECTED", gatewayTraceId: "trace-1", dispatchedAt: nil, reason: nil),
            wake: RemoteWakeInfoDTO(requested: true, state: "ACCEPTED", reasonCode: "SESSION_NOT_RESTORED")
        )
        XCTAssertEqual(view.dispatchNoteKey, "remote_op_dispatch_rejected")
        XCTAssertEqual(view.wakeNoteKey, "remote_op_wake_failed")
        XCTAssertEqual(view.state, .waitingConnection, "正交事实不得替代 state")
        XCTAssertEqual(view.tone, .neutral)
    }

    func testAcknowledgedWakeIsNotSessionRestored() {
        let wake = RemoteWakeInfoDTO(requested: true, state: "ACCEPTED")
        XCTAssertFalse(wake.isSessionRestored, "ACCEPTED 不等于会话恢复")
        XCTAssertTrue(RemoteWakeInfoDTO(state: "SESSION_RESTORED").isSessionRestored)
    }

    // MARK: - TC-014-10 PARTIAL 逐目标

    func testPartialRendersPerTargetRowsWithRowScopedReason() {
        let payload = RemoteControlFixtures.operationPayload(state: "PARTIAL")
        let dto = try! RemoteControlFixtures.decode(RemoteOperationDTO.self, payload)
        let view = RemoteOperationPresenter.make(operation: dto)

        XCTAssertEqual(view.state, .partial)
        XCTAssertEqual(view.tone, .warning)
        XCTAssertEqual(view.targetResults.count, 2, "两个目标必须逐行展示")

        let first = view.targetResults[0]
        XCTAssertEqual(first.targetKey, "WINDOW:FRONT_LEFT")
        XCTAssertEqual(first.titleKey, "remote_target_front_left")
        XCTAssertEqual(first.stateKey, "remote_target_state_succeeded")
        XCTAssertTrue(first.isSuccess)
        XCTAssertNil(first.reasonKey)

        let second = view.targetResults[1]
        XCTAssertEqual(second.stateKey, "remote_target_state_failed")
        XCTAssertFalse(second.isSuccess)
        XCTAssertEqual(second.reasonKey, "remote_reason_vehicle_exec_failed",
                       "目标级原因只作用于该行")

        // 整体仍为 PARTIAL，不因单行成功被提升
        XCTAssertEqual(view.headlineKey, "remote_op_state_partial")
        XCTAssertEqual(view.missingFieldKeys, ["remote_field_window_front_right"])
    }

    func testUnmappedTargetKeyFallsBackToRawValue() {
        let rows = RemoteOperationPresenter.targetViewStates([
            RemoteOperationTargetResultDTO(targetKey: "WINDOW:SUNROOF", state: "SUCCEEDED", reasonCode: nil)
        ])
        XCTAssertEqual(rows.first?.titleKey, nil, "无映射不得猜测性翻译")
        XCTAssertEqual(rows.first?.targetKey, "WINDOW:SUNROOF")
    }

    func testUnknownTargetStateDoesNotAffectOtherRows() {
        let rows = RemoteOperationPresenter.targetViewStates([
            RemoteOperationTargetResultDTO(targetKey: "WINDOW:FRONT_LEFT", state: "WEIRD", reasonCode: "SOMETHING"),
            RemoteOperationTargetResultDTO(targetKey: "WINDOW:REAR_LEFT", state: "SUCCEEDED", reasonCode: nil)
        ])
        XCTAssertEqual(rows[0].stateKey, "remote_target_state_unknown")
        XCTAssertEqual(rows[0].reasonKey, "remote_reason_other", "未登记码走通用文案，不展示原始码")
        XCTAssertEqual(rows[1].stateKey, "remote_target_state_succeeded")
    }

    // MARK: - TC-014-11 迟到结果

    func testLateResultIsNoteOnlyAndDoesNotOverrideStateOrResult() {
        let payload = RemoteControlFixtures.operationPayload(state: "TIMED_OUT")
        let dto = try! RemoteControlFixtures.decode(RemoteOperationDTO.self, payload)
        let view = RemoteOperationPresenter.make(operation: dto)

        XCTAssertEqual(view.state, .timedOut, "lateResult 不得改写 state")
        XCTAssertEqual(view.hasLateResult, true)
        XCTAssertEqual(view.lateResult?.noteKey, "remote_op_late_result_note")
        XCTAssertEqual(view.lateResult?.outcomeKey, "remote_outcome_failed")
        XCTAssertNotNil(view.lateResult?.vehicleResultAt)
        XCTAssertNotNil(view.lateResult?.recordedAt)

        // 按时结果仍为主展示
        XCTAssertEqual(view.targetResults.count, 2)
        XCTAssertEqual(view.headlineKey, "remote_op_state_timed_out")
    }

    func testLateResultAloneDoesNotTriggerAnyRequest() {
        let harness = RemoteControlHarness()
        harness.bindContext()
        var payload = RemoteControlFixtures.operationPayload(state: "TIMED_OUT")
        var result = payload["result"] as! [String: Any]
        result["vehicleStateConfirmed"] = true
        payload["result"] = result
        let dto = try! RemoteControlFixtures.decode(RemoteOperationDTO.self, payload)
        harness.coordinator.applyQueriedOperation(dto)
        XCTAssertTrue(harness.coordinator.operationView?.hasLateResult ?? false)

        XCTAssertTrue(harness.remote.submitCalls.isEmpty, "迟到结果不触发新操作 / 重放")
        XCTAssertTrue(harness.snapshotService.snapshotCalls.isEmpty, "迟到结果不改写 snapshot")
    }

    // MARK: - TC-014-36 质量命名空间分离

    func testOverallAndFieldQualityNamespacesDoNotIntersect() {
        let overallKeys = Set(["FRESH", "PARTIAL", "STALE", "UNKNOWN", nil].map {
            OverallQuality.parse($0).localizationKey
        })
        let fieldKeys = Set(["VALID", "STALE", "INVALID", "UNSUPPORTED", "UNKNOWN", nil].map {
            FieldQuality.parse($0).localizationKey
        })
        XCTAssertEqual(overallKeys.count, 4)
        XCTAssertEqual(fieldKeys.count, 5)
        XCTAssertTrue(overallKeys.isDisjoint(with: fieldKeys), "两套命名空间不得交叉复用")
        XCTAssertTrue(overallKeys.allSatisfy { $0.hasPrefix("remote_snapshot_overall_") })
        XCTAssertTrue(fieldKeys.allSatisfy { $0.hasPrefix("remote_field_quality_") })

        // 非法顶层值不得落到字段级 key
        XCTAssertEqual(OverallQuality.parse("INVALID").localizationKey, "remote_snapshot_overall_unknown")
        XCTAssertEqual(OverallQuality.parse("UNSUPPORTED").localizationKey, "remote_snapshot_overall_unknown")
    }

    // MARK: - TC-014-22 取值类型

    func testLockStateValueTypes() {
        func display(_ value: Any) -> FieldValueDisplay? {
            let payload = RemoteControlFixtures.field(code: "LOCK_STATE", value: value, valueType: "ENUM",
                                                      unit: nil, quality: "VALID",
                                                      collectedAt: "2026-11-30T07:50:05Z")
            let field = try! RemoteControlFixtures.decode(VehicleSnapshotFieldDTO.self, payload)
            return SnapshotFieldPresenter.make(field: field, capability: RemoteControlCapabilityFallback.capability)?
                .valueDisplay
        }
        XCTAssertEqual(display("LOCKED"), .localizedKey("remote_field_value_locked"))
        XCTAssertEqual(display("UNLOCKED"), .localizedKey("remote_field_value_unlocked"))
        for invalid in ["1", "2", "LOCK", 1] as [Any] {
            XCTAssertEqual(display(invalid), .localizedKey("remote_field_value_unknown"),
                           "LOCK_STATE 只接受 LOCKED / UNLOCKED")
        }
    }

    func testWindowPositionValueTypes() {
        func display(_ value: Any) -> FieldValueDisplay? {
            let payload = RemoteControlFixtures.field(code: "WINDOW_FRONT_LEFT_POSITION", value: value,
                                                      valueType: "INT", unit: "PERCENT", quality: "VALID",
                                                      collectedAt: "2026-11-30T07:50:05Z")
            let field = try! RemoteControlFixtures.decode(VehicleSnapshotFieldDTO.self, payload)
            return SnapshotFieldPresenter.make(field: field, capability: RemoteControlCapabilityFallback.capability)?
                .valueDisplay
        }
        XCTAssertEqual(display(0), .text("0%"))
        XCTAssertEqual(display(37), .text("37%"))
        XCTAssertEqual(display(100), .text("100%"))
        for invalid in [-1, 101, 50.5, "abc"] as [Any] {
            XCTAssertEqual(display(invalid), .localizedKey("remote_field_value_unknown"), "\(invalid)")
        }
    }

    /// P2 空调字段不在 29 项 P0 目录；此处显式构造仅用于格式化口径测试的能力集
    private let p2ClimateCapability = RemoteCapability(
        supportedOperations: [],
        supportedFields: ["CLIMATE_STATE", "CLIMATE_TARGET_TEMP", "CLIMATE_CABIN_TEMP"],
        unsupportedFields: [],
        version: "test-p2",
        isFromCloud: true
    )

    func testTemperatureValueTypes() {
        func display(_ value: Any) -> FieldValueDisplay? {
            let payload = RemoteControlFixtures.field(code: "CLIMATE_TARGET_TEMP", value: value,
                                                      valueType: "DECIMAL", unit: "CELSIUS", quality: "VALID",
                                                      collectedAt: "2026-11-30T07:50:05Z")
            let field = try! RemoteControlFixtures.decode(VehicleSnapshotFieldDTO.self, payload)
            return SnapshotFieldPresenter.make(field: field, capability: p2ClimateCapability)?
                .valueDisplay
        }
        XCTAssertEqual(display(24.5), .text("24.5℃"))
        XCTAssertEqual(display("24.5"), .text("24.5℃"))
        XCTAssertEqual(display(24), .text("24.0℃"))
        XCTAssertEqual(display(200), .localizedKey("remote_field_value_unknown"), "越界即未知")
    }

    func testClimateStateOnlyAcceptsControlledEnum() {
        func display(_ value: Any) -> FieldValueDisplay? {
            let payload = RemoteControlFixtures.field(code: "CLIMATE_STATE", value: value, valueType: "ENUM",
                                                      unit: nil, quality: "VALID",
                                                      collectedAt: "2026-11-30T07:50:05Z")
            let field = try! RemoteControlFixtures.decode(VehicleSnapshotFieldDTO.self, payload)
            return SnapshotFieldPresenter.make(field: field, capability: p2ClimateCapability)?
                .valueDisplay
        }
        XCTAssertEqual(display("COOLING"), .localizedKey("remote_climate_state_cooling"))
        XCTAssertEqual(display("OFF"), .localizedKey("remote_climate_state_off"))
        XCTAssertEqual(display("SOMETHING"), .localizedKey("remote_field_value_unknown"))
    }
}
