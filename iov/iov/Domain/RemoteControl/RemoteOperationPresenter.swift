//
//  RemoteOperationPresenter.swift
//  iov
//
//  Created by CR IOS-APP-DSN-CR-014 on 2026/11/30.
//
//  九态渲染映射（IOS-APP-DSN-CR-014 §4.2 / D-014-6）——**唯一实现**。
//
//  硬性约束（INV-014-5）：
//  - 中间态一律 `isTerminal == false`、不得使用成功色调与成功提示音；
//  - 只有 `state == SUCCEEDED` 走 `remote_op_toast_succeeded`；
//  - `state` 是终态唯一权威：`result.outcome` / `dispatch.technicalStatus` / `wake.state`
//    均不得提升或替代 `state`（023 §3.6「三条正交事实」）。
//

import Foundation

// MARK: - 视图态

/// 色调（语义色，与配色规范 §远程操作一致）
enum RemoteOperationTone: String, Equatable {
    case neutral    // 中间态 / 未知
    case success    // 仅 SUCCEEDED
    case warning    // PARTIAL / TIMED_OUT
    case failure    // FAILED
}

/// 单个目标的视图态（`PARTIAL` 逐行展示）
struct TargetResultViewState: Equatable, Identifiable {
    var id: String
    var targetKey: String
    /// 有本地化映射时为 key；无映射为 nil（显示原值，不做猜测性翻译）
    var titleKey: String?
    var state: String?
    var stateKey: String
    var reasonKey: String?
    var isSuccess: Bool
}

/// 操作区视图态
struct OperationViewState: Equatable {
    var operationId: String
    var operationType: RemoteOperationType?
    var rawOperationType: String?
    var state: RemoteOperationState
    var headlineKey: String
    var detailKey: String?
    var tone: RemoteOperationTone
    var isTerminal: Bool
    /// 是否仍可继续轮询（中间态 + 非 unknown）
    var allowsPolling: Bool
    /// 终态后是否允许「刷新结果」
    var allowsRefresh: Bool
    /// 是否允许「重试」（新意图新键）
    var allowsRetry: Bool

    var targetResults: [TargetResultViewState]
    var targetKeys: [String]
    var missingFieldKeys: [String]

    var hasLateResult: Bool
    var lateResult: LateResultViewState?

    var vehicleStateConfirmed: Bool
    /// `vehicleStateConfirmed == false` → 追加提示并触发一次快照读取
    var needsSnapshotRefresh: Bool
    /// 30s 未确认收到，仅追加提示（不判失败、不落终态）
    var ackSlow: Bool
    var wakeNoteKey: String?
    var dispatchNoteKey: String?
    var outcomeNoteKey: String?
    var reasonNoteKey: String?
    var lastUpdatedAt: Date?

    /// 只有 SUCCEEDED 才有成功提示 key
    var toastKey: String? { state.isSuccess ? "remote_op_toast_succeeded" : nil }
}

/// 迟到结果视图态（只作附注，绝不改写 `state` / `result` / `snapshot`）
struct LateResultViewState: Equatable {
    var noteKey: String = "remote_op_late_result_note"
    var outcomeKey: String?
    var vehicleResultAt: Date?
    var recordedAt: Date?

    var localizedKeyPrefix: String { "remote_op_late_result_note" }
}

// MARK: - Presenter

enum RemoteOperationPresenter {

    // MARK: 状态 → 文案 / 色调 / 动作（§4.2 表）

    static func headlineKey(for state: RemoteOperationState) -> String {
        switch state {
        case .created: return "remote_op_state_created"
        case .waitingConnection: return "remote_op_state_waiting_connection"
        case .dispatched: return "remote_op_state_dispatched"
        case .acknowledged: return "remote_op_state_acknowledged"
        case .executing: return "remote_op_state_executing"
        case .succeeded: return "remote_op_state_succeeded"
        case .partial: return "remote_op_state_partial"
        case .failed: return "remote_op_state_failed"
        case .timedOut: return "remote_op_state_timed_out"
        case .unknown: return "remote_op_state_unknown"
        }
    }

    /// 中间态一律 neutral；只有 SUCCEEDED 是 success
    static func tone(for state: RemoteOperationState) -> RemoteOperationTone {
        switch state {
        case .succeeded: return .success
        case .partial, .timedOut: return .warning
        case .failed: return .failure
        case .created, .waitingConnection, .dispatched, .acknowledged, .executing, .unknown:
            return .neutral
        }
    }

