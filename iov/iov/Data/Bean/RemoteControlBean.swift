//
//  RemoteControlBean.swift
//  iov
//
//  Created by CR IOS-APP-DSN-CR-014 on 2026/11/30.
//
//  远程车辆操作 DTO（IOS-APP-DSN-CR-014 v0.6 / IOV-TSP-DSN-CR-023 §3.2 §3.3 §3.4 一对一）
//
//  纪律（§3.5）：
//  1. 所有契约枚举按受控字符串解析，未识别值一律 `unknown(raw:)` / `.unknownRaw(...)`，
//     禁止落默认值、相邻枚举或数字内码；
//  2. 解码不得因可选字段缺失 / 类型为 null / 数组为空而抛错；整包解码失败才归 `.invalidResponse`；
//  3. 禁止自创字段：createdAt / updatedAt / deadlineAt / 顶层单值 targetKey / timeline 数组 /
//     code+message 组成的「结果码」/ wake{at,wakeId,result} / dispatch.rejectReason / 快照顶层 collectedAt。
//

import Foundation

// MARK: - 九态操作状态（§3.2）

/// 契约 9 个状态值 + 未知兜底。
///
/// **未知不得猜测为成功**：`unknown(raw:)` 也是终态（停止轮询），但没有任何成功语义。
enum RemoteOperationState: Equatable {
    case created              // CREATED
    case waitingConnection    // WAITING_CONNECTION
    case dispatched           // DISPATCHED
    case acknowledged         // ACKNOWLEDGED
    case executing            // EXECUTING
    case succeeded            // SUCCEEDED
    case partial              // PARTIAL
    case failed               // FAILED
    case timedOut             // TIMED_OUT
    case unknown(raw: String)

    static let unknownPlaceholder = "-"

    /// 受控字符串 → 状态；缺失 / 空串 / 未登记值一律 `unknown(raw:)`
    static func parse(_ raw: String?) -> RemoteOperationState {
        guard let text = raw?.trimmingCharacters(in: .whitespacesAndNewlines), !text.isEmpty else {
            return .unknown(raw: unknownPlaceholder)
        }
        switch text.uppercased() {
        case "CREATED": return .created
        case "WAITING_CONNECTION": return .waitingConnection
        case "DISPATCHED": return .dispatched
        case "ACKNOWLEDGED": return .acknowledged
        case "EXECUTING": return .executing
        case "SUCCEEDED": return .succeeded
        case "PARTIAL": return .partial
        case "FAILED": return .failed
        case "TIMED_OUT": return .timedOut
        default: return .unknown(raw: text)
        }
    }

    /// 契约字面量（未知值返回原始值，便于排障日志脱敏后比对）
    var rawValue: String {
        switch self {
        case .created: return "CREATED"
        case .waitingConnection: return "WAITING_CONNECTION"
        case .dispatched: return "DISPATCHED"
        case .acknowledged: return "ACKNOWLEDGED"
        case .executing: return "EXECUTING"
        case .succeeded: return "SUCCEEDED"
        case .partial: return "PARTIAL"
        case .failed: return "FAILED"
        case .timedOut: return "TIMED_OUT"
        case let .unknown(raw): return raw
        }
    }

    /// 终态：命中即停止轮询（含未知值，未知同样不允许继续猜）
    var isTerminal: Bool {
        switch self {
        case .succeeded, .partial, .failed, .timedOut, .unknown: return true
        case .created, .waitingConnection, .dispatched, .acknowledged, .executing: return false
        }
    }

    /// 唯一的成功语义：只有 `SUCCEEDED`（INV-014-5）
    var isSuccess: Bool { self == .succeeded }

    /// 中间态（不得使用成功色调 / 成功提示音）
    var isIntermediate: Bool { !isTerminal }

    /// 已下发但结果未知（文案不得写成「执行失败」）
    var isResultUnknown: Bool {
        if case .unknown = self { return true }
        return self == .timedOut
    }
}

// MARK: - 操作类型（契约 8 值）

enum RemoteOperationType: String, Codable, CaseIterable {
    case stateRefresh = "STATE_REFRESH"
    case findVehicle = "FIND_VEHICLE"
    case lock = "LOCK"
    case unlock = "UNLOCK"
    case windowOpen = "WINDOW_OPEN"
    case windowClose = "WINDOW_CLOSE"
    case climateOn = "CLIMATE_ON"
    case climateOff = "CLIMATE_OFF"

    /// 是否为车窗类（`targets` 必填、轮询追加 30s）
    var isWindowOperation: Bool {
        self == .windowOpen || self == .windowClose
    }

    /// 车窗类对应的目标 `action` 值
    var windowAction: String? {
        switch self {
        case .windowOpen: return "OPEN"
        case .windowClose: return "CLOSE"
        default: return nil
        }
    }

    /// 是否属于「下发类」操作（与 `STATE_REFRESH` 互斥，见 023 §3.8）
    var isDispatchOperation: Bool { self != .stateRefresh }
}

// MARK: - 提交体（023 §3.2）

/// 目标：`positionPercent` 平铺在 target 上，不嵌 `parameters`
struct TargetVo: Codable, Equatable {
    var targetKey: String          // WINDOW:FRONT_LEFT / FRONT_RIGHT / REAR_LEFT / REAR_RIGHT / ALL
    var action: String?            // OPEN / CLOSE
    var positionPercent: Int?      // 0...100；仅 WINDOW_OPEN 有效（缺省 100）

