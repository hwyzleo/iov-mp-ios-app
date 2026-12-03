//
//  RemoteControlTestSupport.swift
//  iovTests
//
//  Created by CR IOS-APP-DSN-CR-014 on 2026/11/30.
//
//  测试替身与契约样例（IOS-APP-DSN-CR-014 §12 / IOV-TSP-DSN-CR-023 §3.2 §3.3 §3.4）
//

import Foundation
import XCTest
@testable import iov

// MARK: - 契约样例 JSON

enum RemoteControlFixtures {

    /// 023 §3.3 操作查询样例（逐字段齐全：`dispatch.reason` / `wake` 七字段 / `result` 七字段 / `lateResult` 三字段）
    static func operationPayload(state: String = "SUCCEEDED") -> [String: Any] {
        return [
            "operationId": "RMT01J8ZQ4M8W7K3D5F6G7H8J9K0",
            "vin": "LSGJA52U1NH000001",
            "operationType": "WINDOW_OPEN",
            "state": state,
            "stateChangedAt": "2026-11-30T07:50:06Z",
            "acceptedAt": "2026-11-30T07:50:00Z",
            "expiresAt": "2026-11-30T08:05:00Z",
            "timeline": [
                "dispatchedAt": "2026-11-30T07:50:01Z",
                "acknowledgedAt": "2026-11-30T07:50:02Z",
                "executingAt": "2026-11-30T07:50:03Z",
                "finishedAt": "2026-11-30T07:50:06Z",
                "timedOutAt": NSNull()
            ],
            "dispatch": [
                "technicalStatus": "ACCEPTED",
                "gatewayTraceId": "trace-abcdef",
                "dispatchedAt": "2026-11-30T07:50:01Z",
                "reason": "VEHICLE_OFFLINE"
            ],
            "wake": [
                "requested": true,
                "state": "SESSION_RESTORED",
                "requestedAt": "2026-11-30T07:49:58Z",
                "acceptedAt": "2026-11-30T07:49:59Z",
                "sessionRestoredAt": "2026-11-30T07:50:00Z",
                "timeoutAt": NSNull(),
                "reasonCode": "WAKE_NOT_SUPPORTED"
            ],
            "result": [
                "outcome": "PARTIAL",
                "reasonCode": "VEHICLE_BUSY",
                "vehicleResultAt": "2026-11-30T07:50:06Z",
                "vehicleStateConfirmed": true,
                "targets": [
                    [
                        "targetKey": "WINDOW:FRONT_LEFT",
                        "state": "SUCCEEDED",
                        "reasonCode": NSNull()
                    ],
                    [
                        "targetKey": "WINDOW:FRONT_RIGHT",
                        "state": "FAILED",
                        "reasonCode": "VEHICLE_EXEC_FAILED"
                    ]
                ],
                "fields": [
                    [
                        "fieldCode": "LOCK_STATE",
                        "value": "LOCKED",
                        "valueType": "ENUM",
                        "unit": NSNull(),
                        "quality": "VALID",
                        "source": "VEHICLE_REPORT",
                        "collectedAt": "2026-11-30T07:50:05Z",
                        "receivedAt": "2026-11-30T07:50:05Z",
                        "expiresAt": "2026-11-30T08:50:05Z",
                        "reasonCode": NSNull()
                    ]
                ],
                "missingFields": ["WINDOW_FRONT_RIGHT_POSITION"]
            ],
            "lateResult": [
                "outcome": "FAILED",
                "vehicleResultAt": "2026-11-30T07:52:00Z",
                "recordedAt": "2026-11-30T07:52:05Z"
            ],
            "lastUpdatedAt": "2026-11-30T07:52:05Z"
        ]
    }

