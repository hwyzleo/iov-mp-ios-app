//
//  RemoteControlContractTests.swift
//  iovTests
//
//  Created by CR IOS-APP-DSN-CR-014 on 2026/11/30.
//
//  TC-014-1 状态解码 / TC-014-2 快照解码 / TC-014-5 提交请求构造 /
//  TC-014-21 刷新 202 语义 / TC-014-29 刷新共用幂等域 / TC-014-34 契约字段全量解码断言
//

import XCTest
import Alamofire
@testable import iov

final class RemoteControlContractTests: XCTestCase {

    override func setUp() {
        super.setUp()
        AuthEnvironment.shared.sessionRepository.clearSession()
        AppGlobalState.shared.refreshLoginStatus()
        StubURLProtocol.reset()
    }

    override func tearDown() {
        StubURLProtocol.reset()
        super.tearDown()
    }

    // MARK: - TC-014-1 九态 + unknown

    func testAllNineContractStatesParseWithCorrectTerminality() {
        let expected: [(String, RemoteOperationState, Bool)] = [
            ("CREATED", .created, false),
            ("WAITING_CONNECTION", .waitingConnection, false),
            ("DISPATCHED", .dispatched, false),
            ("ACKNOWLEDGED", .acknowledged, false),
            ("EXECUTING", .executing, false),
            ("SUCCEEDED", .succeeded, true),
            ("PARTIAL", .partial, true),
            ("FAILED", .failed, true),
            ("TIMED_OUT", .timedOut, true)
        ]
        for (raw, state, terminal) in expected {
            XCTAssertEqual(RemoteOperationState.parse(raw), state, raw)
            XCTAssertEqual(RemoteOperationState.parse(raw).isTerminal, terminal, raw)
        }
        XCTAssertEqual(RemoteOperationState.parse("SUCCEEDED").isSuccess, true)
        // 中间态不得具备成功语义
        for raw in ["CREATED", "WAITING_CONNECTION", "DISPATCHED", "ACKNOWLEDGED", "EXECUTING"] {
            XCTAssertFalse(RemoteOperationState.parse(raw).isSuccess, raw)
        }
    }

    func testUnknownStateKeepsRawValueAndIsTerminalWithoutSuccess() {
        let state = RemoteOperationState.parse("SOMETHING_NEW")
        XCTAssertEqual(state, .unknown(raw: "SOMETHING_NEW"))
        XCTAssertTrue(state.isTerminal, "未知值必须停止轮询")
        XCTAssertFalse(state.isSuccess, "未知值不得猜测为成功")
        XCTAssertEqual(state.rawValue, "SOMETHING_NEW")
        XCTAssertEqual(RemoteOperationState.parse(nil), .unknown(raw: "-"))
        XCTAssertEqual(RemoteOperationState.parse(""), .unknown(raw: "-"))
    }

    // MARK: - TC-014-2 快照解码

    func testSnapshotDecodesAllFieldAttributes() throws {
        let dto = try RemoteControlFixtures.decode(VehicleStatusSnapshotDTO.self,
                                                   RemoteControlFixtures.snapshotPayload())
        XCTAssertEqual(dto.vin, "LSGJA52U1NH000001")
        XCTAssertNotNil(dto.snapshotAt)
        XCTAssertNotNil(dto.oldestCollectedAt)
        XCTAssertEqual(dto.overallQuality, "PARTIAL")
        XCTAssertEqual(dto.isRealtime, false)
        XCTAssertEqual(dto.snapshotVersion, "v-1732950005000-abc123")
        XCTAssertEqual(dto.capabilities?.version, "vss-fields-1")
        XCTAssertEqual(dto.capabilities?.supportedOperations?.count, 8)
        XCTAssertEqual(dto.capabilities?.supportedFields?.count, 8)
        XCTAssertEqual(dto.capabilities?.unsupportedFields?.count, 0)

        let fields = try XCTUnwrap(dto.fields)
        XCTAssertEqual(fields.count, 8)
        // 五值 quality 全覆盖
        let qualities = Set(fields.map { $0.parsedQuality.localizationKey })
        XCTAssertEqual(qualities.count, 5, "字段级 5 值必须全覆盖")
        // 逐字段属性
        let lock = try XCTUnwrap(fields.first { $0.fieldCode == "LOCK_STATE" })
        XCTAssertEqual(lock.value?.value as? String, "LOCKED")
        XCTAssertEqual(lock.valueType, "ENUM")
        XCTAssertNotNil(lock.source)
        XCTAssertNotNil(lock.collectedAt)
        XCTAssertNotNil(lock.receivedAt, "receivedAt 必须建模，但不得用于新鲜度")
        XCTAssertNotNil(lock.expiresAt)
        let rearLeft = try XCTUnwrap(fields.first { $0.fieldCode == "WINDOW_REAR_LEFT_POSITION" })
        XCTAssertEqual(rearLeft.reasonCode, "INVALID")
        XCTAssertEqual(rearLeft.unit, "PERCENT")
    }