    enum CodingKeys: String, CodingKey {
        case targetKey, action, positionPercent
    }

    init(targetKey: String, action: String? = nil, positionPercent: Int? = nil) {
        self.targetKey = targetKey
        self.action = action
        self.positionPercent = positionPercent
    }
}

/// 操作级参数（顶层 `parameters`，仅承载契约参数字典内的键）
struct RemoteOperationParametersDTO: Codable, Equatable {
    var mode: String?                 // FIND_VEHICLE: LIGHT_ONLY / HORN_ONLY / LIGHT_AND_HORN
    var durationSeconds: Int?         // FIND_VEHICLE: 1...30
    var targetTempCelsius: Double?    // CLIMATE_ON: 16.0...30.0，步长 0.5
    var zone: String?                 // CLIMATE_ON: DRIVER/PASSENGER/ALL；CLIMATE_OFF: ALL
    var durationMinutes: Int?         // CLIMATE_ON: 1...30

    enum CodingKeys: String, CodingKey {
        case mode, durationSeconds, targetTempCelsius, zone, durationMinutes
    }

    init(mode: String? = nil,
         durationSeconds: Int? = nil,
         targetTempCelsius: Double? = nil,
         zone: String? = nil,
         durationMinutes: Int? = nil) {
        self.mode = mode
        self.durationSeconds = durationSeconds
        self.targetTempCelsius = targetTempCelsius
        self.zone = zone
        self.durationMinutes = durationMinutes
    }

    /// 是否为空（无任何键）
    var isEmpty: Bool {
        mode == nil && durationSeconds == nil && targetTempCelsius == nil
            && zone == nil && durationMinutes == nil
    }

    /// 已设置的键名集合（供校验器比对允许键，禁止静默丢弃）
    var presentKeys: Set<String> {
        var keys: Set<String> = []
        if mode != nil { keys.insert("mode") }
        if durationSeconds != nil { keys.insert("durationSeconds") }
        if targetTempCelsius != nil { keys.insert("targetTempCelsius") }
        if zone != nil { keys.insert("zone") }
        if durationMinutes != nil { keys.insert("durationMinutes") }
        return keys
    }
}

/// 提交请求体（`POST /operations`；`POST .../status/refresh` 复用同一 `operationType=B` 形态）
struct RemoteOperationSubmitRequest: Codable {
    var vin: String
    var operationType: String
    var targets: [TargetVo]?
    var requestedFields: [String]?
    var parameters: RemoteOperationParametersDTO?
    var clientOccurredAt: Int64?      // epoch 毫秒；仅审计，不参与幂等摘要

    enum CodingKeys: String, CodingKey {
        case vin, operationType, targets, requestedFields, parameters, clientOccurredAt
    }

    init(vin: String,
         operationType: String,
         targets: [TargetVo]? = nil,
         requestedFields: [String]? = nil,
         parameters: RemoteOperationParametersDTO? = nil,
         clientOccurredAt: Int64? = nil) {
        self.vin = vin
        self.operationType = operationType
        self.targets = targets
        self.requestedFields = requestedFields
        self.parameters = parameters
        self.clientOccurredAt = clientOccurredAt
    }

    /// 显式编码：nil 键不落盘（契约要求非车窗类必须缺省 targets），
    /// `clientOccurredAt` 按 023 §3.2 输出 ISO-8601 字符串。
    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(vin, forKey: .vin)
        try container.encode(operationType, forKey: .operationType)
        try container.encodeIfPresent(targets, forKey: .targets)
        try container.encodeIfPresent(requestedFields, forKey: .requestedFields)
        try container.encodeIfPresent(parameters, forKey: .parameters)
        if let clientOccurredAt {
            try container.encode(RemoteControlISO8601.string(fromEpochMilliseconds: clientOccurredAt),
                                 forKey: .clientOccurredAt)
        }
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        vin = try container.decode(String.self, forKey: .vin)
        operationType = try container.decode(String.self, forKey: .operationType)
        targets = try container.decodeIfPresent([TargetVo].self, forKey: .targets)
        requestedFields = try container.decodeIfPresent([String].self, forKey: .requestedFields)
        parameters = try container.decodeIfPresent(RemoteOperationParametersDTO.self, forKey: .parameters)
        clientOccurredAt = RemoteControlISO8601.epochMilliseconds(from: try container.decodeIfPresent(String.self, forKey: .clientOccurredAt))
    }
}

/// 202 data（`POST /operations` 与 `POST status/refresh` 共用）
struct RemoteOperationAcceptedDTO: Codable {
    var operationId: String
    var vin: String?
    var operationType: String?
    var state: String?             // 新受理 CREATED；幂等回放返回当前状态
    var accepted: Bool?            // 恒 true，语义 = 已受理（不是「已执行」）
    var idempotentReplay: Bool?    // true = 回放，未新建、未下发
    var acceptedAt: Int64?
    var expiresAt: Int64?          // 上下文 TTL = expiresAt + 24h
    var links: RemoteOperationLinksDTO?

