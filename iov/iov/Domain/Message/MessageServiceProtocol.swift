//
//  MessageServiceProtocol.swift
//  iov
//
//  Created by CR IOS-APP-DSN-CR-022 on 2026/12/05.
//

import Foundation

/// 消息中心服务（EDD-UMR 手机端契约 `/api/mobile/message/v1`，IOS-APP-DSN-CR-022 §30.3）。
///
/// 只保留 Protocol + Real：**不提供 mock 成功实现**，避免“假消息”回流。
/// 所有失败统一为 `MessageError`，页面不接触网络细节与业务码字符串。
protocol MessageServiceProtocol {

    /// 有效分类（服务端顺序 + 未读数）
    func categories(completion: @escaping (Result<[MessageCategoryItem], MessageError>) -> Void)

    /// 游标分页（cursor 为 nil 表示第一页）
    func page(cursor: String?,
              pageSize: Int,
              categoryCode: String?,
              completion: @escaping (Result<MessagePage, MessageError>) -> Void)

    /// 未读数（总数 + 各分类）
    func unreadCount(completion: @escaping (Result<MessageUnreadCount, MessageError>) -> Void)

    /// 详情（默认不自动标记已读）
    func detail(messageId: Int64, completion: @escaping (Result<MessageItem, MessageError>) -> Void)

    /// 单条已读（幂等）
    func markRead(messageId: Int64, completion: @escaping (Result<Void, MessageError>) -> Void)

    /// 全部已读（可带分类），返回服务端影响行数
    func markAllRead(categoryCode: String?, completion: @escaping (Result<Int, MessageError>) -> Void)

    /// 逻辑删除本账号收件箱记录
    func delete(messageId: Int64, completion: @escaping (Result<Void, MessageError>) -> Void)
}

/// 分页常量（与服务端一致：默认 20、上限 50）
enum MessagePaging {
    static let defaultPageSize = MessageAPI.messageDefaultPageSize
    static let maxPageSize = MessageAPI.messageMaxPageSize

    static func clamp(_ size: Int) -> Int {
        min(max(size, 1), maxPageSize)
    }
}

/// 登录门禁（复用既有 `LoginGateProviding`；消息中心为已登录功能）
enum MessageLoginGate {
    static var provider: LoginGateProviding = AppLoginGate.shared
    static var isLoggedIn: Bool { provider.isLoggedIn }
}
