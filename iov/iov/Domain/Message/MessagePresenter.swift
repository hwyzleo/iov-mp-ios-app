//
//  MessagePresenter.swift
//  iov
//
//  Created by CR IOS-APP-DSN-CR-022 on 2026/12/05.
//

import Foundation

/// 消息中心展示口径（纯函数，可单测）。
///
/// 只做「服务端事实 → 展示文本」的确定性转换：
/// - 时间：`TspManager.parseTimestamp` 解析成功后按本地时区展示；解析失败显示空串，不用“此刻”兜底；
/// - 摘要：折叠换行与连续空白，按字符数截断；
/// - 分页合并：按 `messageId` 去重并保持服务端顺序（不重排）。
enum MessagePresenter {

    /// 列表 / 详情的时间文案（解析失败返回空串）
    static func timeText(_ date: Date?, timeZone: TimeZone = .current) -> String {
        guard let date = date else { return "" }
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = timeZone
        formatter.dateFormat = "yyyy-MM-dd HH:mm"
        return formatter.string(from: date)
    }

    /// 列表摘要：折叠空白 + 截断（不改变正文语义）
    static func preview(_ content: String, limit: Int = 80) -> String {
        let collapsed = content
            .replacingOccurrences(of: "\r\n", with: " ")
            .replacingOccurrences(of: "\n", with: " ")
            .replacingOccurrences(of: "\r", with: " ")
            .split(separator: " ", omittingEmptySubsequences: true)
            .joined(separator: " ")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        guard limit > 0, collapsed.count > limit else { return collapsed }
        return String(collapsed.prefix(limit)) + "…"
    }

    /// 追加分页并按 `messageId` 去重（保持既有序，不做本地重排）
    static func merge(existing: [MessageItem], incoming: [MessageItem]) -> [MessageItem] {
        guard !incoming.isEmpty else { return existing }
        var seen = Set<Int64>()
        var merged: [MessageItem] = []
        merged.reserveCapacity(existing.count + incoming.count)
        for item in existing + incoming {
            let key = identity(of: item)
            guard !seen.contains(key) else { continue }
            seen.insert(key)
            merged.append(item)
        }
        return merged
    }

    /// 记录唯一键：优先消息主体 id，缺失时退回收件箱记录 id
    static func identity(of item: MessageItem) -> Int64 {
        item.messageId > 0 ? item.messageId : -item.id
    }
}