    enum CodingKeys: String, CodingKey {
        case operationId, vin, operationType, state, accepted, idempotentReplay, acceptedAt, expiresAt, links
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        operationId = try container.decode(String.self, forKey: .operationId)
        vin = try container.decodeIfPresent(String.self, forKey: .vin)
        operationType = try container.decodeIfPresent(String.self, forKey: .operationType)
        state = try container.decodeIfPresent(String.self, forKey: .state)
        accepted = try container.decodeIfPresent(Bool.self, forKey: .accepted)
        idempotentReplay = try container.decodeIfPresent(Bool.self, forKey: .idempotentReplay)
        acceptedAt = RemoteControlISO8601.epochMilliseconds(from: container, key: .acceptedAt)
        expiresAt = RemoteControlISO8601.epochMilliseconds(from: container, key: .expiresAt)
        links = try container.decodeIfPresent(RemoteOperationLinksDTO.self, forKey: .links)
    }

    init(operationId: String,
         vin: String? = nil,
         operationType: String? = nil,
         state: String? = nil,
         accepted: Bool? = nil,
         idempotentReplay: Bool? = nil,
         acceptedAt: Int64? = nil,
         expiresAt: Int64? = nil,
         links: RemoteOperationLinksDTO? = nil) {
        self.operationId = operationId
        self.vin = vin
        self.operationType = operationType
        self.state = state
        self.accepted = accepted
        self.idempotentReplay = idempotentReplay
        self.acceptedAt = acceptedAt
        self.expiresAt = expiresAt
        self.links = links
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(operationId, forKey: .operationId)
        try container.encodeIfPresent(vin, forKey: .vin)
        try container.encodeIfPresent(operationType, forKey: .operationType)
        try container.encodeIfPresent(state, forKey: .state)
        try container.encodeIfPresent(accepted, forKey: .accepted)
        try container.encodeIfPresent(idempotentReplay, forKey: .idempotentReplay)
        if let acceptedAt {
            try container.encode(RemoteControlISO8601.string(fromEpochMilliseconds: acceptedAt), forKey: .acceptedAt)
        }
        if let expiresAt {
            try container.encode(RemoteControlISO8601.string(fromEpochMilliseconds: expiresAt), forKey: .expiresAt)
        }
        try container.encodeIfPresent(links, forKey: .links)
    }
}

struct RemoteOperationLinksDTO: Codable, Equatable {
    var `self`: String?

    enum CodingKeys: String, CodingKey {
        case `self` = "self"
    }
}

// MARK: - 操作查询 DTO（023 §3.3）

/// 时间线：**对象**形态，不是数组
struct RemoteOperationTimelineDTO: Codable, Equatable {
    var dispatchedAt: Int64?
    var acknowledgedAt: Int64?
    var executingAt: Int64?
    var finishedAt: Int64?
    var timedOutAt: Int64?

    enum CodingKeys: String, CodingKey {
        case dispatchedAt, acknowledgedAt, executingAt, finishedAt, timedOutAt
    }

    init(dispatchedAt: Int64? = nil,
         acknowledgedAt: Int64? = nil,
         executingAt: Int64? = nil,
         finishedAt: Int64? = nil,
         timedOutAt: Int64? = nil) {
        self.dispatchedAt = dispatchedAt
        self.acknowledgedAt = acknowledgedAt
        self.executingAt = executingAt
        self.finishedAt = finishedAt
        self.timedOutAt = timedOutAt
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        dispatchedAt = RemoteControlISO8601.epochMilliseconds(from: container, key: .dispatchedAt)
        acknowledgedAt = RemoteControlISO8601.epochMilliseconds(from: container, key: .acknowledgedAt)
        executingAt = RemoteControlISO8601.epochMilliseconds(from: container, key: .executingAt)
        finishedAt = RemoteControlISO8601.epochMilliseconds(from: container, key: .finishedAt)
        timedOutAt = RemoteControlISO8601.epochMilliseconds(from: container, key: .timedOutAt)
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encodeTimestamp(dispatchedAt, forKey: .dispatchedAt)
        try container.encodeTimestamp(acknowledgedAt, forKey: .acknowledgedAt)
        try container.encodeTimestamp(executingAt, forKey: .executingAt)
        try container.encodeTimestamp(finishedAt, forKey: .finishedAt)
        try container.encodeTimestamp(timedOutAt, forKey: .timedOutAt)
    }
}

/// 下发信息（`reason` = VAGW `DeliveryReason` 原值，旧名 `rejectReason` 已废弃）
struct RemoteDispatchInfoDTO: Codable, Equatable {
    var technicalStatus: String?     // ACCEPTED / REJECTED / OFFLINE / UNKNOWN
    var gatewayTraceId: String?      // 仅排障，脱敏日志输出
    var dispatchedAt: Int64?
    var reason: String?              // 如 VEHICLE_OFFLINE

    enum CodingKeys: String, CodingKey {
        case technicalStatus, gatewayTraceId, dispatchedAt, reason
    }

