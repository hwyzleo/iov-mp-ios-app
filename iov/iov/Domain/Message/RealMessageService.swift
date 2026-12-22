//
//  RealMessageService.swift
//  iov
//
//  Created by CR IOS-APP-DSN-CR-022 on 2026/12/05.
//

import Foundation

/// 消息中心真实服务实现：唯一网络出口为 `MessageAPI`，失败统一映射为 `MessageError`。
///
/// 不提供 mock 实现：源码扫描用例守护「无 mock 成功路径」。
final class RealMessageService: MessageServiceProtocol {

    private let api: MessageAPI

    init(api: MessageAPI = AppDependencies.shared.messageAPI) {
        self.api = api
    }

    // MARK: - 分类 / 未读

    func categories(completion: @escaping (Result<[MessageCategoryItem], MessageError>) -> Void) {
        Task { @MainActor in
            let result = await api.messageCategories()
            Self.handle(result) { (result: Result<[MessageCategoryItem], MessageError>) in
                switch result {
                case let .success(list):
                    // code 为空的分类无法作为筛选条件，直接剔除（不伪造分类名）
                    completion(.success(list.filter { $0.isValid }))
                case let .failure(failure):
                    completion(.failure(failure))
                }
            }
        }
    }

    func unreadCount(completion: @escaping (Result<MessageUnreadCount, MessageError>) -> Void) {
        Task { @MainActor in
            let result = await api.messageUnreadCount()
            Self.handle(result, completion: completion)
        }
    }

    // MARK: - 列表 / 详情

    func page(cursor: String?,
              pageSize: Int,
              categoryCode: String?,
              completion: @escaping (Result<MessagePage, MessageError>) -> Void) {
        Task { @MainActor in
            let result = await api.messagePage(cursor: cursor,
                                               pageSize: MessagePaging.clamp(pageSize),
                                               categoryCode: categoryCode)
            Self.handle(result) { (result: Result<MessagePage, MessageError>) in
                switch result {
                case let .success(page):
                    // messageId 缺失的条目无法详情 / 已读 / 删除，保留列表会造成“点不动”的假消息
                    let items = page.items.filter { $0.isValid }
                    completion(.success(MessagePage(items: items, nextCursor: page.nextCursor)))
                case let .failure(failure):
                    completion(.failure(failure))
                }
            }
        }
    }

    func detail(messageId: Int64, completion: @escaping (Result<MessageItem, MessageError>) -> Void) {
        guard messageId > 0 else {
            completion(.failure(.invalidArgument(nil)))
            return
        }
        Task { @MainActor in
            let result = await api.messageDetail(messageId: messageId)
            Self.handle(result) { (result: Result<MessageItem, MessageError>) in
                switch result {
                case let .success(item):
                    guard item.isValid else {
                        completion(.failure(.invalidResponse))
                        return
                    }
                    completion(.success(item))
                case let .failure(failure):
                    completion(.failure(failure))
                }
            }
        }
    }

    // MARK: - 已读 / 删除

    func markRead(messageId: Int64, completion: @escaping (Result<Void, MessageError>) -> Void) {
        guard messageId > 0 else {
            completion(.failure(.invalidArgument(nil)))
            return
        }
        Task { @MainActor in
            let result = await api.messageRead(messageId: messageId)
            Self.handleEmpty(result, completion: completion)
        }
    }

    func markAllRead(categoryCode: String?, completion: @escaping (Result<Int, MessageError>) -> Void) {
        Task { @MainActor in
            let result = await api.messageReadAll(categoryCode: categoryCode)
            Self.handle(result, completion: completion)
        }
    }

    func delete(messageId: Int64, completion: @escaping (Result<Void, MessageError>) -> Void) {
        guard messageId > 0 else {
            completion(.failure(.invalidArgument(nil)))
            return
        }
        Task { @MainActor in
            let result = await api.messageDelete(messageId: messageId)
            Self.handleEmpty(result, completion: completion)
        }
    }

    // MARK: - 统一解包

    /// 包络分类：HTTP 401 优先于包络码（缺鉴权头与非法游标同为 100001）
    static func classify<T>(_ result: Result<TspManager.MetadataEnvelope<T>, Error>) -> Result<TspResponse<T>, MessageError> {
        switch result {
        case let .success(payload):
            if payload.metadata.statusCode == 401 {
                return .failure(.unauthorized)
            }
            let response = payload.response
            guard response.isSuccess else {
                return .failure(MessageError.from(statusCode: payload.metadata.statusCode,
                                                  code: response.code,
                                                  message: response.message))
            }
            return .success(response)
        case let .failure(error):
            return .failure(MessageError.from(error: error))
        }
    }

    /// `TspResponse<T>` → `T`，成功但缺 `data` 视为响应异常（不得当作空成功）
    static func handle<T>(_ result: Result<TspManager.MetadataEnvelope<T>, Error>,
                          completion: (Result<T, MessageError>) -> Void) {
        switch classify(result) {
        case let .success(response):
            guard let data = response.data else {
                completion(.failure(.invalidResponse))
                return
            }
            completion(.success(data))
        case let .failure(failure):
            completion(.failure(failure))
        }
    }

    /// 空 data 端点（read / delete）：成功码即成功，`data` 缺失不算异常
    static func handleEmpty(_ result: Result<TspManager.MetadataEnvelope<NoReply>, Error>,
                            completion: (Result<Void, MessageError>) -> Void) {
        switch classify(result) {
        case .success:
            completion(.success(()))
        case let .failure(failure):
            completion(.failure(failure))
        }
    }
}