    /// 023 §3.4 快照样例（含 capabilities / snapshotVersion / 字段 receivedAt / reasonCode / valueType / unit）
    static func snapshotPayload(overallQuality: String = "PARTIAL") -> [String: Any] {
        return [
            "vin": "LSGJA52U1NH000001",
            "snapshotAt": "2026-11-30T07:50:05Z",
            "oldestCollectedAt": "2026-11-30T06:10:05Z",
            "overallQuality": overallQuality,
            "isRealtime": false,
            "snapshotVersion": "v-1732950005000-abc123",
            "capabilities": [
                "version": "vss-fields-1",
                "supportedOperations": [
                    "STATE_REFRESH", "FIND_VEHICLE", "LOCK", "UNLOCK",
                    "WINDOW_OPEN", "WINDOW_CLOSE", "CLIMATE_ON", "CLIMATE_OFF"
                ],
                "supportedFields": [
                    "LOCK_STATE",
                    "WINDOW_FRONT_LEFT_POSITION", "WINDOW_FRONT_RIGHT_POSITION",
                    "WINDOW_REAR_LEFT_POSITION", "WINDOW_REAR_RIGHT_POSITION",
                    "CLIMATE_STATE", "CLIMATE_TARGET_TEMP", "CLIMATE_CABIN_TEMP"
                ],
                "unsupportedFields": []
            ],
            "fields": [
                field(code: "LOCK_STATE", value: "LOCKED", valueType: "ENUM", unit: nil,
                      quality: "VALID", collectedAt: "2026-11-30T07:50:05Z"),
                field(code: "WINDOW_FRONT_LEFT_POSITION", value: 37, valueType: "INT", unit: "PERCENT",
                      quality: "VALID", collectedAt: "2026-11-30T07:40:05Z"),
                field(code: "WINDOW_FRONT_RIGHT_POSITION", value: 100, valueType: "INT", unit: "PERCENT",
                      quality: "STALE", collectedAt: "2026-11-30T06:10:05Z"),
                field(code: "WINDOW_REAR_LEFT_POSITION", value: NSNull(), valueType: "INT", unit: "PERCENT",
                      quality: "INVALID", collectedAt: nil, reasonCode: "INVALID"),
                field(code: "WINDOW_REAR_RIGHT_POSITION", value: NSNull(), valueType: "INT", unit: "PERCENT",
                      quality: "UNSUPPORTED", collectedAt: nil, reasonCode: "NOT_SUPPORTED"),
                field(code: "CLIMATE_STATE", value: "COOLING", valueType: "ENUM", unit: nil,
                      quality: "UNKNOWN", collectedAt: nil, reasonCode: "NOT_YET_REPORTED"),
                field(code: "CLIMATE_TARGET_TEMP", value: 24.5, valueType: "DECIMAL", unit: "CELSIUS",
                      quality: "VALID", collectedAt: "2026-11-30T07:45:05Z"),
                field(code: "CLIMATE_CABIN_TEMP", value: "26.0", valueType: "DECIMAL", unit: "CELSIUS",
                      quality: "VALID", collectedAt: "2026-11-30T07:45:05Z")
            ]
        ]
    }

    static func field(code: String,
                      value: Any,
                      valueType: String,
                      unit: String?,
                      quality: String,
                      collectedAt: String?,
                      reasonCode: String? = nil) -> [String: Any] {
        var payload: [String: Any] = [
            "fieldCode": code,
            "value": value,
            "valueType": valueType,
            "quality": quality,
            "source": "VEHICLE_REPORT",
            "receivedAt": "2026-11-30T07:50:06Z",
            "expiresAt": "2026-11-30T08:50:05Z"
        ]
        payload["unit"] = unit ?? NSNull()
        payload["collectedAt"] = collectedAt ?? NSNull()
        payload["reasonCode"] = reasonCode ?? NSNull()
        return payload
    }

    /// 202 受理体样例
    static func acceptedPayload(idempotentReplay: Bool = false,
                                state: String = "CREATED") -> [String: Any] {
        return [
            "operationId": "RMT01J8ZQ4M8W7K3D5F6G7H8J9K0",
            "vin": "LSGJA52U1NH000001",
            "operationType": "UNLOCK",
            "state": state,
            "accepted": true,
            "idempotentReplay": idempotentReplay,
            "acceptedAt": "2026-11-30T07:50:00Z",
            "expiresAt": "2026-11-30T08:05:00Z",
            "links": ["self": "/api/mobile/remote-operation/v1/operations/RMT01J8ZQ4M8W7K3D5F6G7H8J9K0"]
        ]
    }

    static func envelope(code: String = "000000", data: [String: Any]? = nil) -> Data {
        var payload: [String: Any] = ["code": code, "message": "ok", "ts": 1_700_000_000_000]
        if let data { payload["data"] = data }
        return try! JSONSerialization.data(withJSONObject: payload)
    }

    static func decode<T: Decodable>(_ type: T.Type, _ payload: [String: Any]) throws -> T {
        let data = try JSONSerialization.data(withJSONObject: payload)
        return try TspManager.makeDecoder().decode(T.self, from: data)
    }
}

// MARK: - 上下文存储替身

final class InMemoryContextStore: RemoteOperationContextStoring {

    private(set) var records: [String: RemoteOperationContext] = [:]
    private(set) var purgeCalls: [(now: Date, accountOwner: String?)] = []

    func loadAll() -> [RemoteOperationContext] {
        Array(records.values)
    }

    func upsert(_ context: RemoteOperationContext) {
        records[context.storageKey] = context
    }

