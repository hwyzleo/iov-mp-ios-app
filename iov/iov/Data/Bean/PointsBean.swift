//
//  PointsBean.swift
//  iov
//
//  Created by CR IOS-APP-DSN-CR-024 on 2026/12/06.
//

import Foundation

/// 积分流水方向（MKT-POINTS `LedgerDirection`，IOS-APP-DSN-CR-024 §D-024-4）。
///
/// 只做契约枚举映射，不新增服务端未定义的方向；未知方向保留原始字符串，不猜测语义。
enum PointsDirection: String, CaseIterable, Codable, Equatable {
    case earn = "EARN"
    case consume = "CONSUME"
    case expire = "EXPIRE"
    case adjustGrant = "ADJUST_GRANT"
    case adjustDeduct = "ADJUST_DEDUCT"
    case consumeRefund = "CONSUME_REFUND"

    /// 是否为入账方向（金额展示为正号）；消耗 / 到期 / 人工扣减为负号。
    var isIncoming: Bool {
        switch self {
        case .earn, .adjustGrant, .consumeRefund:
            return true
        case .consume, .expire, .adjustDeduct:
            return false
        }
    }
}

/// 本人积分账户（`GET /api/mobile/points/v1/accounts/my` 的 `data`）。
///
/// 纪律：
/// - 字段与 MKT-POINTS `PointsAccountResponse` 一一对应，不新增本地推导字段；
/// - 数值走 `TolerantNumber.int64` 容错（服务端可能返回数字或数字字符串）；
/// - 时间统一走 `TspManager.parseTimestamp`（ISO-8601）；解析失败为 nil，不用“此刻”兜底。
struct PointsAccountBean: Codable, Equatable {

    var userId: String
    var pointsType: String
    var balance: Int64
    var totalEarned: Int64
    var totalConsumed: Int64
    var status: String
    var lockVersion: Int
    /// 服务端原始时间文本（字符串 / epoch 数字都归一为字符串）
    var updatedAtText: String?

    enum CodingKeys: String, CodingKey {
        case userId
        case pointsType
        case balance
        case totalEarned
        case totalConsumed
        case status
        case lockVersion
        case updatedAt
    }

    init(userId: String = "",
         pointsType: String = "",
         balance: Int64 = 0,
         totalEarned: Int64 = 0,
         totalConsumed: Int64 = 0,
         status: String = "",
         lockVersion: Int = 0,
         updatedAtText: String? = nil) {
        self.userId = userId
        self.pointsType = pointsType
        self.balance = balance
        self.totalEarned = totalEarned
        self.totalConsumed = totalConsumed
        self.status = status
        self.lockVersion = lockVersion
        self.updatedAtText = updatedAtText
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        userId = ((try? container.decode(String.self, forKey: .userId)) ?? "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        pointsType = ((try? container.decode(String.self, forKey: .pointsType)) ?? "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        balance = TolerantNumber.int64(container, forKey: .balance) ?? 0
        totalEarned = TolerantNumber.int64(container, forKey: .totalEarned) ?? 0
        totalConsumed = TolerantNumber.int64(container, forKey: .totalConsumed) ?? 0
        status = ((try? container.decode(String.self, forKey: .status)) ?? "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        lockVersion = Int(TolerantNumber.int64(container, forKey: .lockVersion) ?? 0)
        updatedAtText = TolerantNumber.timestampText(container, forKey: .updatedAt)
    }

    /// 解析后的更新时间（失败为 nil，展示层不得用“此刻”兜底）
    var updatedAt: Date? {
        guard let updatedAtText else { return nil }
        return TspManager.parseTimestamp(from: updatedAtText)
    }

    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(userId, forKey: .userId)
        try container.encode(pointsType, forKey: .pointsType)
        try container.encode(balance, forKey: .balance)
        try container.encode(totalEarned, forKey: .totalEarned)
        try container.encode(totalConsumed, forKey: .totalConsumed)
        try container.encode(status, forKey: .status)
        try container.encode(lockVersion, forKey: .lockVersion)
        try container.encodeIfPresent(updatedAtText, forKey: .updatedAt)
    }
}

/// 积分流水（`GET /api/mobile/points/v1/accounts/my/ledgers` 的 `data.items[]`）。
///
/// `ledgerId` 缺失的流水无法作为分页去重键，`isValid == false`，由服务层过滤。
struct PointsLedgerBean: Codable, Equatable {

    var ledgerId: String
    var userId: String
    var pointsType: String
    /// 服务端方向原始值；未知值保留，展示层不猜测正负
    var direction: String
    /// 金额（服务端恒为正数，正负由 direction 决定）
    var amount: Int64
    var balanceAfter: Int64
    var sourceType: String?
    var consumeType: String?
    var bizId: String?
    var requestId: String?
    var refLedgerId: String?
    var `operator`: String?
    /// 服务端原始时间文本
    var occurredAtText: String?
    var remark: String?