    init(technicalStatus: String? = nil,
         gatewayTraceId: String? = nil,
         dispatchedAt: Int64? = nil,
         reason: String? = nil) {
        self.technicalStatus = technicalStatus
        self.gatewayTraceId = gatewayTraceId
        self.dispatchedAt = dispatchedAt
        self.reason = reason
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        technicalStatus = try container.decodeIfPresent(String.self, forKey: .technicalStatus)
        gatewayTraceId = try container.decodeIfPresent(String.self, forKey: .gatewayTraceId)
        dispatchedAt = RemoteControlISO8601.epochMilliseconds(from: container, key: .dispatchedAt)
        reason = try container.decodeIfPresent(String.self, forKey: .reason)
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encodeIfPresent(technicalStatus, forKey: .technicalStatus)
        try container.encodeIfPresent(gatewayTraceId, forKey: .gatewayTraceId)
        try container.encodeTimestamp(dispatchedAt, forKey: .dispatchedAt)
        try container.encodeIfPresent(reason, forKey: .reason)
    }
}

/// 唤醒信息（七字段）
struct RemoteWakeInfoDTO: Codable, Equatable {
    var requested: Bool?
    var state: String?               // NOT_REQUIRED / REQUESTED / ACCEPTED / REJECTED / TIMED_OUT / SESSION_RESTORED
    var requestedAt: Int64?
    var acceptedAt: Int64?
    var sessionRestoredAt: Int64?
    var timeoutAt: Int64?
    var reasonCode: String?          // WAKE_NOT_SUPPORTED / WAKE_REJECTED / SESSION_NOT_RESTORED

    enum CodingKeys: String, CodingKey {
        case requested, state, requestedAt, acceptedAt, sessionRestoredAt, timeoutAt, reasonCode
    }

    init(requested: Bool? = nil,
         state: String? = nil,
         requestedAt: Int64? = nil,
         acceptedAt: Int64? = nil,
         sessionRestoredAt: Int64? = nil,
         timeoutAt: Int64? = nil,
         reasonCode: String? = nil) {
        self.requested = requested
        self.state = state
        self.requestedAt = requestedAt
        self.acceptedAt = acceptedAt
        self.sessionRestoredAt = sessionRestoredAt
        self.timeoutAt = timeoutAt
        self.reasonCode = reasonCode
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        requested = try container.decodeIfPresent(Bool.self, forKey: .requested)
        state = try container.decodeIfPresent(String.self, forKey: .state)
        requestedAt = RemoteControlISO8601.epochMilliseconds(from: container, key: .requestedAt)
        acceptedAt = RemoteControlISO8601.epochMilliseconds(from: container, key: .acceptedAt)
        sessionRestoredAt = RemoteControlISO8601.epochMilliseconds(from: container, key: .sessionRestoredAt)
        timeoutAt = RemoteControlISO8601.epochMilliseconds(from: container, key: .timeoutAt)
        reasonCode = try container.decodeIfPresent(String.self, forKey: .reasonCode)
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encodeIfPresent(requested, forKey: .requested)
        try container.encodeIfPresent(state, forKey: .state)
        try container.encodeTimestamp(requestedAt, forKey: .requestedAt)
        try container.encodeTimestamp(acceptedAt, forKey: .acceptedAt)
        try container.encodeTimestamp(sessionRestoredAt, forKey: .sessionRestoredAt)
        try container.encodeTimestamp(timeoutAt, forKey: .timeoutAt)
        try container.encodeIfPresent(reasonCode, forKey: .reasonCode)
    }

    /// `SESSION_RESTORED` 才是会话已恢复；`ACCEPTED` 不等于会话恢复（§4.5）
    var isSessionRestored: Bool {
        state?.uppercased() == "SESSION_RESTORED"
    }
}

/// 目标级结果（`PARTIAL` 逐目标展示的事实来源）
struct RemoteOperationTargetResultDTO: Codable, Equatable {
    var targetKey: String?
    var state: String?               // SUCCEEDED / FAILED / UNKNOWN / PENDING
    var reasonCode: String?          // 目标级受控原因码

    enum CodingKeys: String, CodingKey {
        case targetKey, state, reasonCode
    }

    init(targetKey: String? = nil, state: String? = nil, reasonCode: String? = nil) {
        self.targetKey = targetKey
        self.state = state
        self.reasonCode = reasonCode
    }
}

/// 结果（七字段）：**不用于判定终态**，`state` 是终态唯一权威
struct RemoteOperationResultDTO: Codable, Equatable {
    var outcome: String?             // SUCCEEDED / PARTIAL / FAILED（非终态为 nil）
    var reasonCode: String?
    var vehicleResultAt: Int64?
    var vehicleStateConfirmed: Bool?
    var targets: [RemoteOperationTargetResultDTO]?
    var fields: [VehicleSnapshotFieldDTO]?
    var missingFields: [String]?

    enum CodingKeys: String, CodingKey {
        case outcome, reasonCode, vehicleResultAt, vehicleStateConfirmed, targets, fields, missingFields
    }

