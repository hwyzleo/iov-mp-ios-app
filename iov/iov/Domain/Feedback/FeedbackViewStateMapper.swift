//
//  FeedbackViewStateMapper.swift
//  iov
//
//  Created by CR IOS-APP-DSN-CR-046 on 2026/12/29.
//

import Foundation

/// 反馈状态语义色调（视图映射为 AppTheme 颜色，Domain 不写死色值）
enum FeedbackStatusTone: Equatable {
    case info
    case warning
    case success
    case muted
}

/// 意见反馈展示层映射（纯函数，可单测）。
enum FeedbackViewStateMapper {

    // MARK: - 分页

    /// `hasMore = (page + 1) * size < total`，加法 / 乘法溢出保护
    static func hasMore(page: Int, size: Int, total: Int64) -> Bool {
        guard page >= 0, size > 0, total > 0 else { return false }
        let (next, addOverflow) = page.addingReportingOverflow(1)
        if addOverflow { return false }
        let (product, mulOverflow) = Int64(next).multipliedReportingOverflow(by: Int64(size))
        if mulOverflow { return false }
        return product < total
    }

    // MARK: - 类型 / 状态映射

    static func typeTitleKey(_ type: FeedbackType) -> String {
        switch type {
        case .functionIssue: return "feedback_type_function_issue"
        case .usageSuggestion: return "feedback_type_usage_suggestion"
        case .serviceIssue: return "feedback_type_service_issue"
        case .other: return "feedback_type_other"
        case .unknown: return "feedback_type_unknown"
        }
    }

    static func typeDisplayText(_ type: FeedbackType) -> String {
        NSLocalizedString(typeTitleKey(type), comment: "")
    }

    static func statusTitleKey(_ status: FeedbackStatus) -> String {
        switch status {
        case .submitted: return "feedback_status_submitted"
        case .processing: return "feedback_status_processing"
        case .completed: return "feedback_status_completed"
        case .unknown: return "feedback_status_unknown"
        }
    }

    static func statusTone(_ status: FeedbackStatus) -> FeedbackStatusTone {
        switch status {
        case .submitted: return .info
        case .processing: return .warning
        case .completed: return .success
        case .unknown: return .muted
        }
    }

    static func statusDisplayText(_ status: FeedbackStatus) -> String {
        NSLocalizedString(statusTitleKey(status), comment: "")
    }

    // MARK: - 摘要

    /// 列表摘要：优先服务端 contentSummary；缺失时用本地内容生成（折叠空白 + ≤60 码点）
    static func summary(contentSummary: String?, content: String?) -> String {
        if let server = contentSummary?.trimmingCharacters(in: .whitespacesAndNewlines), !server.isEmpty {
            return server
        }
        guard let content = content else { return "" }
        return localSummary(from: content)
    }

    static func summary(for item: FeedbackListItemDTO) -> String {
        summary(contentSummary: item.contentSummary, content: item.content)
    }

    /// 本地摘要：折叠换行 / 连续空白，按 Unicode 码点截断 60 位
    static func localSummary(from content: String) -> String {
        let trimmed = content.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return "" }
        let pieces = trimmed.components(separatedBy: .whitespacesAndNewlines).filter { !$0.isEmpty }
        let collapsed = pieces.joined(separator: " ")
        let maxLength = 60
        if collapsed.unicodeScalars.count <= maxLength { return collapsed }
        let prefix = String(String.UnicodeScalarView(collapsed.unicodeScalars.prefix(maxLength)))
        return prefix + "…"
    }

    // MARK: - 时间

    /// 展示时间：`yyyy-MM-dd HH:mm`（解析失败返回 nil，不伪造当前时间）
    static func timeText(_ date: Date?, timeZone: TimeZone = .current) -> String? {
        guard let date = date else { return nil }
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.calendar = Calendar(identifier: .gregorian)
        formatter.timeZone = timeZone
        formatter.dateFormat = "yyyy-MM-dd HH:mm"
        return formatter.string(from: date)
    }

    // MARK: - 详情字段

    /// 用户可见处理结果：空 / 纯空白 → nil（展示空态，不用内部字段填充）
    static func handleResultText(_ detail: FeedbackDetailDTO) -> String? {
        guard let value = detail.handleResult?.trimmingCharacters(in: .whitespacesAndNewlines),
              !value.isEmpty else {
            return nil
        }
        return value
    }

    /// 联系方式：本人填写才展示，否则不展示 / 显示未填写
    static func contactText(_ detail: FeedbackDetailDTO) -> String? {
        guard let value = detail.contact?.trimmingCharacters(in: .whitespacesAndNewlines),
              !value.isEmpty else {
            return nil
        }
        return value
    }

    /// 详情图片：过滤非法 URL / 缺 imageId 条目，按 sortNo 升序（同 sortNo 保持服务端顺序）
    static func validImages(_ images: [FeedbackImageDTO]) -> [FeedbackImageDTO] {
        images.enumerated()
            .filter { !$0.element.imageId.isEmpty && $0.element.imageURL != nil }
            .sorted { lhs, rhs in
                if lhs.element.sortNo == rhs.element.sortNo { return lhs.offset < rhs.offset }
                return lhs.element.sortNo < rhs.element.sortNo
            }
            .map { $0.element }
    }
}
