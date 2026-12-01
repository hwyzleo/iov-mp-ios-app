//
//  RemoteControlErrorClassifier.swift
//  iov
//
//  Created by CR IOS-APP-DSN-CR-014 on 2026/11/30.
//
//  错误分类**唯一入口**（IOS-APP-DSN-CR-014 §9 / D-014-11）。
//  请求级 `envelope.code` 与结果级 `reasonCode` 两个入口方法共用同一张判定表。
//

import Foundation

// MARK: - 限流退避（§9.1 `.rateLimited`）

/// 701003 限流：读 `Retry-After`（秒，≥1），缺失 / 非法 / ≤0 按 30s 兜底。
/// 客户端**不本地维护配额计数**（只消费服务端 701003，避免双口径）。
enum RateLimitPolicy {

    static let fallbackSeconds: TimeInterval = 30

    /// 解析 `Retry-After` 头（秒数形态；HTTP-date 形态不猜，按兜底处理）
    static func retryAfter(from headerValue: String?) -> TimeInterval {
        guard let raw = headerValue?.trimmingCharacters(in: .whitespacesAndNewlines), !raw.isEmpty else {
            return fallbackSeconds
        }
        guard let seconds = Double(raw), seconds.isFinite, seconds > 0 else {
            return fallbackSeconds
        }
        return seconds
    }

    static func limitedUntil(now: Date, headerValue: String?) -> Date {
        return now.addingTimeInterval(retryAfter(from: headerValue))
    }
}

// MARK: - 分类器

enum RemoteControlErrorClassifier {

    // MARK: 请求级（先判 HTTP，再判包络码）

    /// - Parameters:
    ///   - envelopeCode: `TspResponse.code`；nil 表示包络无法解析
    ///   - retryAfter: 响应头 `Retry-After` 原值
    ///   - inFlightOperationId: 401205 的 `data.inFlightOperationId`
    static func classify(envelopeCode: String?,
                         retryAfter: String? = nil,
                         inFlightOperationId: String? = nil) -> RemoteControlError {
        guard let code = envelopeCode?.trimmingCharacters(in: .whitespacesAndNewlines), !code.isEmpty else {
            return .invalidResponse
        }
        switch code.uppercased() {
        case "401201": return .operationNotFound
        case "401202": return .vehicleNotAuthorized
        case "401203": return .capabilityUnsupported
        case "401204": return .requestConflict
        case "401205": return .inFlight(inFlightOperationId: inFlightOperationId)
        case "401206": return .dependencyUnavailable
        case "401110": return .idempotencyConflict
        case "401112": return .invalidRequest
        case "701003": return .rateLimited(retryAfter: RateLimitPolicy.retryAfter(from: retryAfter))
        case "701304", "701403", "SGW-401001": return .authentication
        case "SGW-403001": return .forbidden
        case "SGW-404001": return .invalidResponse
        default: return .other(code: code)
        }
    }

    /// 传输层错误：`URLError` → `.network`；其余（含解码失败）→ `.invalidResponse`
    static func classify(transportError: Error) -> RemoteControlError {
        let nsError = transportError as NSError
        if nsError.domain == NSURLErrorDomain {
            return .network
        }
        return .invalidResponse
    }

    // MARK: 结果级 / 目标级 / 字段级（同一张表）