    init(outcome: String? = nil,
         reasonCode: String? = nil,
         vehicleResultAt: Int64? = nil,
         vehicleStateConfirmed: Bool? = nil,
         targets: [RemoteOperationTargetResultDTO]? = nil,
         fields: [VehicleSnapshotFieldDTO]? = nil,
         missingFields: [String]? = nil) {
        self.outcome = outcome
        self.reasonCode = reasonCode
        self.vehicleResultAt = vehicleResultAt
        self.vehicleStateConfirmed = vehicleStateConfirmed
        self.targets = targets
        self.fields = fields
        self.missingFields = missingFields
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        outcome = try container.decodeIfPresent(String.self, forKey: .outcome)
        reasonCode = try container.decodeIfPresent(String.self, forKey: .reasonCode)
        vehicleResultAt = RemoteControlISO8601.epochMilliseconds(from: container, key: .vehicleResultAt)
        vehicleStateConfirmed = try container.decodeIfPresent(Bool.self, forKey: .vehicleStateConfirmed)
        targets = try container.decodeIfPresent([RemoteOperationTargetResultDTO].self, forKey: .targets)
        fields = try container.decodeIfPresent([VehicleSnapshotFieldDTO].self, forKey: .fields)
        missingFields = try container.decodeIfPresent([String].self, forKey: .missingFields)
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encodeIfPresent(outcome, forKey: .outcome)
        try container.encodeIfPresent(reasonCode, forKey: .reasonCode)
        try container.encodeTimestamp(vehicleResultAt, forKey: .vehicleResultAt)
        try container.encodeIfPresent(vehicleStateConfirmed, forKey: .vehicleStateConfirmed)
        try container.encodeIfPresent(targets, forKey: .targets)
        try container.encodeIfPresent(fields, forKey: .fields)
        try container.encodeIfPresent(missingFields, forKey: .missingFields)
    }
}

/// 迟到结果（三字段）：只写自身，绝不回填 `result`、绝不改写 `state`
struct RemoteLateResultDTO: Codable, Equatable {
    var outcome: String?
    var vehicleResultAt: Int64?
    var recordedAt: Int64?

    enum CodingKeys: String, CodingKey {
        case outcome, vehicleResultAt, recordedAt
    }

    init(outcome: String? = nil, vehicleResultAt: Int64? = nil, recordedAt: Int64? = nil) {
        self.outcome = outcome
        self.vehicleResultAt = vehicleResultAt
        self.recordedAt = recordedAt
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        outcome = try container.decodeIfPresent(String.self, forKey: .outcome)
        vehicleResultAt = RemoteControlISO8601.epochMilliseconds(from: container, key: .vehicleResultAt)
        recordedAt = RemoteControlISO8601.epochMilliseconds(from: container, key: .recordedAt)
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encodeIfPresent(outcome, forKey: .outcome)
        try container.encodeTimestamp(vehicleResultAt, forKey: .vehicleResultAt)
        try container.encodeTimestamp(recordedAt, forKey: .recordedAt)
    }
}

/// 操作查询对象（`GET /operations/{operationId}`，唯一终态事实来源）
struct RemoteOperationDTO: Codable {
    var operationId: String
    var vin: String?
    var operationType: String?
    var state: String?
    var stateChangedAt: Int64?
    var acceptedAt: Int64?
    var expiresAt: Int64?
    var timeline: RemoteOperationTimelineDTO?
    var dispatch: RemoteDispatchInfoDTO?
    var wake: RemoteWakeInfoDTO?
    var result: RemoteOperationResultDTO?
    var lateResult: RemoteLateResultDTO?
    var lastUpdatedAt: Int64?

    enum CodingKeys: String, CodingKey {
        case operationId, vin, operationType, state, stateChangedAt, acceptedAt, expiresAt
        case timeline, dispatch, wake, result, lateResult, lastUpdatedAt
    }

    init(operationId: String,
         vin: String? = nil,
         operationType: String? = nil,
         state: String? = nil,
         stateChangedAt: Int64? = nil,
         acceptedAt: Int64? = nil,
         expiresAt: Int64? = nil,
         timeline: RemoteOperationTimelineDTO? = nil,
         dispatch: RemoteDispatchInfoDTO? = nil,
         wake: RemoteWakeInfoDTO? = nil,
         result: RemoteOperationResultDTO? = nil,
         lateResult: RemoteLateResultDTO? = nil,
         lastUpdatedAt: Int64? = nil) {
        self.operationId = operationId
        self.vin = vin
        self.operationType = operationType
        self.state = state
        self.stateChangedAt = stateChangedAt
        self.acceptedAt = acceptedAt
        self.expiresAt = expiresAt
        self.timeline = timeline
        self.dispatch = dispatch
        self.wake = wake
        self.result = result
        self.lateResult = lateResult
        self.lastUpdatedAt = lastUpdatedAt
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        operationId = try container.decode(String.self, forKey: .operationId)
        vin = try container.decodeIfPresent(String.self, forKey: .vin)
        operationType = try container.decodeIfPresent(String.self, forKey: .operationType)
        state = try container.decodeIfPresent(String.self, forKey: .state)
        stateChangedAt = RemoteControlISO8601.epochMilliseconds(from: container, key: .stateChangedAt)
        acceptedAt = RemoteControlISO8601.epochMilliseconds(from: container, key: .acceptedAt)
        expiresAt = RemoteControlISO8601.epochMilliseconds(from: container, key: .expiresAt)
        timeline = try container.decodeIfPresent(RemoteOperationTimelineDTO.self, forKey: .timeline)
        dispatch = try container.decodeIfPresent(RemoteDispatchInfoDTO.self, forKey: .dispatch)
        wake = try container.decodeIfPresent(RemoteWakeInfoDTO.self, forKey: .wake)
        result = try container.decodeIfPresent(RemoteOperationResultDTO.self, forKey: .result)
        lateResult = try container.decodeIfPresent(RemoteLateResultDTO.self, forKey: .lateResult)
        lastUpdatedAt = RemoteControlISO8601.epochMilliseconds(from: container, key: .lastUpdatedAt)
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(operationId, forKey: .operationId)
        try container.encodeIfPresent(vin, forKey: .vin)
        try container.encodeIfPresent(operationType, forKey: .operationType)
        try container.encodeIfPresent(state, forKey: .state)
        try container.encodeTimestamp(stateChangedAt, forKey: .stateChangedAt)
        try container.encodeTimestamp(acceptedAt, forKey: .acceptedAt)
        try container.encodeTimestamp(expiresAt, forKey: .expiresAt)
        try container.encodeIfPresent(timeline, forKey: .timeline)
        try container.encodeIfPresent(dispatch, forKey: .dispatch)
        try container.encodeIfPresent(wake, forKey: .wake)
        try container.encodeIfPresent(result, forKey: .result)
        try container.encodeIfPresent(lateResult, forKey: .lateResult)
        try container.encodeTimestamp(lastUpdatedAt, forKey: .lastUpdatedAt)
    }

