//
//  RemoteOperationRecoveryPolicy.swift
//  iov
//
//  Created by CR IOS-APP-DSN-CR-014 on 2026/11/30.
//
//  恢复策略（IOS-APP-DSN-CR-014 §5.2 / D-014-4）
//
//  三条分支必须可枚举、可断言（含「零重放」分支）：
//  1. 有 operationId → `.query`（GET，不重放）
//  2. 无号有键且距提交 < 恢复窗口 → `.replay`（同键同体重放 POST）
//  3. 两者皆无 / 超窗口 / 归属不符 → `.stop`（**零请求**）
//
//  **铁律**：App 停止轮询 ≠ 云端超时；未取到终态时界面为「结果未知」，不得展示「执行超时」。
//

import Foundation

// MARK: - 本地操作上下文（Realm 记录的结构投影，仅 Data 层持久化）

struct RemoteOperationContext: Equatable {
    var operationId: String?
    var idempotencyKey: String?
    var operationType: String
    var targetKeys: [String]
    /// 仅归属校验用；展示与日志一律脱敏
    var vin: String?
    /// accountId 的 SHA-256 截断哈希（不含明文账号）
    var accountOwner: String?
    var submittedAt: Date
    /// 服务端返回的 `expiresAt`（上下文 TTL = expiresAt + 24h）
    var expiresAt: Date?
    var lastKnownState: String?
    var lastUpdatedAt: Date?

    /// 是否已命中终态（终态即删上下文）
    var isTerminal: Bool {
        RemoteOperationState.parse(lastKnownState).isTerminal
    }
}

// MARK: - 决策

enum RemoteRecoveryDecision: Equatable {
    /// 按 operationId 查原操作（唯一终态事实来源）
    case query(operationId: String)
    /// 无 operationId：用原幂等键重放（服务端幂等语义保证不重复下发）
    case replay(idempotencyKey: String)
    /// 零请求
    case stop(StopReason)

    enum StopReason: String, Equatable {
        /// 既无 operationId 也无幂等键
        case noRecoveryCredential
        /// 账号 / 车辆归属不符（不查询、不提示）
        case contextMismatch
        /// 超出上下文 TTL（`expiresAt + 24h`）
        case expired
        /// 无 `operationId` 且已超出同键重放窗口
        case replayWindowClosed
    }
}

enum RemoteOperationRecoveryPolicy {

    /// 无 `operationId` 时的同键重放窗口（初值 10 分钟，Q-014-6）
    static let replayWindow: TimeInterval = 10 * 60

    /// 上下文 TTL 后缀：与云端幂等保留期 `operation.ttl + PT24H` 一致
    static let contextTTLAfterExpiry: TimeInterval = 24 * 60 * 60

    /// 上下文是否已过期（`expiresAt + 24h`；`expiresAt` 缺失则永不因 TTL 过期）
    static func isExpired(context: RemoteOperationContext, now: Date) -> Bool {
        guard let expiresAt = context.expiresAt else { return false }
        return now.timeIntervalSince(expiresAt) > contextTTLAfterExpiry
    }

    /// 恢复决策（纯函数）
    /// - Parameters:
    ///   - accountOwner: 当前登录账号的归属哈希；与上下文不一致即丢弃
    static func decide(context: RemoteOperationContext,
                       now: Date,
                       accountOwner: String? = nil) -> RemoteRecoveryDecision {

        if let expectedOwner = context.accountOwner,
           let currentOwner = accountOwner,
           expectedOwner != currentOwner {
            return .stop(.contextMismatch)
        }

        if isExpired(context: context, now: now) {
            return .stop(.expired)
        }

        if let operationId = context.operationId, !operationId.isEmpty {
            // 有号就查询：终态且仍在窗口内的上下文也允许幂等 GET（手动刷新 / 进 App 刷新）
            return .query(operationId: operationId)
        }

        guard let key = context.idempotencyKey, !key.isEmpty else {
            return .stop(.noRecoveryCredential)
        }

        let elapsed = now.timeIntervalSince(context.submittedAt)
        guard elapsed >= 0, elapsed < replayWindow else {
            return .stop(.replayWindowClosed)
        }
        return .replay(idempotencyKey: key)
    }
}
