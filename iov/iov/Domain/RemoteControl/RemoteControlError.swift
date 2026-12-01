//
//  RemoteControlError.swift
//  iov
//
//  Created by CR IOS-APP-DSN-CR-014 on 2026/11/30.
//
//  远控错误分类模型（IOS-APP-DSN-CR-014 §9 / IOV-TSP-DSN-CR-023 §3.7）
//
//  纪律：
//  - 页面只消费分类结果与文案 key，**禁止**比较错误码字符串；
//  - 不得展示原始错误码 / `reasonCode` 原文 / 堆栈 / 完整响应；
//  - `701003`（限流）与 `401110`（幂等冲突）**不共用分支**。
//

import Foundation

/// 错误产生的层级（仅用于日志与断言，不影响文案）
enum RemoteControlErrorScope: String, Equatable {
    case request      // HTTP 200 + code ≠ 000000
    case result       // result.reasonCode
    case target       // result.targets[].reasonCode（只作用于该行）
    case field        // fields[].reasonCode
    case wake         // wake.reasonCode
    case dispatch     // dispatch.reason（VAGW DeliveryReason）
    case transport    // URLError / 解码失败
}

/// 远控错误分类（单一实现，请求级 / 结果级 / 目标级 / 字段级共用一张判定表）
enum RemoteControlError: Equatable {

    // MARK: 请求级（HTTP 200 + code ≠ 000000）

    /// 401201：操作不存在 / 不属本账号 / VIN 不匹配（防枚举，统一文案）
    case operationNotFound
    /// 401202：无 ACTIVE 车辆关系
    case vehicleNotAuthorized
    /// 401203：能力目录不支持（fail-closed）
    case capabilityUnsupported
    /// 401204：参数 / 目标 / 字段 / 结构非法
    case requestConflict
    /// 401205：同 VIN 存在进行中下发类操作（不排队、不合并、不重发）
    case inFlight(inFlightOperationId: String?)
    /// 401206：VAGW / DB / MQ 依赖不可用（fail-closed，不伪造受理）
    case dependencyUnavailable
    /// 401110：同键不同请求摘要（终止意图，不换键）
    case idempotencyConflict
    /// 401112：缺 Idempotency-Key / VIN 非法 / 可信上下文缺失
    case invalidRequest
    /// 701003：限流（60s 固定窗口），退避到期可同键重试
    case rateLimited(retryAfter: TimeInterval)
    /// 701304 / 701403 / SGW-401001：认证失效（交全局会话失效流程）
    case authentication
    /// SGW-403001：网关拒绝
    case forbidden
    /// 解码失败 / SGW-404001：响应异常（与 `.network` 文案严格区分）
    case invalidResponse
    /// 传输失败（URLError）
    case network

    // MARK: 结果级 / 目标级 / 字段级 reasonCode

    case vehicleSafetyRejected          // VEHICLE_SAFETY_REJECTED
    case vehicleParamInvalid            // VEHICLE_PARAM_INVALID
    case vehicleIdempotencyRejected     // VEHICLE_IDEMPOTENCY_REJECTED
    case capabilityMismatch             // CAPABILITY_MISMATCH
    case vehicleControllerSleeping      // VEHICLE_CONTROLLER_SLEEPING（retryable）
    case vehicleExecFailed              // VEHICLE_EXEC_FAILED
    case vehicleInternal                // VEHICLE_INTERNAL（含码表外车端码兜底）
    case vehicleBusy                    // VEHICLE_BUSY
    case resultUnknown                  // RESULT_UNKNOWN（车端显式 TIMED_OUT）
    case timeoutNoResult                // TIMEOUT_NO_RESULT（已下发但无任何结果）
    case wakeNotSupported               // WAKE_NOT_SUPPORTED
    case wakeRejected                   // WAKE_REJECTED
    case sessionNotRestored             // SESSION_NOT_RESTORED
    case operationExpired               // OPERATION_EXPIRED_BEFORE_DISPATCH / VEHICLE_OPERATION_EXPIRED
    case dispatchRejected               // DISPATCH_TECHNICAL_REJECTED
    /// DEPENDENCY_UNAVAILABLE / CAPABILITY_UNKNOWN（fail-closed）
    case dependencyReason(code: String)

    // MARK: 兜底

    /// 未登记受控码（不展示原始码，记脱敏日志）
    case other(code: String?)
}

// MARK: - 语义属性（唯一判定入口）

extension RemoteControlError {