    /// 解析后的九态（未知值保留原值）
    var parsedState: RemoteOperationState { RemoteOperationState.parse(state) }
}

// MARK: - 快照质量（两套独立命名空间，§10）

/// 字段级 5 值（STALE 由云端派生）
enum FieldQuality: Equatable {
    case valid, stale, invalid, unsupported, unknown
    case unknownRaw(String)

    static func parse(_ raw: String?) -> FieldQuality {
        guard let text = raw?.trimmingCharacters(in: .whitespacesAndNewlines), !text.isEmpty else {
            return .unknown
        }
        switch text.uppercased() {
        case "VALID": return .valid
        case "STALE": return .stale
        case "INVALID": return .invalid
        case "UNSUPPORTED": return .unsupported
        case "UNKNOWN": return .unknown
        default: return .unknownRaw(text)
        }
    }

    /// 该值能否作为「有效值」展示（只有 VALID）
    var isUsableValue: Bool { self == .valid }

    /// 该值能否展示（VALID 与 STALE：STALE 可展示旧值，但必须标注已过期）
    var isDisplayableValue: Bool { self == .valid || self == .stale }

    /// 字段质量文案 key（独立命名空间 `remote_field_quality_*`）
    var localizationKey: String {
        switch self {
        case .valid: return "remote_field_quality_valid"
        case .stale: return "remote_field_quality_stale"
        case .invalid: return "remote_field_quality_invalid"
        case .unsupported: return "remote_field_quality_unsupported"
        case .unknown, .unknownRaw: return "remote_field_quality_unknown"
        }
    }
}

/// 顶层整体质量 4 值（命名空间 `remote_snapshot_overall_*`）
enum OverallQuality: Equatable {
    case fresh, partial, stale, unknown
    case unknownRaw(String)

    static func parse(_ raw: String?) -> OverallQuality {
        guard let text = raw?.trimmingCharacters(in: .whitespacesAndNewlines), !text.isEmpty else {
            return .unknown
        }
        switch text.uppercased() {
        case "FRESH": return .fresh
        case "PARTIAL": return .partial
        case "STALE": return .stale
        case "UNKNOWN": return .unknown
        default: return .unknownRaw(text)   // 含非法输入 "INVALID"（不得落到字段级 key）
        }
    }

    /// 顶层质量文案 key（不得复用 / 交叉回退字段级 key）
    var localizationKey: String {
        switch self {
        case .fresh: return "remote_snapshot_overall_fresh"
        case .partial: return "remote_snapshot_overall_partial"
        case .stale: return "remote_snapshot_overall_stale"
        case .unknown, .unknownRaw: return "remote_snapshot_overall_unknown"
        }
    }
}

// MARK: - 快照 DTO（023 §3.4）

struct VehicleSnapshotCapabilitiesDTO: Codable {
    var version: String?
    var supportedOperations: [String]?
    var supportedFields: [String]?
    var unsupportedFields: [String]?      // 车型存在但本车不支持

    enum CodingKeys: String, CodingKey {
        case version, supportedOperations, supportedFields, unsupportedFields
    }

    init(version: String? = nil,
         supportedOperations: [String]? = nil,
         supportedFields: [String]? = nil,
         unsupportedFields: [String]? = nil) {
        self.version = version
        self.supportedOperations = supportedOperations
        self.supportedFields = supportedFields
        self.unsupportedFields = unsupportedFields
    }
}

struct VehicleSnapshotFieldDTO: Codable, Equatable {
    var fieldCode: String
    var value: AnyCodable?          // 无有效值必须为 null
    var valueType: String?          // ENUM / INT / DECIMAL / BOOLEAN / STRING
    var unit: String?               // PERCENT / CELSIUS / null
    var quality: String?            // VALID / STALE / INVALID / UNSUPPORTED / UNKNOWN
    var source: String?             // VEHICLE_REPORT / REFRESH_RESULT / null
    var collectedAt: Int64?
    var receivedAt: Int64?          // 云端接收时刻，不是采集时间；不得用于新鲜度
    var expiresAt: Int64?
    var reasonCode: String?         // NOT_YET_REPORTED / STALE_BEYOND_TTL / ...

