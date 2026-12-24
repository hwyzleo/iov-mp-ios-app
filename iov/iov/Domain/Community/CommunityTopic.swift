//
//  CommunityTopic.swift
//  iov
//
//  Created by CR IOS-APP-DSN-CR-040 on 2026/12/23.
//

import Foundation

/// 话题条目视图状态（IOS-APP-DSN-CR-040 §48.2 / §48.4）。
///
/// 纪律：
/// - 只消费 mkt-comm `GET /api/mobile/comm/v1/topic`（仅 NORMAL、置顶优先、物理分页）；
/// - `postCount` 缺失 / 负值按缺失（nil，不展示 0 冒充读数），`0` 是明确读数照常展示；
/// - `icon` 非 http(s) / 非法 URL 丢弃（nil），不崩溃、不伪造；
/// - 保持服务端返回顺序（置顶由服务端排序，客户端不再二次重排）。
struct CommunityTopicViewState: Identifiable, Equatable {
    let id: String
    let topicId: String
    let name: String
    let description: String?
    let iconURL: URL?
    let postCount: Int?
    let top: Bool
    let status: String?
    let createdAt: Date?
}

/// 话题列表分页（`total/page/size/hasMore`）
struct CommunityTopicPageViewState: Equatable {
    let items: [CommunityTopicViewState]
    let total: Int
    let page: Int
    let size: Int
    let hasMore: Bool
}

// MARK: - 话题引用与话题帖子列表（IOS-APP-DSN-CR-041）

/// 帖子话题引用（`topicRefs[]` 条目，与 `topics:[String]` 并存、按位置对应）。
///
/// 纪律：`topicId` 缺失 / 空串保留为空串（不伪造、不丢弃条目，保证下标对齐）；
/// 展示层仅在 `topicId` 非空时允许点击，否则仅展示（不回退按名称跳转）。
struct CommunityTopicRefViewState: Equatable {
    let topicId: String
    let name: String?
}

/// 话题下的帖子列表分页（`GET /topic/{topicId}/posts`）。
///
/// `hasMore = (page + 1) * size < total`（带溢出保护，与用户帖子 / 话题列表同口径）。
struct CommunityTopicPostsViewState: Equatable {
    let topicId: String
    let items: [ExplorePostItemViewState]
    let total: Int
    let page: Int
    let size: Int
    let hasMore: Bool
}

// MARK: - 正文话题解析与插入（纯函数，可单测）

/// 插入话题失败原因（本地拦截，不发请求、不改正文）
enum CommunityTopicInsertionFailure: Error, Equatable {
    /// 话题名称为空 / 超 32 字 / 含空白或 `#`
    case invalidName
    /// 正文已含同名 `#name#`
    case alreadyAdded
    /// 插入后正文超过 500 字
    case tooLong

    var messageKey: String {
        switch self {
        case .invalidName: return "community_topic_insert_invalid_name"
        case .alreadyAdded: return "community_topic_insert_already_added"
        case .tooLong: return "community_topic_insert_too_long"
        }
    }
}

/// 插入成功结果：新正文 + 新光标（UTF-16 偏移，直接对应 `UITextView.selectedRange`）
struct CommunityTopicInsertionResult: Equatable {
    let text: String
    let cursor: Int
}

/// 正文话题去重解析与光标插入（IOS-APP-DSN-CR-040 §48.5 / §48.6）。
///
/// 语法：`#([^#\s]{1,32})#`；服务端 `CommTopicNameParser` 按同一语法解析 `#话题名#`。
enum CommunityTopicInsertion {

    /// 话题名最大长度（与正则 `{1,32}` 一致）
    static let maxTopicNameLength = 32

    /// 正文话题正则（与后端解析口径一致）
    private static let regex = try! NSRegularExpression(pattern: "#([^#\\s]{1,32})#")

    /// 话题 token：`#话题名#`；名称不合法返回 nil
    static func topicToken(_ name: String) -> String? {
        guard let normalized = normalizedName(name) else { return nil }
        return "#\(normalized)#"
    }

    /// 解析正文中已出现的话题名（去重、保持出现顺序）
    static func topicNames(in text: String) -> [String] {
        let nsText = text as NSString
        let matches = regex.matches(in: text, range: NSRange(location: 0, length: nsText.length))
        var seen = Set<String>()
        var result: [String] = []
        for match in matches where match.numberOfRanges > 1 {
            let raw = nsText.substring(with: match.range(at: 1))
            guard let name = normalizedName(raw), !seen.contains(name) else { continue }
            seen.insert(name)
            result.append(name)
        }
        return result
    }

    /// 正文是否已含同名 `#name#`
    static func containsTopic(_ name: String, in text: String) -> Bool {
        guard let normalized = normalizedName(name) else { return false }
        return topicNames(in: text).contains(normalized)
    }

    /// 在光标处插入 `#话题名#`：
    /// - 有选区（length > 0）则替换选区，否则在光标处插入；
    /// - `selection` 越界 / NSNotFound 时兜底追加到末尾（不崩溃）；
    /// - 已添加 / 名称非法 / 插入后超过 500 字 → 失败，不改正文。
    static func insert(topicName: String,
                       into text: String,
                       selection: NSRange = NSRange(location: 0, length: 0)) -> Result<CommunityTopicInsertionResult, CommunityTopicInsertionFailure> {
        guard let name = normalizedName(topicName) else {
            return .failure(.invalidName)
        }
        if containsTopic(name, in: text) {
            return .failure(.alreadyAdded)
        }
        let token = "#\(name)#"
        let nsText = text as NSString
        let totalLength = nsText.length

        let location: Int
        let length: Int
        if selection.location == NSNotFound || selection.location < 0 || selection.location > totalLength {
            location = totalLength
            length = 0
        } else {
            location = selection.location
            length = max(0, min(selection.length, totalLength - location))
        }
        let range = NSRange(location: location, length: length)
        guard let swiftRange = Range(range, in: text) else {
            return .failure(.invalidName)
        }
        let newText = text.replacingCharacters(in: swiftRange, with: token)
        guard !CommunityComposeRules.isContentTooLong(newText) else {
            return .failure(.tooLong)
        }
        let prefixLength = text[text.startIndex..<swiftRange.lowerBound].utf16.count
        let cursor = prefixLength + token.utf16.count
        return .success(CommunityTopicInsertionResult(text: newText, cursor: cursor))
    }

    /// 归一：去首尾空白；空 / 超 32 字 / 含空白或 `#` 视为非法
    static func normalizedName(_ name: String) -> String? {
        let trimmed = name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, trimmed.count <= maxTopicNameLength else { return nil }
        guard !trimmed.contains("#") else { return nil }
        guard trimmed.rangeOfCharacter(from: .whitespacesAndNewlines) == nil else { return nil }
        return trimmed
    }
}