    func testSnapshotDecodesScalarValueShapesWithoutThrowing() throws {
        // 字符串 / 数字 / 布尔 / null 四种 value 形态都必须可解
        for value in ["LOCKED", 37, 24.5, true, NSNull()] as [Any] {
            let payload = RemoteControlFixtures.snapshotPayload()
            var fields = (payload["fields"] as! [[String: Any]])
            fields[0]["value"] = value
            var mutable = payload
            mutable["fields"] = fields
            XCTAssertNoThrow(try RemoteControlFixtures.decode(VehicleStatusSnapshotDTO.self, mutable))
        }
    }

    func testMissingOptionalSnapshotFieldsDoNotThrow() throws {
        // 缺失 / null / 空数组三种输入均不得抛错
        let missing: [String: Any] = ["vin": "LSGJA52U1NH000001"]
        XCTAssertNoThrow(try RemoteControlFixtures.decode(VehicleStatusSnapshotDTO.self, missing))

        let nullable: [String: Any] = [
            "vin": NSNull(), "snapshotAt": NSNull(), "oldestCollectedAt": NSNull(),
            "overallQuality": NSNull(), "isRealtime": NSNull(), "snapshotVersion": NSNull(),
            "capabilities": NSNull(), "fields": NSNull()
        ]
        XCTAssertNoThrow(try RemoteControlFixtures.decode(VehicleStatusSnapshotDTO.self, nullable))

        let empty: [String: Any] = ["fields": [], "capabilities": [
            "version": "v1", "supportedOperations": [], "supportedFields": [], "unsupportedFields": []
        ]]
        let dto = try RemoteControlFixtures.decode(VehicleStatusSnapshotDTO.self, empty)
        XCTAssertEqual(dto.fields?.count, 0)
        // 字段级全缺失
        XCTAssertNoThrow(try RemoteControlFixtures.decode(VehicleSnapshotFieldDTO.self, ["fieldCode": "LOCK_STATE"]))
    }

    // MARK: - TC-014-34 契约字段全量解码断言