    func remove(operationId: String) {
        records.removeValue(forKey: operationId)
        if let key = records.keys.first(where: { records[$0]?.operationId == operationId }) {
            records.removeValue(forKey: key)
        }
    }

    func removeAll() {
        records.removeAll()
    }

    @discardableResult
    func purge(now: Date, accountOwner: String?) -> [String] {
        purgeCalls.append((now, accountOwner))
        var removed: [String] = []
        for (key, record) in records {
            let expired = RemoteOperationRecoveryPolicy.isExpired(context: record, now: now)
            let foreign: Bool = {
                guard let owner = record.accountOwner, let current = accountOwner else { return false }
                return owner != current
            }()
            if expired || foreign { removed.append(key) }
        }
        for key in removed { records.removeValue(forKey: key) }
        return removed
    }
}

// MARK: - 远控服务替身

final class FakeRemoteControlService: RemoteControlServiceProtocol {

    var submitQueue: [Result<RemoteControlHTTPEnvelope<RemoteOperationAcceptedDTO>, Error>] = []
    var queryQueue: [Result<RemoteControlHTTPEnvelope<RemoteOperationDTO>, Error>] = []

    private(set) var submitCalls: [(vin: String, request: RemoteOperationSubmitRequest, key: String)] = []
    private(set) var queryCalls: [String] = []

    func submitOperation(vin: String,
                         request: RemoteOperationSubmitRequest,
                         idempotencyKey: String,
                         completion: @escaping (Result<RemoteControlHTTPEnvelope<RemoteOperationAcceptedDTO>, Error>) -> Void) {
        submitCalls.append((vin, request, idempotencyKey))
        guard !submitQueue.isEmpty else {
            completion(.failure(NSError(domain: NSURLErrorDomain, code: NSURLErrorNotConnectedToInternet)))
            return
        }
        completion(submitQueue.removeFirst())
    }

    func queryOperation(operationId: String,
                        completion: @escaping (Result<RemoteControlHTTPEnvelope<RemoteOperationDTO>, Error>) -> Void) {
        queryCalls.append(operationId)
        guard !queryQueue.isEmpty else {
            completion(.failure(NSError(domain: NSURLErrorDomain, code: NSURLErrorTimedOut)))
            return
        }
        completion(queryQueue.removeFirst())
    }

    // MARK: 便捷构造

    static func accepted(_ payload: [String: Any]? = nil,
                         statusCode: Int = 202,
                         code: String = "000000",
                         headers: [String: String] = [:],
                         rawData: Data? = nil) -> RemoteControlHTTPEnvelope<RemoteOperationAcceptedDTO> {
        let body = payload ?? RemoteControlFixtures.acceptedPayload()
        let dto = try! RemoteControlFixtures.decode(RemoteOperationAcceptedDTO.self, body)
        return RemoteControlHTTPEnvelope(statusCode: statusCode,
                                         headers: headers,
                                         envelope: TspResponse(code: code, message: "ok", ts: 1, data: dto),
                                         rawData: rawData)
    }

    static func businessError(_ code: String,
                              statusCode: Int = 200,
                              headers: [String: String] = [:],
                              rawData: Data? = nil) -> RemoteControlHTTPEnvelope<RemoteOperationAcceptedDTO> {
        return RemoteControlHTTPEnvelope(statusCode: statusCode,
                                         headers: headers,
                                         envelope: TspResponse(code: code, message: "err", ts: 1, data: nil),
                                         rawData: rawData ?? RemoteControlFixtures.envelope(code: code))
    }

    static func operation(_ payload: [String: Any]? = nil,
                          statusCode: Int = 200) -> RemoteControlHTTPEnvelope<RemoteOperationDTO> {
        let body = payload ?? RemoteControlFixtures.operationPayload()
        let dto = try! RemoteControlFixtures.decode(RemoteOperationDTO.self, body)
        return RemoteControlHTTPEnvelope(statusCode: statusCode,
                                         headers: [:],
                                         envelope: TspResponse(code: "000000", message: "ok", ts: 1, data: dto),
                                         rawData: nil)
    }

    static func operationError(_ code: String) -> RemoteControlHTTPEnvelope<RemoteOperationDTO> {
        return RemoteControlHTTPEnvelope(statusCode: 200,
                                         headers: [:],
                                         envelope: TspResponse(code: code, message: "err", ts: 1, data: nil),
                                         rawData: nil)
    }
}

// MARK: - 快照服务替身

final class FakeSnapshotService: StatusSnapshotServiceProtocol {

    var snapshotQueue: [Result<RemoteControlHTTPEnvelope<VehicleStatusSnapshotDTO>, Error>] = []
    var refreshQueue: [Result<RemoteControlHTTPEnvelope<RemoteOperationAcceptedDTO>, Error>] = []

