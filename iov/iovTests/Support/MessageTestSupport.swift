//
//  MessageTestSupport.swift
//  iovTests
//
//  Created by CR IOS-APP-DSN-CR-022 on 2026/12/05.
//

import Combine
import Foundation
import XCTest
@testable import iov

// MARK: - 响应包络 / JSON

/// UMR `ApiResponse` 包络（成功 `code=000000`；失败可携带业务码）
func messageEnvelope(data: Any? = nil, code: String = "000000", message: String? = nil) -> Data {
    var payload: [String: Any] = [
        "code": code,
        "message": message ?? (code == "000000" ? "ok" : "error"),
        "ts": 1_700_000_000_000,
        "timestamp": 1_700_000_000_000
    ]
    if let data = data {
        payload["data"] = data
    }
    return try! JSONSerialization.data(withJSONObject: payload)
}

func messageJSON(_ payload: Any) -> Data {
    return try! JSONSerialization.data(withJSONObject: payload)
}

// MARK: - 夹具

func messageCategoryJSON(_ code: String, _ name: String, sort: Int = 10, unreadCount: Int = 0) -> [String: Any] {
    return ["code": code, "name": name, "sort": sort, "unreadCount": unreadCount]
}

func messageItemJSON(_ messageId: Int64,
                     id: Int64? = nil,
                     categoryCode: String = "SYSTEM",
                     categoryName: String = "系统通知",
                     title: String = "标题",
                     content: String = "正文",
                     publishTime: String? = "2026-12-05T08:00:00Z",
                     read: Bool = false,
                     deepLink: String? = nil,
                     bizParams: [String: Any]? = nil) -> [String: Any] {
    var payload: [String: Any] = [
        "id": id ?? messageId,
        "messageId": messageId,
        "categoryCode": categoryCode,
        "categoryName": categoryName,
        "title": title,
        "content": content,
        "read": read
    ]
    if let publishTime = publishTime { payload["publishTime"] = publishTime }
    if let deepLink = deepLink { payload["deepLink"] = deepLink }
    if let bizParams = bizParams { payload["bizParams"] = bizParams }
    return payload
}

func messagePagePayload(items: [[String: Any]], nextCursor: String? = nil) -> [String: Any] {
    var payload: [String: Any] = ["items": items]
    if let nextCursor = nextCursor { payload["nextCursor"] = nextCursor }
    return payload
}

func messageUnreadPayload(total: Int, categories: [(String, Int)]) -> [String: Any] {
    return [
        "total": total,
        "categories": categories.map { ["code": $0.0, "count": $0.1] }
    ]
}

/// 直接构造列表项（Intent / Model 测试夹具）
func makeMessageItem(messageId: Int64,
                     id: Int64? = nil,
                     categoryCode: String = "SYSTEM",
                     categoryName: String = "系统通知",
                     title: String = "标题",
                     content: String = "正文",
                     publishTime: String? = "2026-12-05T08:00:00Z",
                     read: Bool = false,
                     deepLink: String? = nil) -> MessageItem {
    return MessageItem(id: id ?? messageId,
                       messageId: messageId,
                       categoryCode: categoryCode,
                       categoryName: categoryName,
                       title: title,
                       content: content,
                       publishTime: publishTime,
                       read: read,
                       deepLink: deepLink)
}

func makeMessageCategory(_ code: String, _ name: String, sort: Int = 10, unread: Int64 = 0) -> MessageCategoryItem {
    return MessageCategoryItem(code: code, name: name, sort: sort, unreadCount: unread)
}

func makeMessagePage(_ items: [MessageItem], nextCursor: String? = nil) -> MessagePage {
    return MessagePage(items: items, nextCursor: nextCursor)
}

func makeMessageUnread(total: Int64, categories: [String: Int64]) -> MessageUnreadCount {
    return MessageUnreadCount(total: total,
                              categories: categories.map { MessageUnreadCategoryItem(code: $0.key, count: $0.value) })
}

// MARK: - 登录门禁替身

final class FakeMessageLoginGate: LoginGateProviding {
    private let subject = PassthroughSubject<Bool, Never>()
    var isLoggedIn: Bool

    init(isLoggedIn: Bool = true) {
        self.isLoggedIn = isLoggedIn
    }