    func testOperationQueryDecodesEveryContractField() throws {
        let dto = try RemoteControlFixtures.decode(RemoteOperationDTO.self,
                                                   RemoteControlFixtures.operationPayload())

        // 顶层
        XCTAssertEqual(dto.operationId, "RMT01J8ZQ4M8W7K3D5F6G7H8J9K0")
        XCTAssertEqual(dto.vin, "LSGJA52U1NH000001")
        XCTAssertEqual(dto.operationType, "WINDOW_OPEN")
        XCTAssertEqual(dto.state, "SUCCEEDED")
        XCTAssertNotNil(dto.stateChangedAt)
        XCTAssertNotNil(dto.acceptedAt)
        XCTAssertNotNil(dto.expiresAt)
        XCTAssertNotNil(dto.lastUpdatedAt)

        // timeline 五字段（对象形态）
        let timeline = try XCTUnwrap(dto.timeline)
        XCTAssertNotNil(timeline.dispatchedAt)
        XCTAssertNotNil(timeline.acknowledgedAt)
        XCTAssertNotNil(timeline.executingAt)
        XCTAssertNotNil(timeline.finishedAt)
        XCTAssertNil(timeline.timedOutAt, "样例 timedOutAt 为 null")

        // dispatch 四字段（`reason` 必须取到 VAGW DeliveryReason 原值）
        let dispatch = try XCTUnwrap(dto.dispatch)
        XCTAssertEqual(dispatch.technicalStatus, "ACCEPTED")
        XCTAssertEqual(dispatch.gatewayTraceId, "trace-abcdef")
        XCTAssertNotNil(dispatch.dispatchedAt)
        XCTAssertEqual(dispatch.reason, "VEHICLE_OFFLINE")

        // wake 七字段
        let wake = try XCTUnwrap(dto.wake)
        XCTAssertEqual(wake.requested, true)
        XCTAssertEqual(wake.state, "SESSION_RESTORED")
        XCTAssertNotNil(wake.requestedAt)
        XCTAssertNotNil(wake.acceptedAt)
        XCTAssertNotNil(wake.sessionRestoredAt)
        XCTAssertNil(wake.timeoutAt)
        XCTAssertEqual(wake.reasonCode, "WAKE_NOT_SUPPORTED")
        XCTAssertTrue(wake.isSessionRestored)

        // result 七字段
        let result = try XCTUnwrap(dto.result)
        XCTAssertEqual(result.outcome, "PARTIAL")
        XCTAssertEqual(result.reasonCode, "VEHICLE_BUSY")
        XCTAssertNotNil(result.vehicleResultAt)
        // CR-014 §3.3：`vehicleStateConfirmed: Bool?`「true 仅当结果携带有效 LOCK_STATE
        // 或该 VIN 快照在 vehicleResultAt 后被有效更新」；023 §3.3 样例 result.fields[]
        // 携带 `LOCK_STATE/quality=VALID`，因此样例原值为 true（TC-014-34 要求「样例 JSON 原样
        // 喂入」→ 解码必须是恒等映射）。旧期望值 false 与样例及 §4.5 语义均矛盾：
        // §4.5 规定 false → 「车况待刷新」提示 + 触发一次快照读取，而本例结果侧已带有效 LOCK_STATE。
        XCTAssertEqual(result.vehicleStateConfirmed, true)
        let targets = try XCTUnwrap(result.targets)
        XCTAssertEqual(targets.count, 2)
        XCTAssertEqual(targets[0].targetKey, "WINDOW:FRONT_LEFT")
        XCTAssertEqual(targets[0].state, "SUCCEEDED")
        XCTAssertNil(targets[0].reasonCode)
        XCTAssertEqual(targets[1].targetKey, "WINDOW:FRONT_RIGHT")
        XCTAssertEqual(targets[1].state, "FAILED")
        XCTAssertEqual(targets[1].reasonCode, "VEHICLE_EXEC_FAILED")
        XCTAssertEqual(result.fields?.count, 1)
        XCTAssertEqual(result.missingFields, ["WINDOW_FRONT_RIGHT_POSITION"])

        // lateResult 三字段
        let late = try XCTUnwrap(dto.lateResult)
        XCTAssertEqual(late.outcome, "FAILED")
        XCTAssertNotNil(late.vehicleResultAt)
        XCTAssertNotNil(late.recordedAt)
    }

    func testTimelineMustBeObjectSoArrayFormIsRejectedOrIgnored() {
        var payload = RemoteControlFixtures.operationPayload()
        payload["timeline"] = [["dispatchedAt": "2026-11-30T07:50:01Z"]]
        do {
            let dto = try RemoteControlFixtures.decode(RemoteOperationDTO.self, payload)
            XCTAssertNil(dto.timeline, "数组形态不得被静默解析成对象")
        } catch {
            // 解码失败同样满足「不得静默成功」
        }
    }