    enum CodingKeys: String, CodingKey {
        case fieldCode, value, valueType, unit, quality, source
        case collectedAt, receivedAt, expiresAt, reasonCode
    }

    init(fieldCode: String,
         value: AnyCodable? = nil,
         valueType: String? = nil,
         unit: String? = nil,
         quality: String? = nil,
         source: String? = nil,
         collectedAt: Int64? = nil,
         receivedAt: Int64? = nil,
         expiresAt: Int64? = nil,
         reasonCode: String? = nil) {
        self.fieldCode = fieldCode
        self.value = value
        self.valueType = valueType
        self.unit = unit
        self.quality = quality
        self.source = source
        self.collectedAt = collectedAt
        self.receivedAt = receivedAt
        self.expiresAt = expiresAt
        self.reasonCode = reasonCode
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        fieldCode = try container.decode(String.self, forKey: .fieldCode)
        value = try? container.decodeIfPresent(AnyCodable.self, forKey: .value)
        valueType = try? container.decodeIfPresent(String.self, forKey: .valueType)
        unit = try? container.decodeIfPresent(String.self, forKey: .unit)
        quality = try? container.decodeIfPresent(String.self, forKey: .quality)
        source = try? container.decodeIfPresent(String.self, forKey: .source)
        collectedAt = RemoteControlISO8601.epochMilliseconds(from: container, key: .collectedAt)
        receivedAt = RemoteControlISO8601.epochMilliseconds(from: container, key: .receivedAt)
        expiresAt = RemoteControlISO8601.epochMilliseconds(from: container, key: .expiresAt)
        reasonCode = try? container.decodeIfPresent(String.self, forKey: .reasonCode)
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(fieldCode, forKey: .fieldCode)
        try container.encodeIfPresent(value, forKey: .value)
        try container.encodeIfPresent(valueType, forKey: .valueType)
        try container.encodeIfPresent(unit, forKey: .unit)
        try container.encodeIfPresent(quality, forKey: .quality)
        try container.encodeIfPresent(source, forKey: .source)
        try container.encodeTimestamp(collectedAt, forKey: .collectedAt)
        try container.encodeTimestamp(receivedAt, forKey: .receivedAt)
        try container.encodeTimestamp(expiresAt, forKey: .expiresAt)
        try container.encodeIfPresent(reasonCode, forKey: .reasonCode)
    }

    /// 解析后的字段质量
    var parsedQuality: FieldQuality { FieldQuality.parse(quality) }

    /// 契约无「顶层 collectedAt」以外的时间语义：展示新鲜度只用 collectedAt
    var collectedDate: Date? {
        collectedAt.map { Date(timeIntervalSince1970: TimeInterval($0) / 1000) }
    }

    var expiresDate: Date? {
        expiresAt.map { Date(timeIntervalSince1970: TimeInterval($0) / 1000) }
    }

    /// `AnyCodable` 不自带 `Equatable`：这里给出确定性的值比较（不改变解码语义）
    static func == (lhs: VehicleSnapshotFieldDTO, rhs: VehicleSnapshotFieldDTO) -> Bool {
        return lhs.fieldCode == rhs.fieldCode
            && lhs.valueType == rhs.valueType
            && lhs.unit == rhs.unit
            && lhs.quality == rhs.quality
            && lhs.source == rhs.source
            && lhs.collectedAt == rhs.collectedAt
            && lhs.receivedAt == rhs.receivedAt
            && lhs.expiresAt == rhs.expiresAt
            && lhs.reasonCode == rhs.reasonCode
            && AnyCodableValueComparator.equals(lhs.value, rhs.value)
    }
}

/// `AnyCodable` 的值比较工具（仅用于 DTO 等值判断）
enum AnyCodableValueComparator {
    static func equals(_ lhs: AnyCodable?, _ rhs: AnyCodable?) -> Bool {
        switch (lhs?.value, rhs?.value) {
        case (nil, nil): return true
        case let (left as String, right as String): return left == right
        case let (left as Bool, right as Bool): return left == right
        case let (left as Int, right as Int): return left == right
        case let (left as Double, right as Double): return left == right
        case let (left as Int, right as Double): return Double(left) == right
        case let (left as Double, right as Int): return left == Double(right)
        default: return false
        }
    }
}

struct VehicleStatusSnapshotDTO: Codable {
    var vin: String?
    var snapshotAt: Int64?            // 全部字段 collectedAt 最大值；无字段时 nil
    var oldestCollectedAt: Int64?     // 最旧字段有多旧
    var overallQuality: String?       // FRESH / PARTIAL / STALE / UNKNOWN
    var isRealtime: Bool?             // 契约恒 false；缺失按非实时处理
    var snapshotVersion: String?      // v-<snapshotAt>-<hash>，用于去重渲染
    var capabilities: VehicleSnapshotCapabilitiesDTO?
    var fields: [VehicleSnapshotFieldDTO]?

    enum CodingKeys: String, CodingKey {
        case vin, snapshotAt, oldestCollectedAt, overallQuality, isRealtime, snapshotVersion
        case capabilities, fields
    }