    private(set) var snapshotCalls: [String] = []
    private(set) var refreshCalls: [(vin: String, fields: [String]?, key: String)] = []

    func getSnapshot(vin: String,
                     completion: @escaping (Result<RemoteControlHTTPEnvelope<VehicleStatusSnapshotDTO>, Error>) -> Void) {
        snapshotCalls.append(vin)
        guard !snapshotQueue.isEmpty else {
            completion(.failure(NSError(domain: NSURLErrorDomain, code: NSURLErrorCannotConnectToHost)))
            return
        }
        completion(snapshotQueue.removeFirst())
    }

    func refreshSnapshot(vin: String,
                         requestedFields: [String]?,
                         idempotencyKey: String,
                         completion: @escaping (Result<RemoteControlHTTPEnvelope<RemoteOperationAcceptedDTO>, Error>) -> Void) {
        refreshCalls.append((vin, requestedFields, idempotencyKey))
        guard !refreshQueue.isEmpty else {
            completion(.failure(NSError(domain: NSURLErrorDomain, code: NSURLErrorNotConnectedToInternet)))
            return
        }
        completion(refreshQueue.removeFirst())
    }

    static func snapshot(_ payload: [String: Any]? = nil) -> Result<RemoteControlHTTPEnvelope<VehicleStatusSnapshotDTO>, Error> {
        let body = payload ?? RemoteControlFixtures.snapshotPayload()
        let dto = try! RemoteControlFixtures.decode(VehicleStatusSnapshotDTO.self, body)
        return .success(RemoteControlHTTPEnvelope(statusCode: 200,
                                                  headers: [:],
                                                  envelope: TspResponse(code: "000000", message: "ok", ts: 1, data: dto),
                                                  rawData: nil))
    }

    static func failure() -> Result<RemoteControlHTTPEnvelope<VehicleStatusSnapshotDTO>, Error> {
        return .failure(NSError(domain: NSURLErrorDomain, code: NSURLErrorTimedOut))
    }
}

// MARK: - 协调器装配

/// 协调器测试上下文（固定时钟 + 手动调度器 + 可控键工厂）
final class RemoteControlHarness {

    let remote = FakeRemoteControlService()
    let snapshotService = FakeSnapshotService()
    let store = InMemoryContextStore()
    let scheduler = ManualPollerScheduler()
    var now = Date(timeIntervalSince1970: 1_800_000_000)
    var keySeed = 0

    private(set) lazy var coordinator: RemoteOperationCoordinator = {
        RemoteOperationCoordinator(remoteService: remote,
                                   snapshotService: snapshotService,
                                   store: store,
                                   scheduler: scheduler,
                                   now: { self.now },
                                   makeIdempotencyKey: {
                                       self.keySeed += 1
                                       return String(format: "op%032x", self.keySeed)
                                   })
    }()

    /// 输出事件记录器
    final class OutputRecorder: RemoteOperationCoordinatorOutput {
        var operations: [OperationViewState?] = []
        var snapshots: [SnapshotViewState] = []
        var failures: [RemoteControlError] = []
        var busy: [(RemoteActionKind, Bool)] = []
        var rateLimited: [Date?] = []
        var toasts: [String] = []
        var exhausted: [Bool] = []
        var ackSlow = 0

        func coordinatorDidUpdateOperation(_ view: OperationViewState?) { operations.append(view) }
        func coordinatorDidUpdateSnapshot(_ view: SnapshotViewState) { snapshots.append(view) }
        func coordinatorDidFailSnapshot(_ messageKey: String) {}
        func coordinatorDidFail(_ error: RemoteControlError) { failures.append(error) }
        func coordinatorDidChangeBusy(_ kind: RemoteActionKind, isBusy: Bool) { busy.append((kind, isBusy)) }
        func coordinatorDidChangeRateLimit(_ until: Date?) { rateLimited.append(until) }
        func coordinatorDidShowToast(_ key: String) { toasts.append(key) }
        func coordinatorDidExhaustPolling(_ exhausted: Bool) { self.exhausted.append(exhausted) }
        func coordinatorDidNoticeAckSlow() { ackSlow += 1 }
    }

    let output = OutputRecorder()

    init() {
        coordinator.output = output
    }

    static let context = RemoteControlPageContext(accountId: "account-1",
                                                  vehicleId: "vehicle-1",
                                                  vin: "LSGJA52U1NH000001")

    func bindContext(_ context: RemoteControlPageContext = RemoteControlHarness.context) {
        coordinator.bind(context: context)
    }

    func advance(_ seconds: TimeInterval) {
        now = now.addingTimeInterval(seconds)
    }
}
