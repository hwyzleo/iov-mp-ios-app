//
//  RemoteOperationContextStore.swift
//  iov
//
//  Created by CR IOS-APP-DSN-CR-014 on 2026/11/30.
//
//  未终态操作上下文持久化（IOS-APP-DSN-CR-014 §3.6 / D-014-10）
//
//  纪律：
//  - 只存 `operationId` / 幂等键 / 操作类型 / `targetKeys` / `vin`（仅归属校验）/
//    账号哈希 / 时间；不含位置、不含明文账号、不含联系方式；
//  - TTL = `expiresAt + 24h`（与云端幂等保留期一致），启动时读一次；
//  - 账号归属不符即删（不查询、不提示）；
//  - 不做 iCloud 同步（独立 Realm 文件，未开启同步语义）。
//

import Foundation
import CryptoKit
import RealmSwift

/// Realm 记录：未终态远控操作上下文
final class PendingRemoteOperation: Object {

    /// 存储主键：有 `operationId` 用 operationId，否则用 `op:<幂等键>`
    @Persisted(primaryKey: true) var storageKey: String = ""
    @Persisted var operationId: String?
    @Persisted var idempotencyKey: String?
    @Persisted var operationType: String = ""
    @Persisted var targetKeys: List<String>
    /// 仅归属校验用（展示 / 日志一律脱敏）
    @Persisted var vin: String?
    /// accountId 的 SHA-256 截断哈希（不含明文账号）
    @Persisted var accountOwner: String?
    @Persisted var submittedAt: Date = Date()
    @Persisted var expiresAt: Date?
    @Persisted var lastKnownState: String = ""
    @Persisted var lastUpdatedAt: Date?
}

extension RemoteOperationContext {

    /// 存储主键：`operationId` 优先；无号时按幂等键占位（响应丢失场景仍可恢复）
    var storageKey: String {
        if let operationId, !operationId.isEmpty { return operationId }
        if let idempotencyKey, !idempotencyKey.isEmpty { return "op:" + idempotencyKey }
        return "unknown"
    }
}

/// 账号归属哈希（SHA-256 截断，避免落库明文 accountId）
enum RemoteAccountOwnerHasher {

    /// 截断长度：够用于归属比对，且不可逆推原始 accountId
    static let truncatedLength = 32

    static func hash(accountId: String?) -> String? {
        guard let accountId, !accountId.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            return nil
        }
        let digest = SHA256.hash(data: Data(accountId.utf8))
        let hex = digest.map { String(format: "%02x", $0) }.joined()
        return String(hex.prefix(truncatedLength))
    }
}

/// `RemoteOperationContextStoring` 的 Realm 实现
final class RemoteOperationContextStore: RemoteOperationContextStoring {

    private let manager: RealmManager

    init(manager: RealmManager = RealmManager.remoteControl) {
        self.manager = manager
    }

    private var realm: Realm { manager.realm }

    func loadAll() -> [RemoteOperationContext] {
        realm.objects(PendingRemoteOperation.self).map { po in
            RemoteOperationContext(operationId: po.operationId,
                                   idempotencyKey: po.idempotencyKey,
                                   operationType: po.operationType,
                                   targetKeys: Array(po.targetKeys),
                                   vin: po.vin,
                                   accountOwner: po.accountOwner,
                                   submittedAt: po.submittedAt,
                                   expiresAt: po.expiresAt,
                                   lastKnownState: po.lastKnownState,
                                   lastUpdatedAt: po.lastUpdatedAt)
        }
    }

    func upsert(_ context: RemoteOperationContext) {
        do {
            try realm.write {
                let po = realm.object(ofType: PendingRemoteOperation.self, forPrimaryKey: context.storageKey)
                    ?? PendingRemoteOperation()
                po.storageKey = context.storageKey
                po.operationId = context.operationId
                po.idempotencyKey = context.idempotencyKey
                po.operationType = context.operationType
                po.targetKeys.removeAll()
                po.targetKeys.append(objectsIn: context.targetKeys)
                po.vin = context.vin
                po.accountOwner = context.accountOwner
                po.submittedAt = context.submittedAt
                po.expiresAt = context.expiresAt
                po.lastKnownState = context.lastKnownState ?? ""
                po.lastUpdatedAt = context.lastUpdatedAt
                realm.add(po, update: .modified)
            }
        } catch {
            SafeLog.log("远控上下文写入失败:", String(describing: type(of: error)))
        }
    }

    func remove(operationId: String) {
        do {
            try realm.write {
                if let po = realm.object(ofType: PendingRemoteOperation.self, forPrimaryKey: operationId) {
                    realm.delete(po)
                }
            }
        } catch {
            SafeLog.log("远控上下文删除失败:", String(describing: type(of: error)))
        }
    }

    func removeAll() {
        do {
            try realm.write {
                realm.delete(realm.objects(PendingRemoteOperation.self))
            }
        } catch {
            SafeLog.log("远控上下文清空失败:", String(describing: type(of: error)))
        }
    }

    /// 清理超出 TTL 与归属不符的记录；返回被清理的 storageKey
    @discardableResult
    func purge(now: Date, accountOwner: String?) -> [String] {
        var removed: [String] = []
        let all = realm.objects(PendingRemoteOperation.self)
        for po in all {
            let context = RemoteOperationContext(operationId: po.operationId,
                                                 idempotencyKey: po.idempotencyKey,
                                                 operationType: po.operationType,
                                                 targetKeys: Array(po.targetKeys),
                                                 vin: po.vin,
                                                 accountOwner: po.accountOwner,
                                                 submittedAt: po.submittedAt,
                                                 expiresAt: po.expiresAt,
                                                 lastKnownState: po.lastKnownState,
                                                 lastUpdatedAt: po.lastUpdatedAt)
            let expired = RemoteOperationRecoveryPolicy.isExpired(context: context, now: now)
            let foreignOwner: Bool = {
                guard let owner = po.accountOwner, let current = accountOwner else { return false }
                return owner != current
            }()
            if expired || foreignOwner {
                removed.append(po.storageKey)
            }
        }
        guard !removed.isEmpty else { return [] }
        do {
            try realm.write {
                for key in removed {
                    if let po = realm.object(ofType: PendingRemoteOperation.self, forPrimaryKey: key) {
                        realm.delete(po)
                    }
                }
            }
        } catch {
            SafeLog.log("远控上下文清理失败:", String(describing: type(of: error)))
        }
        return removed
    }
}
