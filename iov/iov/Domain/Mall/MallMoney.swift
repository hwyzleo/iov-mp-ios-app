//
//  MallMoney.swift
//  iov
//
//  Created by CR IOS-APP-DSN-CR-018 on 2026/12/03.
//

import Foundation

/// 商城金额换算（IOS-APP-DSN-CR-018 §26.2）。
///
/// 契约：服务端金额单位为「分」（`Long`）。视图不直接接触「分」：
/// - 需要精确计算时用 `yuan(fromFen:)` 得到 `Decimal`；
/// - 需要展示时用 `display(fen:)`，采用整数运算格式化，**不依赖设备区域设置**，便于断言。
enum MallMoney {

    /// 行金额（分）= 单价 × 数量；任一缺失返回 `nil`（不臆造 0）
    static func amount(priceFen: Int64?, quantity: Int) -> Int64? {
        guard let price = priceFen else { return nil }
        return price * Int64(max(quantity, 0))
    }

    /// 分 → 元（精确 `Decimal`，不经过浮点）
    static func yuan(fromFen fen: Int64?) -> Decimal? {
        guard let fen = fen else { return nil }
        return Decimal(fen) / 100
    }

    /// 元展示串（形如 `¥1,234.05`）；`nil` 返回 `nil`，由页面决定占位
    static func display(fen: Int64?, symbol: String = "¥") -> String? {
        guard let fen = fen else { return nil }
        return symbol + amountString(fen: fen)
    }

    /// 不带货币符号的金额串（形如 `1,234.05`）
    static func amountString(fen: Int64) -> String {
        let negative = fen < 0
        let absolute = negative ? -fen : fen
        let yuanPart = absolute / 100
        let centPart = absolute % 100
        let grouped = groupDigits(String(yuanPart))
        return (negative ? "-" : "") + grouped + "." + String(format: "%02lld", centPart)
    }

    /// 千分位分组（纯字符串运算，避免 `NumberFormatter` 受 locale 影响）
    private static func groupDigits(_ digits: String) -> String {
        guard digits.count > 3 else { return digits }
        var result = ""
        for (index, character) in digits.enumerated() {
            if index > 0 && (digits.count - index) % 3 == 0 {
                result.append(",")
            }
            result.append(character)
        }
        return result
    }
}