    /// 用户可见文案 key（不得展示原始码）
    var messageKey: String {
        switch self {
        case .operationNotFound: return "remote_op_not_found"
        case .vehicleNotAuthorized: return "remote_op_need_binding"
        case .capabilityUnsupported: return "remote_op_capability_unsupported"
        case .requestConflict: return "remote_op_request_conflict"
        case .inFlight: return "remote_op_in_flight"
        case .dependencyUnavailable: return "remote_op_dependency_unavailable"
        case .idempotencyConflict: return "remote_op_idempotency_conflict"
        case .invalidRequest: return "remote_op_invalid_request"
        case .rateLimited: return "remote_op_rate_limited"
        case .authentication: return "remote_op_authentication_required"
        case .forbidden: return "remote_op_forbidden"
        case .invalidResponse: return "remote_op_invalid_response"
        case .network: return "remote_op_network"

        case .vehicleSafetyRejected: return "remote_reason_vehicle_safety_rejected"
        case .vehicleParamInvalid: return "remote_reason_vehicle_param_invalid"
        case .vehicleIdempotencyRejected: return "remote_reason_vehicle_idempotency_rejected"
        case .capabilityMismatch: return "remote_reason_capability_mismatch"
        case .vehicleControllerSleeping: return "remote_reason_vehicle_controller_sleeping"
        case .vehicleExecFailed: return "remote_reason_vehicle_exec_failed"
        case .vehicleInternal: return "remote_reason_vehicle_internal"
        case .vehicleBusy: return "remote_reason_vehicle_busy"
        case .resultUnknown: return "remote_op_result_unknown"
        case .timeoutNoResult: return "remote_op_result_unknown"
        case .wakeNotSupported, .wakeRejected, .sessionNotRestored: return "remote_op_vehicle_offline"
        case .operationExpired: return "remote_reason_operation_expired"
        case .dispatchRejected: return "remote_reason_dispatch_rejected"
        case .dependencyReason(let code):
            return code.uppercased() == "CAPABILITY_UNKNOWN"
                ? "remote_op_capability_unsupported"
                : "remote_op_dependency_unavailable"
        case .other: return "remote_reason_other"
        }
    }

    /// 是否允许**同键**自动重试（键不变、上下文不清、不新建意图）
    var allowsAutomaticRetry: Bool {
        switch self {
        case .dependencyUnavailable, .invalidResponse, .network: return true
        case .rateLimited: return true                 // 退避到期同键重试
        case .vehicleControllerSleeping: return true   // 退避 [5,15,30]，最多 3 次
        case .dependencyReason(let code): return code.uppercased() == "DEPENDENCY_UNAVAILABLE"
        default: return false
        }
    }

    /// 重试退避序列（nil = 用轮询序列 / 不适用）
    var retryBackoff: [TimeInterval]? {
        switch self {
        case .vehicleControllerSleeping: return [5, 15, 30]
        default: return nil
        }
    }

    /// 本次用户意图是否必须终止（不得换键重发）
    var isIntentTerminal: Bool {
        switch self {
        case .idempotencyConflict, .vehicleIdempotencyRejected: return true
        case .requestConflict, .invalidRequest, .capabilityUnsupported: return true
        case .vehicleSafetyRejected, .vehicleParamInvalid, .vehicleExecFailed,
             .vehicleInternal, .vehicleBusy, .dispatchRejected: return true
        case .operationExpired: return true
        case .other: return true
        default: return false
        }
    }

    /// 是否需要触发一次快照读取刷新 `capabilities`
    var requiresCapabilityRefresh: Bool {
        switch self {
        case .capabilityUnsupported, .capabilityMismatch: return true
        default: return false
        }
    }

    /// 是否引导「去绑车」入口（401202）
    var requiresBindingEntry: Bool {
        if case .vehicleNotAuthorized = self { return true }
        return false
    }

    /// 认证类错误：交全局会话失效流程，本层不再重试
    var isAuthenticationFailure: Bool {
        if case .authentication = self { return true }
        return false
    }

    /// 限流倒计时终点（其余返回 nil）
    func rateLimitedUntil(now: Date) -> Date? {
        guard case let .rateLimited(retryAfter) = self else { return nil }
        return now.addingTimeInterval(retryAfter)
    }

    /// 稳定标识（不得用于展示，仅用于断言与脱敏日志比对）
    var diagnosticCode: String {
        switch self {
        case .operationNotFound: return "401201"
        case .vehicleNotAuthorized: return "401202"
        case .capabilityUnsupported: return "401203"
        case .requestConflict: return "401204"
        case .inFlight: return "401205"
        case .dependencyUnavailable: return "401206"
        case .idempotencyConflict: return "401110"
        case .invalidRequest: return "401112"
        case .rateLimited: return "701003"
        case .authentication: return "701304"
        case .forbidden: return "SGW-403001"
        case .invalidResponse: return "SGW-404001"
        case .network: return "NETWORK"
        case .other(let code): return code ?? "-"
        default: return "REASON_INTERNAL"
        }
    }
}

// MARK: - 文案纪律（§9.4）

/// 文案策略：所有「无原始码 / 区分 network 与 invalidResponse / 不写执行失败」的硬约束集中于此
enum RemoteControlCopyPolicy {

    /// `.resultUnknown` / `.timeoutNoResult` 不得写成「执行失败」
    static let unknownResultKey = "remote_op_result_unknown"
    /// App 停止轮询 ≠ 云端超时：未取到终态时用「结果确认中」
    static let pollingExhaustedKey = "remote_op_polling_exhausted"
    /// 只有 `state == TIMED_OUT` 才允许展示「执行超时」
    static let timedOutKey = "remote_op_state_timed_out"

    /// 应用层禁止展示的原始码形态（用于源码级断言与运行时兜底）
    static func looksLikeRawCode(_ text: String) -> Bool {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return false }
        if trimmed.range(of: "^[0-9]{6}$", options: .regularExpression) != nil { return true }
        if trimmed.hasPrefix("SGW-") { return true }
        if trimmed.range(of: "^[A-Z][A-Z0-9_]{2,}$", options: .regularExpression) != nil { return true }
        return false
    }
}