    enum CodingKeys: String, CodingKey {
        case ledgerId
        case userId
        case pointsType
        case direction
        case amount
        case balanceAfter
        case sourceType
        case consumeType
        case bizId
        case requestId
        case refLedgerId
        case `operator`
        case occurredAt
        case remark
    }

    init(ledgerId: String = "",
         userId: String = "",
         pointsType: String = "",
         direction: String = "",
         amount: Int64 = 0,
         balanceAfter: Int64 = 0,
         sourceType: String? = nil,
         consumeType: String? = nil,
         bizId: String? = nil,
         requestId: String? = nil,
         refLedgerId: String? = nil,
         `operator`: String? = nil,
         occurredAtText: String? = nil,
         remark: String? = nil) {
        self.ledgerId = ledgerId
        self.userId = userId
        self.pointsType = pointsType
        self.direction = direction
        self.amount = amount
        self.balanceAfter = balanceAfter
        self.sourceType = sourceType
        self.consumeType = consumeType
        self.bizId = bizId
        self.requestId = requestId
        self.refLedgerId = refLedgerId
        self.`operator` = `operator`
        self.occurredAtText = occurredAtText
        self.remark = remark
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        ledgerId = ((try? container.decode(String.self, forKey: .ledgerId)) ?? "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        userId = ((try? container.decode(String.self, forKey: .userId)) ?? "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        pointsType = ((try? container.decode(String.self, forKey: .pointsType)) ?? "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        direction = ((try? container.decode(String.self, forKey: .direction)) ?? "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        amount = TolerantNumber.int64(container, forKey: .amount) ?? 0
        balanceAfter = TolerantNumber.int64(container, forKey: .balanceAfter) ?? 0
        sourceType = TolerantNumber.nonEmptyString(container, forKey: .sourceType)
        consumeType = TolerantNumber.nonEmptyString(container, forKey: .consumeType)
        bizId = TolerantNumber.nonEmptyString(container, forKey: .bizId)
        requestId = TolerantNumber.nonEmptyString(container, forKey: .requestId)
        refLedgerId = TolerantNumber.nonEmptyString(container, forKey: .refLedgerId)
        `operator` = TolerantNumber.nonEmptyString(container, forKey: .operator)
        occurredAtText = TolerantNumber.timestampText(container, forKey: .occurredAt)
        remark = TolerantNumber.nonEmptyString(container, forKey: .remark)
    }

    /// 契约方向枚举（未知原始值返回 nil，不猜测）
    var directionValue: PointsDirection? {
        PointsDirection(rawValue: direction)
    }

    /// 解析后的发生时间（失败为 nil）
    var occurredAt: Date? {
        guard let occurredAtText else { return nil }
        return TspManager.parseTimestamp(from: occurredAtText)
    }

    /// 可展示 / 可分页去重的最小标识
    var isValid: Bool { !ledgerId.isEmpty }

    func encode(to encoder: Encoder) throws {
        var container = encoder.container(keyedBy: CodingKeys.self)
        try container.encode(ledgerId, forKey: .ledgerId)
        try container.encode(userId, forKey: .userId)
        try container.encode(pointsType, forKey: .pointsType)
        try container.encode(direction, forKey: .direction)
        try container.encode(amount, forKey: .amount)
        try container.encode(balanceAfter, forKey: .balanceAfter)
        try container.encodeIfPresent(sourceType, forKey: .sourceType)
        try container.encodeIfPresent(consumeType, forKey: .consumeType)
        try container.encodeIfPresent(bizId, forKey: .bizId)
        try container.encodeIfPresent(requestId, forKey: .requestId)
        try container.encodeIfPresent(refLedgerId, forKey: .refLedgerId)
        try container.encodeIfPresent(`operator`, forKey: .operator)
        try container.encodeIfPresent(occurredAtText, forKey: .occurredAt)
        try container.encodeIfPresent(remark, forKey: .remark)
    }
}

/// 积分流水分页（MKT-POINTS `PageResult<PointsLedgerResponse>`）。
///
/// 服务端不返回 `hasMore`：按 `total` 与 0 基 `page` / `size` 推导。
struct PointsLedgerPageBean: Codable, Equatable {

    var items: [PointsLedgerBean]
    var total: Int64
    /// 服务端回显页码（0 基）
    var page: Int
    var size: Int

    enum CodingKeys: String, CodingKey {
        case items
        case total
        case page
        case size
    }

    init(items: [PointsLedgerBean] = [],
         total: Int64 = 0,
         page: Int = 0,
         size: Int = 0) {
        self.items = items
        self.total = total
        self.page = page
        self.size = size
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        items = (try? container.decode([PointsLedgerBean].self, forKey: .items)) ?? []
        total = TolerantNumber.int64(container, forKey: .total) ?? 0
        page = Int(TolerantNumber.int64(container, forKey: .page) ?? 0)
        size = Int(TolerantNumber.int64(container, forKey: .size) ?? 0)
    }

    /// 是否还有下一页
    var hasMore: Bool {
        guard size > 0, total > 0 else { return false }
        return Int64(page + 1) * Int64(size) < total
    }
}
