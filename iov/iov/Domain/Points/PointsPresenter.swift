//
//  PointsPresenter.swift
//  iov
//
//  Created by CR IOS-APP-DSN-CR-024 on 2026/12/06.
//

import Foundation

/// 积分展示口径（纯函数，可单测）。
///
/// 只做「服务端事实 → 展示文本 / 文案 key」的确定性转换：
/// - 时间：`TspManager.parseTimestamp` 解析成功后按本地时区展示；失败显示空串，不用“此刻”兜底；
/// - 金额：服务端恒返回正数，正负只由 `direction` 决定；未知方向不加符号、不猜测；
/// - 场景：仅映射已登记枚举，未知值返回 nil（不把工程枚举值直接展示给用户）；
/// - 分页合并：按 `ledgerId` 去重并保持服务端顺序（不本地重排）。
enum PointsPresenter {

    // MARK: - 账户

    /// 账户状态文案 key（未知状态不展示）
    static func statusKey(_ status: String) -> String? {
        switch status.trimmingCharacters(in: .whitespacesAndNewlines).uppercased() {
        case "ENABLED": return "points_status_enabled"
        case "FROZEN": return "points_status_frozen"
        default: return nil
        }
    }

    /// 积分数值文案（服务端为整数积分）
    static func numberText(_ value: Int64) -> String {
        String(value)
    }

    /// 更新时间文案（解析失败返回空串）
    static func timeText(_ date: Date?, timeZone: TimeZone = .current) -> String {
        guard let date = date else { return "" }
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = timeZone
        formatter.dateFormat = "yyyy-MM-dd HH:mm"
        return formatter.string(from: date)
    }

    // MARK: - 流水

    /// 方向文案 key；`nil` 表示「全部」筛选入口
    static func filterTitleKey(_ direction: PointsDirection?) -> String {
        guard let direction = direction else { return "points_filter_all" }
        return directionTitleKey(direction)
    }

    static func directionTitleKey(_ direction: PointsDirection) -> String {
        switch direction {
        case .earn: return "points_direction_earn"
        case .consume: return "points_direction_consume"
        case .expire: return "points_direction_expire"
        case .adjustGrant: return "points_direction_adjust_grant"
        case .adjustDeduct: return "points_direction_adjust_deduct"
        case .consumeRefund: return "points_direction_consume_refund"
        }
    }

    /// 服务端方向原始值 → 文案 key（未知方向返回 nil）
    static func directionTitleKey(raw: String) -> String? {
        guard let direction = PointsDirection(rawValue: raw) else { return nil }
        return directionTitleKey(direction)
    }

    /// 金额文案：入账带 `+`、出账带 `-`；未知方向不加符号；0 不带符号
    static func amountText(_ ledger: PointsLedgerBean) -> String {
        guard ledger.amount != 0 else { return "0" }
        guard let direction = ledger.directionValue else {
            return numberText(ledger.amount)
        }
        return (direction.isIncoming ? "+" : "-") + numberText(ledger.amount)
    }

    /// 来源 / 场景文案 key（已知枚举映射；未知 / 缺失返回 nil）
    static func sceneKey(sourceType: String?, consumeType: String?) -> String? {
        if let consumeType = normalized(consumeType) {
            switch consumeType {
            case "MALL_REDEEM": return "points_scene_mall_redeem"
            default: return nil
            }
        }
        guard let sourceType = normalized(sourceType) else { return nil }
        switch sourceType {
        case "COMMUNITY_POST": return "points_scene_community_post"
        case "DAILY_CHECK_IN": return "points_scene_daily_check_in"
        default: return nil
        }
    }

    /// 追加分页并按 `ledgerId` 去重（保持既有序，不做本地重排）
    static func merge(existing: [PointsLedgerBean], incoming: [PointsLedgerBean]) -> [PointsLedgerBean] {
        guard !incoming.isEmpty else { return existing }
        var seen = Set<String>()
        var merged: [PointsLedgerBean] = []
        merged.reserveCapacity(existing.count + incoming.count)
        for item in existing + incoming where item.isValid {
            guard !seen.contains(item.ledgerId) else { continue }
            seen.insert(item.ledgerId)
            merged.append(item)
        }
        return merged
    }

    private static func normalized(_ value: String?) -> String? {
        guard let value = value?.trimmingCharacters(in: .whitespacesAndNewlines), !value.isEmpty else {
            return nil
        }
        return value.uppercased()
    }
}