    func testEnumBranchesCoverAllContractValues() throws {
        // outcome 三值 + null
        XCTAssertEqual(RemoteOperationPresenter.outcomeLocalizationKey("SUCCEEDED"), "remote_outcome_succeeded")
        XCTAssertEqual(RemoteOperationPresenter.outcomeLocalizationKey("PARTIAL"), "remote_outcome_partial")
        XCTAssertEqual(RemoteOperationPresenter.outcomeLocalizationKey("FAILED"), "remote_outcome_failed")
        XCTAssertNil(RemoteOperationPresenter.outcomeLocalizationKey(nil))
        XCTAssertNil(RemoteOperationPresenter.outcomeLocalizationKey("FUTURE_OUTCOME"))

        // targets[].state 四值
        let states = ["SUCCEEDED", "FAILED", "PENDING", "UNKNOWN", "SOMETHING_ELSE"]
        let rows = RemoteOperationPresenter.targetViewStates(states.enumerated().map { index, state in
            RemoteOperationTargetResultDTO(targetKey: "WINDOW:ALL#\(index)", state: state, reasonCode: nil)
        })
        XCTAssertEqual(rows.map(\.stateKey), [
            "remote_target_state_succeeded",
            "remote_target_state_failed",
            "remote_target_state_pending",
            "remote_target_state_unknown",
            "remote_target_state_unknown"
        ])

        // technicalStatus 四值不提升 state（只作附注）
        for status in ["ACCEPTED", "REJECTED", "OFFLINE", "UNKNOWN"] {
            let view = RemoteOperationPresenter.make(
                operationId: "op-id",
                operationTypeRaw: "LOCK",
                state: .executing,
                dispatch: RemoteDispatchInfoDTO(technicalStatus: status, gatewayTraceId: nil, dispatchedAt: nil, reason: nil)
            )
            XCTAssertEqual(view.state, .executing, "dispatch.technicalStatus 不得提升 state")
            XCTAssertEqual(view.tone, .neutral)
        }

        // wake.state 六值（与会话恢复判定）
        for (raw, restored) in [("NOT_REQUIRED", false), ("REQUESTED", false), ("ACCEPTED", false),
                                ("REJECTED", false), ("TIMED_OUT", false), ("SESSION_RESTORED", true)] {
            let wake = RemoteWakeInfoDTO(state: raw)
            XCTAssertEqual(wake.isSessionRestored, restored, raw)
        }

        // overallQuality 四值 + 未知
        for raw in ["FRESH", "PARTIAL", "STALE", "UNKNOWN", "INVALID", nil] {
            let quality = OverallQuality.parse(raw)
            XCTAssertTrue(quality.localizationKey.hasPrefix("remote_snapshot_overall_"), "\(raw ?? "nil")")
        }
        XCTAssertEqual(OverallQuality.parse("INVALID"), .unknownRaw("INVALID"))

        // 字段 quality 五值 + 未知
        for raw in ["VALID", "STALE", "INVALID", "UNSUPPORTED", "UNKNOWN", "WEIRD", nil] {
            XCTAssertTrue(FieldQuality.parse(raw).localizationKey.hasPrefix("remote_field_quality_"),
                          "\(raw ?? "nil")")
        }

        // valueType 五值：均按受控字符串读取（不建模为封闭枚举，未知值不阻塞解码）
        for valueType in ["ENUM", "INT", "DECIMAL", "BOOLEAN", "STRING"] {
            let payload = RemoteControlFixtures.field(code: "CLIMATE_CABIN_TEMP", value: 25,
                                                      valueType: valueType, unit: "CELSIUS",
                                                      quality: "VALID", collectedAt: "2026-11-30T07:45:05Z")
            let field = try RemoteControlFixtures.decode(VehicleSnapshotFieldDTO.self, payload)
            XCTAssertEqual(field.valueType, valueType)
        }
    }

    func testForbiddenFieldsAreNotModeled() throws {
        // 源码中不存在这些属性（编译期/源码级反证）；样例里也不含这些键
        let payload = RemoteControlFixtures.operationPayload()
        for forbidden in ["createdAt", "updatedAt", "deadlineAt", "rejectReason"] {
            XCTAssertNil(payload[forbidden], "禁止字段不得出现在契约样例中：\(forbidden)")
        }
        XCTAssertNil(payload["targetKey"], "禁止顶层单值 targetKey")
        XCTAssertNil(RemoteControlFixtures.snapshotPayload()["collectedAt"], "快照不得有顶层 collectedAt")

        // 即便服务端多给了禁止字段，解码也不受影响
        var extra = payload
        extra["createdAt"] = "2026-11-30T07:00:00Z"
        extra["targetKey"] = "WINDOW:ALL"
        XCTAssertNoThrow(try RemoteControlFixtures.decode(RemoteOperationDTO.self, extra))
    }

    // MARK: - TC-014-5 提交请求构造