    // MARK: 构造

    static func make(operation: RemoteOperationDTO,
                     ackSlow: Bool = false,
                     now: Date = Date()) -> OperationViewState {
        return make(operationId: operation.operationId,
                    operationTypeRaw: operation.operationType,
                    state: operation.parsedState,
                    result: operation.result,
                    lateResult: operation.lateResult,
                    dispatch: operation.dispatch,
                    wake: operation.wake,
                    ackSlow: ackSlow,
                    lastUpdatedAt: operation.lastUpdatedAt.map { Date(timeIntervalSince1970: TimeInterval($0) / 1000) },
                    now: now)
    }

    static func make(operationId: String,
                     operationTypeRaw: String?,
                     state: RemoteOperationState,
                     result: RemoteOperationResultDTO? = nil,
                     lateResult: RemoteLateResultDTO? = nil,
                     dispatch: RemoteDispatchInfoDTO? = nil,
                     wake: RemoteWakeInfoDTO? = nil,
                     ackSlow: Bool = false,
                     lastUpdatedAt: Date? = nil,
                     now: Date = Date()) -> OperationViewState {

        let type = operationTypeRaw.flatMap { RemoteOperationType(rawValue: $0.uppercased()) }
        let tone = tone(for: state)

        var detailKey: String?
        // TIMED_OUT 必须区分「确认未下发」与「结果已下发但未知」
        if state == .timedOut {
            detailKey = timedOutDetailKey(dispatch: dispatch, wake: wake)
        }

        let targetResults = targetViewStates(result?.targets)
        let missingFieldKeys = (result?.missingFields ?? []).map {
            SnapshotFieldPresenter.titleKey(for: $0) ?? $0
        }

        let late = lateResult.map { dto -> LateResultViewState in
            LateResultViewState(
                outcomeKey: outcomeLocalizationKey(dto.outcome),
                vehicleResultAt: dto.vehicleResultAt.map { Date(timeIntervalSince1970: TimeInterval($0) / 1000) },
                recordedAt: dto.recordedAt.map { Date(timeIntervalSince1970: TimeInterval($0) / 1000) }
            )
        }

        // 结果细节：outcome 只作细节展示，未识别不渲染结论；绝不覆盖 state
        var outcomeNoteKey: String?
        if state.isTerminal, let outcome = result?.outcome, !outcome.isEmpty,
           let key = outcomeLocalizationKey(outcome) {
            outcomeNoteKey = key
        }

        let wakeNote = wakeNoteKey(wake)
        let dispatchNote = dispatchNoteKey(dispatch)
        let reasonNote = resultReasonKey(result?.reasonCode)

        let vehicleStateConfirmed = result?.vehicleStateConfirmed ?? false

        return OperationViewState(
            operationId: operationId,
            operationType: type,
            rawOperationType: operationTypeRaw,
            state: state,
            headlineKey: headlineKey(for: state),
            detailKey: detailKey,
            tone: tone,
            isTerminal: state.isTerminal,
            allowsPolling: !state.isTerminal,
            allowsRefresh: state.isTerminal,
            allowsRetry: state == .partial || state == .failed || state == .timedOut,
            targetResults: targetResults,
            targetKeys: targetResults.map(\.targetKey),
            missingFieldKeys: missingFieldKeys,
            hasLateResult: late != nil,
            lateResult: late,
            vehicleStateConfirmed: vehicleStateConfirmed,
            needsSnapshotRefresh: state.isTerminal && !vehicleStateConfirmed,
            ackSlow: ackSlow && !state.isTerminal,
            wakeNoteKey: wakeNote,
            dispatchNoteKey: dispatchNote,
            outcomeNoteKey: outcomeNoteKey,
            reasonNoteKey: reasonNote,
            lastUpdatedAt: lastUpdatedAt
        )
    }

    // MARK: 逐目标（§4.3）