    static func classify(reasonCode: String?, scope: RemoteControlErrorScope = .result) -> RemoteControlError {
        if scope == .field {
            return classify(fieldReasonCode: reasonCode)
        }
        guard let code = reasonCode?.trimmingCharacters(in: .whitespacesAndNewlines), !code.isEmpty else {
            return .other(code: nil)
        }
        switch code.uppercased() {
        case "VEHICLE_SAFETY_REJECTED": return .vehicleSafetyRejected
        case "VEHICLE_PARAM_INVALID": return .vehicleParamInvalid
        case "VEHICLE_IDEMPOTENCY_REJECTED": return .vehicleIdempotencyRejected
        case "CAPABILITY_MISMATCH": return .capabilityMismatch
        case "VEHICLE_CONTROLLER_SLEEPING": return .vehicleControllerSleeping
        case "VEHICLE_EXEC_FAILED": return .vehicleExecFailed
        case "VEHICLE_INTERNAL": return .vehicleInternal
        case "VEHICLE_BUSY": return .vehicleBusy
        case "RESULT_UNKNOWN": return .resultUnknown
        case "TIMEOUT_NO_RESULT": return .timeoutNoResult
        case "TIMEOUT_UNKNOWN": return .timeoutNoResult
        case "WAKE_NOT_SUPPORTED": return .wakeNotSupported
        case "WAKE_REJECTED": return .wakeRejected
        case "SESSION_NOT_RESTORED": return .sessionNotRestored
        // 023 v0.6 字面量为 `OPERATION_EXPIRED_BEFORE_DISPATCH`；`VEHICLE_OPERATION_EXPIRED`
        // 同归本分类，唯一字面量待云端确认（T-014-3 / T-014-1）。
        case "OPERATION_EXPIRED_BEFORE_DISPATCH", "VEHICLE_OPERATION_EXPIRED": return .operationExpired
        case "DISPATCH_TECHNICAL_REJECTED": return .dispatchRejected
        case "DEPENDENCY_UNAVAILABLE", "CAPABILITY_UNKNOWN": return .dependencyReason(code: code.uppercased())
        // 请求级码出现在结果级时按同一张表归类（不新增第二张表）
        case "401201": return .operationNotFound
        case "401202": return .vehicleNotAuthorized
        case "401203": return .capabilityUnsupported
        case "401204": return .requestConflict
        case "401206": return .dependencyUnavailable
        case "401110": return .idempotencyConflict
        case "401112": return .invalidRequest
        case "701003": return .rateLimited(retryAfter: RateLimitPolicy.fallbackSeconds)
        case "701304", "701403", "SGW-401001": return .authentication
        case "SGW-403001": return .forbidden
        case "SGW-404001": return .invalidResponse
        default: return .other(code: code)
        }
    }

    /// 字段级 `reasonCode`（§9.3）：只作补充说明，**不得**覆盖字段 `quality`
    static func classify(fieldReasonCode: String?) -> RemoteControlError {
        _ = fieldReasonCode   // 字段级码统一由 `SnapshotFieldPresenter.reasonKey` 映射
        return .other(code: fieldReasonCode)
    }

    /// 下发失败原因（`dispatch.reason` = VAGW `DeliveryReason` 原值，023 §3.3 唯一字段名）
    static func classify(dispatchReason: String?) -> RemoteControlError {
        guard let raw = dispatchReason?.trimmingCharacters(in: .whitespacesAndNewlines), !raw.isEmpty else {
            return .other(code: nil)
        }
        switch raw.uppercased() {
        case "VEHICLE_OFFLINE": return .wakeRejected
        case "DISPATCH_TECHNICAL_REJECTED": return .dispatchRejected
        case "DEPENDENCY_UNAVAILABLE": return .dependencyReason(code: raw.uppercased())
        default: return .other(code: raw)
        }
    }
}

// MARK: - 请求级判定辅助

extension RemoteControlError {

    /// `HTTP 200 + code ≠ 000000` 时，按分类结果决定后续动作（集中在这里，页面不判码）
    enum FollowUp: Equatable {
        case presentMessage            // 仅提示
        case presentWithBindingEntry   // 提示 + 「去绑车」
        case presentWithOperationLookup(operationId: String)  // 401205：转查在飞操作
        case presentAndDisableEntry    // 401203：本次会话该入口不可用 + 刷新 capabilities
        case retryWithSameKey          // 401206 / 701003 / network / invalidResponse
        case terminateIntent           // 401110 等：终止本次意图，不换键
        case handOffToSessionExpiry    // 认证失效
    }

    var followUp: FollowUp {
        switch self {
        case .inFlight(let id):
            guard let id, !id.isEmpty else { return .presentMessage }
            return .presentWithOperationLookup(operationId: id)
        case .capabilityUnsupported:
            return .presentAndDisableEntry
        case .vehicleNotAuthorized:
            return .presentWithBindingEntry
        case .idempotencyConflict, .requestConflict, .invalidRequest:
            return .terminateIntent
        case .authentication:
            return .handOffToSessionExpiry
        case .dependencyUnavailable, .rateLimited, .network, .invalidResponse:
            return .retryWithSameKey
        case .dependencyReason(let code):
            return code == "DEPENDENCY_UNAVAILABLE" ? .retryWithSameKey : .presentMessage
        default:
            return .presentMessage
        }
    }
}