    init(vin: String? = nil,
         snapshotAt: Int64? = nil,
         oldestCollectedAt: Int64? = nil,
         overallQuality: String? = nil,
         isRealtime: Bool? = nil,
         snapshotVersion: String? = nil,
         capabilities: VehicleSnapshotCapabilitiesDTO? = nil,
         fields: [VehicleSnapshotFieldDTO]? = nil) {
        self.vin = vin
        self.snapshotAt = snapshotAt
        self.oldestCollectedAt = oldestCollectedAt
        self.overallQuality = overallQuality
        self.isRealtime = isRealtime
        self.snapshotVersion = snapshotVersion
        self.capabilities = capabilities
        self.fields = fields
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        vin = try container.decodeIfPresent(String.self, forKey: .vin)
        snapshotAt = RemoteControlISO8601.epochMilliseconds(from: container, key: .snapshotAt)
        oldestCollectedAt = RemoteControlISO8601.epochMilliseconds(from: container, key: .oldestCollectedAt)
        overallQuality = try container.decodeIfPresent(String.self, forKey: .overallQuality)
        isRealtime = try container.decodeIfPresent(Bool.self, forKey: .isRealtime)
        snapshotVersion = try container.decodeIfPresent(String.self, forKey: .snapshotVersion)
        capabilities = try container.decodeIfPresent(VehicleSnapshotCapabilitiesDTO.self, forKey: .capabilities)
        fields = try container.decodeIfPresent([VehicleSnapshotFieldDTO].self, forKey: .fields)
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encodeIfPresent(vin, forKey: .vin)
        try container.encodeTimestamp(snapshotAt, forKey: .snapshotAt)
        try container.encodeTimestamp(oldestCollectedAt, forKey: .oldestCollectedAt)
        try container.encodeIfPresent(overallQuality, forKey: .overallQuality)
        try container.encodeIfPresent(isRealtime, forKey: .isRealtime)
        try container.encodeIfPresent(snapshotVersion, forKey: .snapshotVersion)
        try container.encodeIfPresent(capabilities, forKey: .capabilities)
        try container.encodeIfPresent(fields, forKey: .fields)
    }

    var parsedOverallQuality: OverallQuality { OverallQuality.parse(overallQuality) }

    var snapshotDate: Date? {
        snapshotAt.map { Date(timeIntervalSince1970: TimeInterval($0) / 1000) }
    }

    var oldestCollectedDate: Date? {
        oldestCollectedAt.map { Date(timeIntervalSince1970: TimeInterval($0) / 1000) }
    }

    /// 契约恒 false；缺失按非实时处理（不得声称实时）
    var isRealtimeOrUnknown: Bool { isRealtime ?? false }
}

// MARK: - 时间编码/解码工具（唯一入口，复用 TspManager 时间解析）

/// 远控 DTO 的时间统一走毫秒 epoch（内部）+ ISO-8601（线上）。
/// 解析失败即 nil，**不得**退化为「此刻」或业务结论。
enum RemoteControlISO8601 {

    static func epochMilliseconds<K: CodingKey>(from container: KeyedDecodingContainer<K>, key: K) -> Int64? {
        // 兼容：ISO-8601 字符串 / 数字时间戳 / 数字字符串
        if let number = try? container.decodeIfPresent(Int64.self, forKey: key) {
            return number
        }
        if let text = try? container.decodeIfPresent(String.self, forKey: key) {
            return epochMilliseconds(from: text)
        }
        return nil
    }

    static func epochMilliseconds(from text: String?) -> Int64? {
        guard let text, !text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return nil }
        guard let date = TspManager.parseTimestamp(from: text) else { return nil }
        return Int64(date.timeIntervalSince1970 * 1000)
    }

    static func string(fromEpochMilliseconds value: Int64) -> String {
        formatter.string(from: Date(timeIntervalSince1970: TimeInterval(value) / 1000))
    }

    static func string(from date: Date) -> String {
        formatter.string(from: date)
    }

    /// ISO-8601 带毫秒与 `Z`（023 §6.4：时间字段一律 ISO-8601 带 Z）
    private static let formatter: ISO8601DateFormatter = {
        let formatter = ISO8601DateFormatter()
        formatter.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        formatter.timeZone = TimeZone(secondsFromGMT: 0)
        return formatter
    }()
}

private extension KeyedEncodingContainer {
    mutating func encodeTimestamp(_ value: Int64?, forKey key: Key) throws {
        guard let value else { return }
        try encode(RemoteControlISO8601.string(fromEpochMilliseconds: value), forKey: key)
    }
}

// MARK: - 错误附加信息（023 §3.7：401205 的 `data.inFlightOperationId`）
//
// 业务拒绝时 `data` 形态与成功响应不同，因此不塞进主 DTO，而是用独立探针从原始 body 读取，
// 避免为了一个错误字段改写 202 受理体（保持 §3.2「一对一」）。

struct RemoteErrorDetailDTO: Codable {
    var inFlightOperationId: String?
}

enum RemoteErrorDetailProbe {

    static func inFlightOperationId(from data: Data?) -> String? {
        guard let data, !data.isEmpty else { return nil }
        guard let detail = try? TspManager.makeDecoder().decode(
            TspResponse<RemoteErrorDetailDTO>.self, from: data) else { return nil }
        guard let value = detail.data?.inFlightOperationId, !value.isEmpty else { return nil }
        return value
    }
}
