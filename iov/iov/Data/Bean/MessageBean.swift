//
//  MessageBean.swift
//  iov
//
//  Created by CR IOS-APP-DSN-CR-022 on 2026/12/05.
//

import Foundation

// MARK: - 消息中心 DTO（EDD-UMR `/api/mobile/message/v1`）
//
// 字段与 UMR `MessageCategoryItemVo` / `MessageItemVo` / `MessagePageVo` /
// `MessageUnreadCountVo` 一一对应（IOS-APP-SPEC设计 §30.6）。
// 纪律：
// - 网络 DTO 不绑定视图，页面只消费 Domain/MVI 状态；
// - 时间字段是 ISO-8601 字符串，解析统一走 `TspManager.parseTimestamp`（CR-005）；
// - 可选字段保持可选，缺失不伪造；必填标识缺失的记录由 Service 过滤（不可点开、不可已读）。

/// 消息分类（`GET /categories`）
struct MessageCategoryItem: Codable, Equatable {
    let code: String
    let name: String
    let sort: Int
    let unreadCount: Int64

    enum CodingKeys: String, CodingKey {
        case code, name, sort, unreadCount
    }

    init(code: String, name: String, sort: Int = 0, unreadCount: Int64 = 0) {
        self.code = code
        self.name = name
        self.sort = sort
        self.unreadCount = unreadCount
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        code = ((try? container.decode(String.self, forKey: .code)) ?? "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        name = ((try? container.decode(String.self, forKey: .name)) ?? "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        sort = (try? container.decode(Int.self, forKey: .sort)) ?? 0
        unreadCount = TolerantNumber.int64(container, forKey: .unreadCount) ?? 0
    }

    /// 分类可用性：`code` 为空时无法作为筛选条件，视为无效分类
    var isValid: Bool { !code.isEmpty }
}

/// 消息列表项 / 详情（`GET /page`、`GET /{id}`）
///
/// `id` 是收件箱记录 id，`messageId` 是消息主体 id；
/// 详情 / 已读 / 删除路径参数使用 **messageId**（EDD-UMR-DSN-CR-004 §14.2）。
struct MessageItem: Codable {
    let id: Int64
    let messageId: Int64
    let categoryCode: String
    let categoryName: String
    let title: String
    let content: String
    /// 服务端原始 ISO-8601 文本（保留原文便于排障）
    let publishTime: String?
    let read: Bool
    let deepLink: String?
    /// 仅透传展示，不解析、不参与视图差异
    let bizParams: [String: AnyCodable]?

    enum CodingKeys: String, CodingKey {
        case id, messageId, categoryCode, categoryName, title, content
        case publishTime, read, deepLink, bizParams
    }

    init(id: Int64,
         messageId: Int64,
         categoryCode: String,
         categoryName: String,
         title: String,
         content: String,
         publishTime: String?,
         read: Bool,
         deepLink: String? = nil,
         bizParams: [String: AnyCodable]? = nil) {
        self.id = id
        self.messageId = messageId
        self.categoryCode = categoryCode
        self.categoryName = categoryName
        self.title = title
        self.content = content
        self.publishTime = publishTime
        self.read = read
        self.deepLink = deepLink
        self.bizParams = bizParams
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = TolerantNumber.int64(container, forKey: .id) ?? 0
        messageId = TolerantNumber.int64(container, forKey: .messageId) ?? 0
        categoryCode = ((try? container.decode(String.self, forKey: .categoryCode)) ?? "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        categoryName = ((try? container.decode(String.self, forKey: .categoryName)) ?? "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        title = (try? container.decode(String.self, forKey: .title)) ?? ""
        content = (try? container.decode(String.self, forKey: .content)) ?? ""
        publishTime = TolerantNumber.timestampText(container, forKey: .publishTime)
        read = TolerantNumber.bool(container, forKey: .read) ?? false
        deepLink = TolerantNumber.nonEmptyString(container, forKey: .deepLink)
        bizParams = try? container.decodeIfPresent([String: AnyCodable].self, forKey: .bizParams)
    }

    /// 解析后的发布时间（失败为 nil，展示层不得用“此刻”兜底）
    var publishDate: Date? {
        guard let publishTime else { return nil }
        return TspManager.parseTimestamp(from: publishTime)
    }

    /// 可操作标识：缺 messageId 的记录无法详情 / 已读 / 删除
    var isValid: Bool { messageId > 0 }

    /// 以服务端结果更新已读态（其余字段保持服务端返回）
    func withRead(_ read: Bool) -> MessageItem {
        MessageItem(id: id,
                    messageId: messageId,
                    categoryCode: categoryCode,
                    categoryName: categoryName,
                    title: title,
                    content: content,
                    publishTime: publishTime,
                    read: read,
                    deepLink: deepLink,
                    bizParams: bizParams)
    }
}

extension MessageItem: Equatable {
    /// `bizParams` 仅透传、不展示：不参与等值比较，避免无意义的视图刷新
    static func == (lhs: MessageItem, rhs: MessageItem) -> Bool {
        lhs.id == rhs.id
            && lhs.messageId == rhs.messageId
            && lhs.categoryCode == rhs.categoryCode
            && lhs.categoryName == rhs.categoryName
            && lhs.title == rhs.title
            && lhs.content == rhs.content
            && lhs.publishTime == rhs.publishTime
            && lhs.read == rhs.read
            && lhs.deepLink == rhs.deepLink
    }
}

/// 游标分页结果（`GET /page`）
struct MessagePage: Codable, Equatable {
    let items: [MessageItem]
    /// nil = 没有更多（服务端不再返回游标）
    let nextCursor: String?