    var loginState: AnyPublisher<Bool, Never> {
        subject.eraseToAnyPublisher()
    }

    func setLoggedIn(_ value: Bool) {
        isLoggedIn = value
        subject.send(value)
    }
}

// MARK: - 服务替身（只用于 Intent / Model 单测，生产链路无 mock 实现）

final class MessageStubService: MessageServiceProtocol {

    private(set) var categoriesCallCount = 0
    private(set) var unreadCallCount = 0
    private(set) var detailCalls: [Int64] = []
    private(set) var markReadCalls: [Int64] = []
    private(set) var markAllReadCalls: [String?] = []
    private(set) var deleteCalls: [Int64] = []
    private(set) var pageCalls: [(cursor: String?, pageSize: Int, categoryCode: String?)] = []

    var categoriesHandler: () -> Result<[MessageCategoryItem], MessageError> = { .success([]) }
    var unreadHandler: () -> Result<MessageUnreadCount, MessageError> = { .success(makeMessageUnread(total: 0, categories: [:])) }
    var pageHandler: (String?, String?) -> Result<MessagePage, MessageError> = { _, _ in .success(makeMessagePage([])) }
    var detailHandler: (Int64) -> Result<MessageItem, MessageError> = { id in .success(makeMessageItem(messageId: id)) }
    var markReadHandler: (Int64) -> Result<Void, MessageError> = { _ in .success(()) }
    var markAllReadHandler: (String?) -> Result<Int, MessageError> = { _ in .success(0) }
    var deleteHandler: (Int64) -> Result<Void, MessageError> = { _ in .success(()) }

    func categories(completion: @escaping (Result<[MessageCategoryItem], MessageError>) -> Void) {
        categoriesCallCount += 1
        completion(categoriesHandler())
    }

    func page(cursor: String?,
              pageSize: Int,
              categoryCode: String?,
              completion: @escaping (Result<MessagePage, MessageError>) -> Void) {
        pageCalls.append((cursor, pageSize, categoryCode))
        completion(pageHandler(cursor, categoryCode))
    }

    func unreadCount(completion: @escaping (Result<MessageUnreadCount, MessageError>) -> Void) {
        unreadCallCount += 1
        completion(unreadHandler())
    }

    func detail(messageId: Int64, completion: @escaping (Result<MessageItem, MessageError>) -> Void) {
        detailCalls.append(messageId)
        completion(detailHandler(messageId))
    }

    func markRead(messageId: Int64, completion: @escaping (Result<Void, MessageError>) -> Void) {
        markReadCalls.append(messageId)
        completion(markReadHandler(messageId))
    }

    func markAllRead(categoryCode: String?, completion: @escaping (Result<Int, MessageError>) -> Void) {
        markAllReadCalls.append(categoryCode)
        completion(markAllReadHandler(categoryCode))
    }

    func delete(messageId: Int64, completion: @escaping (Result<Void, MessageError>) -> Void) {
        deleteCalls.append(messageId)
        completion(deleteHandler(messageId))
    }
}

// MARK: - 组装

func makeMessageSUT(service: MessageStubService = MessageStubService(),
                    loggedIn: Bool = true,
                    openURL: @escaping (URL) -> Void = { _ in },
                    refreshMessageSummary: @escaping () -> Void = {}) -> (model: MyMessageModel,
                                                                    intent: MyMessageIntent,
                                                                    service: MessageStubService,
                                                                    gate: FakeMessageLoginGate) {
    let model = MyMessageModel()
    let gate = FakeMessageLoginGate(isLoggedIn: loggedIn)
    let intent = MyMessageIntent(model: model,
                                 service: service,
                                 loginGate: gate,
                                 openURL: openURL,
                                 refreshMessageSummary: refreshMessageSummary)
    return (model, intent, service, gate)
}

// MARK: - 断言工具

extension MessageError {
    var isUnauthorized: Bool { self == .unauthorized }
}

func messageQueryItems(_ url: URL?) -> [String: String] {
    guard let url = url,
          let components = URLComponents(url: url, resolvingAgainstBaseURL: false) else { return [:] }
    var result: [String: String] = [:]
    for item in components.queryItems ?? [] {
        result[item.name] = item.value ?? ""
    }
    return result
}