    /// `targets` 非空时必须逐行展示，不得汇总成单一结论；
    /// 未识别 `state` → 该行「未知」，不影响其它行。
    static func targetViewStates(_ targets: [RemoteOperationTargetResultDTO]?) -> [TargetResultViewState] {
        guard let targets, !targets.isEmpty else { return [] }
        return targets.enumerated().map { index, target in
            let key = target.targetKey ?? ""
            let stateRaw = target.state?.trimmingCharacters(in: .whitespacesAndNewlines)
            let normalized = stateRaw?.uppercased()
            let stateKey: String
            switch normalized {
            case "SUCCEEDED": stateKey = "remote_target_state_succeeded"
            case "FAILED": stateKey = "remote_target_state_failed"
            case "PENDING": stateKey = "remote_target_state_pending"
            default: stateKey = "remote_target_state_unknown"
            }
            var reasonKey: String?
            if let reasonCode = target.reasonCode, !reasonCode.isEmpty {
                // 目标级原因只作用于该行；未登记 → 通用文案（不展示原始码）
                reasonKey = RemoteControlErrorClassifier.classify(reasonCode: reasonCode, scope: .target).messageKey
            }
            return TargetResultViewState(
                id: "\(key)#\(index)",
                targetKey: key,
                titleKey: RemoteControlTargetCatalog.titleKeys[key],
                state: stateRaw,
                stateKey: stateKey,
                reasonKey: reasonKey,
                isSuccess: normalized == "SUCCEEDED"
            )
        }
    }

    // MARK: 事实附注（§4.5 使用边界）

    /// `TIMED_OUT` 细分：确认未下发 vs 已下发但结果未知
    static func timedOutDetailKey(dispatch: RemoteDispatchInfoDTO?, wake: RemoteWakeInfoDTO?) -> String {
        let wakeCode = wake?.reasonCode?.uppercased() ?? ""
        let wakeState = wake?.state?.uppercased() ?? ""
        if ["WAKE_NOT_SUPPORTED", "WAKE_REJECTED", "SESSION_NOT_RESTORED"].contains(wakeCode)
            || ["REJECTED", "TIMED_OUT"].contains(wakeState) {
            return "remote_op_timed_out_not_dispatched"
        }
        let dispatchStatus = dispatch?.technicalStatus?.uppercased() ?? ""
        if dispatchStatus == "REJECTED" || dispatchStatus == "OFFLINE" {
            return "remote_op_timed_out_not_dispatched"
        }
        return "remote_op_timed_out_unknown"
    }

    static func wakeNoteKey(_ wake: RemoteWakeInfoDTO?) -> String? {
        guard let wake else { return nil }
        let state = wake.state?.uppercased() ?? ""
        if state == "REJECTED" || state == "TIMED_OUT" {
            // ACK 不等于会话恢复：只有 SESSION_RESTORED 才算
            return "remote_op_wake_failed"
        }
        if let reasonCode = wake.reasonCode?.uppercased(), !reasonCode.isEmpty,
           ["WAKE_NOT_SUPPORTED", "WAKE_REJECTED", "SESSION_NOT_RESTORED"].contains(reasonCode) {
            return "remote_op_wake_failed"
        }
        return nil
    }

    static func dispatchNoteKey(_ dispatch: RemoteDispatchInfoDTO?) -> String? {
        guard let dispatch else { return nil }
        switch dispatch.technicalStatus?.uppercased() {
        case "REJECTED": return "remote_op_dispatch_rejected"
        case "OFFLINE": return "remote_op_dispatch_offline"
        default: return nil
        }
    }

    static func resultReasonKey(_ reasonCode: String?) -> String? {
        guard let reasonCode, !reasonCode.isEmpty else { return nil }
        let error = RemoteControlErrorClassifier.classify(reasonCode: reasonCode, scope: .result)
        // 未登记码 → 通用文案（不展示原始码）
        return error.messageKey
    }

    /// `outcome` 三值（+ null）：未识别不渲染结论
    static func outcomeLocalizationKey(_ outcome: String?) -> String? {
        switch outcome?.uppercased() {
        case "SUCCEEDED": return "remote_outcome_succeeded"
        case "PARTIAL": return "remote_outcome_partial"
        case "FAILED": return "remote_outcome_failed"
        default: return nil
        }
    }

    /// `acknowledgedAt == nil` 且 `state ∈ {DISPATCHED, WAITING_CONNECTION}` 超过 30s → 提示 key
    static func shouldShowAckSlow(state: RemoteOperationState,
                                  timeline: RemoteOperationTimelineDTO?,
                                  now: Date) -> Bool {
        guard state == .dispatched || state == .waitingConnection else { return false }
        if timeline?.acknowledgedAt != nil { return false }
        let reference = timeline?.dispatchedAt ?? timeline?.acknowledgedAt
        guard let reference else { return false }
        let dispatchedAt = Date(timeIntervalSince1970: TimeInterval(reference) / 1000)
        return now.timeIntervalSince(dispatchedAt) > 30
    }
}