    enum CodingKeys: String, CodingKey {
        case items, nextCursor
    }

    init(items: [MessageItem], nextCursor: String?) {
        self.items = items
        self.nextCursor = nextCursor
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        items = (try? container.decode([MessageItem].self, forKey: .items)) ?? []
        nextCursor = TolerantNumber.nonEmptyString(container, forKey: .nextCursor)
    }
}

/// 未读数（`GET /unread-count`）
struct MessageUnreadCount: Codable, Equatable {
    let total: Int64
    let categories: [MessageUnreadCategoryItem]

    enum CodingKeys: String, CodingKey {
        case total, categories
    }

    init(total: Int64, categories: [MessageUnreadCategoryItem]) {
        self.total = total
        self.categories = categories
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        total = TolerantNumber.int64(container, forKey: .total) ?? 0
        categories = (try? container.decode([MessageUnreadCategoryItem].self, forKey: .categories)) ?? []
    }
}

/// 单分类未读数
struct MessageUnreadCategoryItem: Codable, Equatable {
    let code: String
    let count: Int64

    enum CodingKeys: String, CodingKey {
        case code, count
    }

    init(code: String, count: Int64) {
        self.code = code
        self.count = count
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        code = ((try? container.decode(String.self, forKey: .code)) ?? "")
            .trimmingCharacters(in: .whitespacesAndNewlines)
        count = TolerantNumber.int64(container, forKey: .count) ?? 0
    }
}

// MARK: - 解码容错

/// 服务端字段容错：数值 / 布尔 / 时间文本允许“数字或字符串”两种形态。
///
/// 只做形态归一，不做语义猜测：非法值返回 nil，由调用方决定“未知 / 无效”。
enum TolerantNumber {

    static func int64<K: CodingKey>(_ container: KeyedDecodingContainer<K>, forKey key: K) -> Int64? {
        if let value = try? container.decode(Int64.self, forKey: key) {
            return value
        }
        if let value = try? container.decode(Double.self, forKey: key) {
            return Int64(value)
        }
        if let text = try? container.decode(String.self, forKey: key),
           let value = Int64(text.trimmingCharacters(in: .whitespacesAndNewlines)) {
            return value
        }
        return nil
    }

    /// 小数容错：接受 JSON 数字或数字字符串；非有限值 / 非法文本返回 nil（不补 0）
    static func double<K: CodingKey>(_ container: KeyedDecodingContainer<K>, forKey key: K) -> Double? {
        if let value = try? container.decode(Double.self, forKey: key) {
            return value.isFinite ? value : nil
        }
        if let text = try? container.decode(String.self, forKey: key) {
            let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty, let value = Double(trimmed), value.isFinite else { return nil }
            return value
        }
        return nil
    }

    static func bool<K: CodingKey>(_ container: KeyedDecodingContainer<K>, forKey key: K) -> Bool? {
        if let value = try? container.decode(Bool.self, forKey: key) {
            return value
        }
        if let value = try? container.decode(Int.self, forKey: key) {
            return value != 0
        }
        if let text = try? container.decode(String.self, forKey: key) {
            switch text.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() {
            case "true", "1": return true
            case "false", "0": return false
            default: return nil
            }
        }
        return nil
    }

    static func nonEmptyString<K: CodingKey>(_ container: KeyedDecodingContainer<K>, forKey key: K) -> String? {
        guard let raw = try? container.decode(String.self, forKey: key) else {
            return nil
        }
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }

    /// 时间字段原样保留（字符串 / epoch 数字都转成字符串），解析交给 `TspManager.parseTimestamp`
    static func timestampText<K: CodingKey>(_ container: KeyedDecodingContainer<K>, forKey key: K) -> String? {
        if let text = try? container.decode(String.self, forKey: key) {
            let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
            return trimmed.isEmpty ? nil : trimmed
        }
        if let value = try? container.decode(Int64.self, forKey: key) {
            return String(value)
        }
        if let value = try? container.decode(Double.self, forKey: key) {
            return String(value)
        }
        return nil
    }
}