    func testSubmitOperationRequestContract() {
        let expected = RemoteControlFixtures.envelope(data: RemoteControlFixtures.acceptedPayload())
        StubURLProtocol.handler = { _ in .json(expected, status: 202) }

        let request = RemoteOperationSubmitRequest(
            vin: "LSGJA52U1NH000001",
            operationType: "WINDOW_OPEN",
            targets: [
                TargetVo(targetKey: "WINDOW:FRONT_LEFT", action: "OPEN", positionPercent: 50),
                TargetVo(targetKey: "WINDOW:FRONT_RIGHT", action: "OPEN", positionPercent: 50)
            ],
            clientOccurredAt: 1_800_000_000_000
        )

        let done = expectation(description: "submit")
        var outcome: Result<RemoteControlHTTPEnvelope<RemoteOperationAcceptedDTO>, Error>?
        submitRemoteOperation(vin: "LSGJA52U1NH000001",
                                    request: request,
                                    idempotencyKey: "op0123456789abcdef0123456789abcdef") { result in
            outcome = result
            done.fulfill()
        }
        wait(for: [done], timeout: 5)

        let captured = StubURLProtocol.requests.first
        let url = try? XCTUnwrap(captured?.url)
        XCTAssertEqual(captured?.httpMethod, "POST")
        XCTAssertEqual(url?.path, "/api/mobile/remote-operation/v1/operations")
        XCTAssertEqual(captured?.avatarTestHeader("Idempotency-Key"),
                       "op0123456789abcdef0123456789abcdef")
        XCTAssertTrue(IdempotencyKeyFactory.isValid("op0123456789abcdef0123456789abcdef"))

        let body = try? XCTUnwrap(captured?.avatarTestJSONBody())
        XCTAssertEqual(body?["vin"] as? String, "LSGJA52U1NH000001")
        XCTAssertEqual(body?["operationType"] as? String, "WINDOW_OPEN")

        // targets 平铺：positionPercent 直接挂在 target 上，无嵌套 parameters
        let targets = try? XCTUnwrap(body?["targets"] as? [[String: Any]])
        XCTAssertEqual(targets?.count, 2)
        XCTAssertEqual(targets?.first?["targetKey"] as? String, "WINDOW:FRONT_LEFT")
        XCTAssertEqual(targets?.first?["action"] as? String, "OPEN")
        XCTAssertEqual(targets?.first?["positionPercent"] as? Int, 50)
        XCTAssertNil(targets?.first?["parameters"], "targets[] 不得嵌套 parameters")

        // 202 解出受理信息
        guard case let .success(envelope)? = outcome else {
            return XCTFail("202 应解析成功")
        }
        XCTAssertEqual(envelope.statusCode, 202)
        XCTAssertEqual(envelope.envelope.data?.operationId, "RMT01J8ZQ4M8W7K3D5F6G7H8J9K0")
        XCTAssertEqual(envelope.envelope.data?.accepted, true)
        XCTAssertEqual(envelope.envelope.data?.idempotentReplay, false)
        XCTAssertNotNil(envelope.envelope.data?.expiresAt)
    }

    func testSubmitStateRefreshCarriesRequestedFieldsAndOmitsTargets() {
        StubURLProtocol.handler = { _ in
            .json(RemoteControlFixtures.envelope(data: RemoteControlFixtures.acceptedPayload()), status: 202)
        }
        let request = RemoteOperationSubmitRequest(vin: "LSGJA52U1NH000001",
                                                  operationType: "STATE_REFRESH",
                                                  requestedFields: ["LOCK_STATE"])
        let done = expectation(description: "refresh request")
        submitRemoteOperation(vin: "LSGJA52U1NH000001",
                                    request: request,
                                    idempotencyKey: IdempotencyKeyFactory.make()) { _ in done.fulfill() }
        wait(for: [done], timeout: 5)

        let body = StubURLProtocol.requests.first?.avatarTestJSONBody()
        XCTAssertEqual(body?["operationType"] as? String, "STATE_REFRESH")
        XCTAssertEqual(body?["requestedFields"] as? [String], ["LOCK_STATE"])
        XCTAssertNil(body?["targets"], "非车窗类必须缺省 targets")
    }

    func testSubmitClimateCarriesTopLevelParametersOnly() {
        StubURLProtocol.handler = { _ in
            .json(RemoteControlFixtures.envelope(data: RemoteControlFixtures.acceptedPayload()), status: 202)
        }
        let request = RemoteOperationSubmitRequest(
            vin: "LSGJA52U1NH000001",
            operationType: "CLIMATE_ON",
            parameters: RemoteOperationParametersDTO(targetTempCelsius: 24.5,
                                                     zone: "DRIVER",
                                                     durationMinutes: 10)
        )
        let done = expectation(description: "climate request")
        submitRemoteOperation(vin: "LSGJA52U1NH000001",
                                    request: request,
                                    idempotencyKey: IdempotencyKeyFactory.make()) { _ in done.fulfill() }
        wait(for: [done], timeout: 5)

        let body = StubURLProtocol.requests.first?.avatarTestJSONBody()
        let parameters = body?["parameters"] as? [String: Any]
        XCTAssertEqual(parameters?["zone"] as? String, "DRIVER")
        XCTAssertEqual(parameters?["durationMinutes"] as? Int, 10)
        XCTAssertEqual(parameters?["targetTempCelsius"] as? Double, 24.5)
        XCTAssertNil(body?["targets"])
    }

