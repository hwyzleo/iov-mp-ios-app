//
//  IdempotencyKeyFactory.swift
//  iov
//
//  Created by CR IOS-APP-DSN-CR-014 on 2026/11/30.
//
//  幂等键（IOS-APP-DSN-CR-014 §8 / D-014-3）
//
//  纪律：
//  - 一个用户意图一个键；同一次意图内的传输重试、401206 重试、701003 退避重试、
//    恢复重放、刷新重试**共用同键**；
//  - 用户重新点击（含 FAILED 后重试）→ 新意图 → 新键；
//  - `401110` 禁止换键重发；
//  - 键禁止写日志 / UserDefaults 明文 / 跨 iCloud 备份复用。
//

import Foundation

enum IdempotencyKeyFactory {

    /// 前缀长度固定，便于 `SafeLog` 识别裸键
    static let prefix = "op"
    /// `op` + 32 位十六进制 = 34 字符（契约要求 1..128，字符集 `[A-Za-z0-9_.:-]`）
    static let expectedLength = 34

    private static let allowedCharacters = CharacterSet(charactersIn:
        "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789_.:-")

    /// 生成新键：`op` + `UUID` 去连字符
    static func make() -> String {
        return prefix + UUID().uuidString.replacingOccurrences(of: "-", with: "").lowercased()
    }

    /// 契约合规校验（字符集与长度；供请求构造与单测共用）
    static func isValid(_ key: String) -> Bool {
        guard !key.isEmpty, key.count <= 128 else { return false }
        return key.unicodeScalars.allSatisfy { allowedCharacters.contains($0) }
    }

    /// 形态校验：仅用于日志脱敏与断言（`op` + 32 位十六进制）
    static func isCanonical(_ key: String) -> Bool {
        guard key.count == expectedLength, key.hasPrefix(prefix) else { return false }
        let body = key.dropFirst(prefix.count)
        return body.count == 32 && body.allSatisfy { $0.isHexDigit }
    }
}

/// 一次用户意图的幂等上下文：**同一个对象**即同一个意图。
///
/// 协调器在一次点击时创建它，后续所有重试 / 恢复重放都复用它；
/// 用户重新点击时创建新的上下文（新键）。
final class RemoteControlIntentContext {

    let idempotencyKey: String
    let createdAt: Date
    /// 提交请求体在首次发送时冻结：重放必须「同键同体」（服务端按摘要判定幂等）
    private(set) var frozenBody: RemoteOperationSubmitRequest?

    init(key: String = IdempotencyKeyFactory.make(), createdAt: Date = Date()) {
        self.idempotencyKey = key
        self.createdAt = createdAt
    }

    /// 冻结请求体（只允许一次；重复调用返回首次的体，保证重放不变）
    func freeze(_ body: RemoteOperationSubmitRequest) -> RemoteOperationSubmitRequest {
        if let frozenBody { return frozenBody }
        frozenBody = body
        return body
    }
}
