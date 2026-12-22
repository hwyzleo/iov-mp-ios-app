//
//  MessageAPI.swift
//  iov
//
//  Created by CR IOS-APP-DSN-CR-036 on 2026/12/22.
//

import Foundation
import Alamofire

/// 消息中心域端点（IOS-APP-DSN-CR-036）
enum MessageEndpoint: APIEndpoint {
    case categories
    case page(cursor: String?, pageSize: Int, categoryCode: String?)
    case unreadCount
    case detail(messageId: Int64)
    case read(messageId: Int64)
    case readAll(categoryCode: String?)
    case delete(messageId: Int64)

    var path: String {
        switch self {
        case .categories:
            return MessageAPI.messageBasePath + "/categories"
        case .page:
            return MessageAPI.messageBasePath + "/page"
        case .unreadCount:
            return MessageAPI.messageBasePath + "/unread-count"
        case let .detail(messageId):
            return MessageAPI.messageBasePath + "/" + String(messageId)
        case let .read(messageId):
            return MessageAPI.messageBasePath + "/" + String(messageId) + "/read"
        case let .readAll(categoryCode):
            var path = MessageAPI.messageBasePath + "/read-all"
            if let code = categoryCode?.trimmingCharacters(in: .whitespacesAndNewlines), !code.isEmpty {
                let encoded = code.addingPercentEncoding(withAllowedCharacters: .alphanumerics) ?? code
                path += "?categoryCode=" + encoded
            }
            return path
        case let .delete(messageId):
            return MessageAPI.messageBasePath + "/" + String(messageId)
        }
    }

    var method: APIHTTPMethod {
        switch self {
        case .categories, .page, .unreadCount, .detail:
            return .get
        case .read, .readAll:
            return .post
        case .delete:
            return .delete
        }
    }

    var parameters: Parameters {
        switch self {
        case .categories, .unreadCount, .detail, .read, .readAll, .delete:
            return [:]
        case let .page(cursor, pageSize, categoryCode):
            var parameters: Parameters = ["pageSize": min(max(pageSize, 1), MessageAPI.messageMaxPageSize)]
            if let cursor = cursor?.trimmingCharacters(in: .whitespacesAndNewlines), !cursor.isEmpty {
                parameters["cursor"] = cursor
            }
            if let code = categoryCode?.trimmingCharacters(in: .whitespacesAndNewlines), !code.isEmpty {
                parameters["categoryCode"] = code
            }
            return parameters
        }
    }
}

/// 消息中心域 API 客户端（7 个接口）
struct MessageAPI {

    static let messageBasePath = "/api/mobile/message/v1"
    static let messageDefaultPageSize = 20
    static let messageMaxPageSize = 50

    private let client: any APIClientProtocol

    init(client: any APIClientProtocol = AppDependencies.shared.apiClient) {
        self.client = client
    }

    /// 分类列表
    func messageCategories() async -> Result<TspManager.MetadataEnvelope<[MessageCategoryItem]>, Error> {
        await client.sendWithMetadata(MessageEndpoint.categories, as: [MessageCategoryItem].self)
    }

    /// 游标分页（`publishTime` 倒序；pageSize 默认 20、上限 50）
    func messagePage(cursor: String?,
                     pageSize: Int = MessageAPI.messageDefaultPageSize,
                     categoryCode: String?) async -> Result<TspManager.MetadataEnvelope<MessagePage>, Error> {
        await client.sendWithMetadata(MessageEndpoint.page(cursor: cursor, pageSize: pageSize, categoryCode: categoryCode),
                                      as: MessagePage.self)
    }

    /// 未读数（总数与各分类）
    func messageUnreadCount() async -> Result<TspManager.MetadataEnvelope<MessageUnreadCount>, Error> {
        await client.sendWithMetadata(MessageEndpoint.unreadCount, as: MessageUnreadCount.self)
    }

    /// 详情（不自动标记已读）
    func messageDetail(messageId: Int64) async -> Result<TspManager.MetadataEnvelope<MessageItem>, Error> {
        await client.sendWithMetadata(MessageEndpoint.detail(messageId: messageId), as: MessageItem.self)
    }

    /// 单条已读（幂等，空 data）
    func messageRead(messageId: Int64) async -> Result<TspManager.MetadataEnvelope<NoReply>, Error> {
        await client.sendWithMetadata(MessageEndpoint.read(messageId: messageId), as: NoReply.self)
    }

    /// 全部已读（可带分类；`data` 为影响行数）
    func messageReadAll(categoryCode: String?) async -> Result<TspManager.MetadataEnvelope<Int>, Error> {
        await client.sendWithMetadata(MessageEndpoint.readAll(categoryCode: categoryCode), as: Int.self)
    }

    /// 逻辑删除本账号收件箱记录（不删除消息主体）
    func messageDelete(messageId: Int64) async -> Result<TspManager.MetadataEnvelope<NoReply>, Error> {
        await client.sendWithMetadata(MessageEndpoint.delete(messageId: messageId), as: NoReply.self)
    }
}