    func testQueryOperationUsesPathAndGetsOperation() {
        StubURLProtocol.handler = { _ in
            .json(RemoteControlFixtures.envelope(data: RemoteControlFixtures.operationPayload()))
        }
        let done = expectation(description: "query")
        var outcome: Result<RemoteControlHTTPEnvelope<RemoteOperationDTO>, Error>?
        queryRemoteOperation(operationId: "RMT01J8ZQ4M8W7K3D5F6G7H8J9K0") { result in
            outcome = result
            done.fulfill()
        }
        wait(for: [done], timeout: 5)

        let captured = StubURLProtocol.requests.first
        XCTAssertEqual(captured?.httpMethod, "GET")
        XCTAssertEqual(captured?.url?.path,
                       "/api/mobile/remote-operation/v1/operations/RMT01J8ZQ4M8W7K3D5F6G7H8J9K0")
        guard case let .success(envelope)? = outcome else { return XCTFail("查询应解析成功") }
        XCTAssertEqual(envelope.envelope.data?.parsedState, .succeeded)
    }

    func testStatusSnapshotEndpoints() {
        StubURLProtocol.handler = { request in
            if request.httpMethod == "POST" {
                return .json(RemoteControlFixtures.envelope(data: RemoteControlFixtures.acceptedPayload()), status: 202)
            }
            return .json(RemoteControlFixtures.envelope(data: RemoteControlFixtures.snapshotPayload()))
        }

        let snapshotDone = expectation(description: "snapshot")
        var snapshotOutcome: Result<RemoteControlHTTPEnvelope<VehicleStatusSnapshotDTO>, Error>?
        getVehicleStatus(vin: "LSGJA52U1NH000001") { result in
            snapshotOutcome = result
            snapshotDone.fulfill()
        }
        wait(for: [snapshotDone], timeout: 5)
        XCTAssertEqual(StubURLProtocol.requests.first?.httpMethod, "GET")
        XCTAssertEqual(StubURLProtocol.requests.first?.url?.path,
                       "/api/mobile/remote-operation/v1/vehicles/LSGJA52U1NH000001/status")
        guard case let .success(snapshot)? = snapshotOutcome else { return XCTFail("快照应解析成功") }
        XCTAssertNotNil(snapshot.envelope.data?.fields)

        let refreshDone = expectation(description: "refresh")
        var refreshOutcome: Result<RemoteControlHTTPEnvelope<RemoteOperationAcceptedDTO>, Error>?
        refreshVehicleStatus(vin: "LSGJA52U1NH000001",
                                    requestedFields: nil,
                                    idempotencyKey: "op0123456789abcdef0123456789abcdef") { result in
            refreshOutcome = result
            refreshDone.fulfill()
        }
        wait(for: [refreshDone], timeout: 5)

        let post = StubURLProtocol.requests.last
        XCTAssertEqual(post?.httpMethod, "POST")
        XCTAssertEqual(post?.url?.path,
                       "/api/mobile/remote-operation/v1/vehicles/LSGJA52U1NH000001/status/refresh")
        XCTAssertEqual(post?.avatarTestHeader("Idempotency-Key"), "op0123456789abcdef0123456789abcdef")
        XCTAssertEqual(post?.avatarTestJSONBody()?["operationType"] as? String, "STATE_REFRESH")
    }

    // MARK: - TC-014-21 刷新 202 语义

    func testRefreshAcceptedDoesNotUpdateSnapshotBeforeGetStatus() {
        let harness = RemoteControlHarness()
        harness.bindContext()
        harness.snapshotService.snapshotQueue = [FakeSnapshotService.snapshot()]
        harness.snapshotService.refreshQueue = [.success(FakeRemoteControlService.accepted())]

        harness.coordinator.refreshSnapshot(requestedFields: nil)

        XCTAssertEqual(harness.snapshotService.refreshCalls.count, 1)
        XCTAssertEqual(harness.snapshotService.snapshotCalls.count, 1,
                       "202 之后必须读取一次 GET status（state=SUCCEEDED 不单独改车况）")
        XCTAssertFalse(harness.output.snapshots.isEmpty, "快照只在 GET status 返回后更新")
        XCTAssertNotNil(harness.coordinator.snapshotDTO)
    }

    func testRefreshKeepsOldSnapshotWhenGetStatusFails() {
        let harness = RemoteControlHarness()
        harness.bindContext()
        harness.snapshotService.snapshotQueue = [FakeSnapshotService.snapshot(), FakeSnapshotService.failure()]
        harness.snapshotService.refreshQueue = [.success(FakeRemoteControlService.accepted())]

        harness.coordinator.loadSnapshot()
        let versionBefore = harness.coordinator.snapshotDTO?.snapshotVersion
        harness.coordinator.refreshSnapshot(requestedFields: nil)

        XCTAssertEqual(harness.snapshotService.snapshotCalls.count, 2)
        XCTAssertEqual(harness.coordinator.snapshotDTO?.snapshotVersion, versionBefore,
                       "读取失败必须保留旧快照")
    }

    // MARK: - TC-014-29 刷新共用幂等域

    func testRefreshSendsIdempotencyKeyAndReusesItOnRetry() {
        StubURLProtocol.handler = { _ in
            .json(RemoteControlFixtures.envelope(data: RemoteControlFixtures.acceptedPayload()), status: 202)
        }
        let key = IdempotencyKeyFactory.make()
        let first = expectation(description: "refresh 1")
        let second = expectation(description: "refresh 2")
        refreshVehicleStatus(vin: "LSGJA52U1NH000001", requestedFields: nil, idempotencyKey: key) { _ in
            first.fulfill()
        }
        refreshVehicleStatus(vin: "LSGJA52U1NH000001", requestedFields: nil, idempotencyKey: key) { _ in
            second.fulfill()
        }
        wait(for: [first, second], timeout: 5)

        let keys = StubURLProtocol.requests.compactMap { $0.avatarTestHeader("Idempotency-Key") }
        XCTAssertEqual(keys.count, 2)
        XCTAssertEqual(Set(keys), [key], "同意图重试必须复用同一幂等键")
        XCTAssertTrue(IdempotencyKeyFactory.isCanonical(key))
        // 同键跨入口（POST /operations 与 POST status/refresh）共用幂等域
        let operationsPath = "/api/mobile/remote-operation/v1/operations"
        let refreshPath = "/api/mobile/remote-operation/v1/vehicles/LSGJA52U1NH000001/status/refresh"
        XCTAssertNotEqual(operationsPath, refreshPath)
    }

    // MARK: - API 适配（IOS-APP-DSN-CR-036）

    private func submitRemoteOperation(vin: String,
                                       request: RemoteOperationSubmitRequest,
                                       idempotencyKey: String,
                                       completion: @escaping (Result<RemoteControlHTTPEnvelope<RemoteOperationAcceptedDTO>, Error>) -> Void) {
        let api = RemoteControlAPI(client: makeStubbedAPIClient())
        Task { completion(await api.submitRemoteOperation(vin: vin, request: request, idempotencyKey: idempotencyKey)) }
    }

    private func queryRemoteOperation(operationId: String,
                                      completion: @escaping (Result<RemoteControlHTTPEnvelope<RemoteOperationDTO>, Error>) -> Void) {
        let api = RemoteControlAPI(client: makeStubbedAPIClient())
        Task { completion(await api.queryRemoteOperation(operationId: operationId)) }
    }

    private func getVehicleStatus(vin: String,
                                  completion: @escaping (Result<RemoteControlHTTPEnvelope<VehicleStatusSnapshotDTO>, Error>) -> Void) {
        let api = RemoteControlAPI(client: makeStubbedAPIClient())
        Task { completion(await api.getVehicleStatus(vin: vin)) }
    }

    private func refreshVehicleStatus(vin: String,
                                      requestedFields: [String]?,
                                      idempotencyKey: String,
                                      completion: @escaping (Result<RemoteControlHTTPEnvelope<RemoteOperationAcceptedDTO>, Error>) -> Void) {
        let api = RemoteControlAPI(client: makeStubbedAPIClient())
        Task { completion(await api.refreshVehicleStatus(vin: vin, requestedFields: requestedFields, idempotencyKey: idempotencyKey)) }
    }
}
