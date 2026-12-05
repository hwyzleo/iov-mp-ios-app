//
//  MessageFlowIntegrationTests.swift
//  iovTests
//
//  Created by CR IOS-APP-DSN-CR-022 on 2026/12/05.
//

import Combine
import XCTest
@testable import iov

/// 集成：StubURLProtocol → TspManager → RealMessageService → MyMessageIntent/Model 全链路。
final class MessageFlowIntegrationTests: XCTestCase {

    private var model: MyMessageModel!
    private var intent: MyMessageIntent!
    private var opened: [URL] = []
    private var unreadCallCount = 0

    override func setUp() {
        super.setUp()
        AuthEnvironment.shared.sessionRepository.clearSession()
        StubURLProtocol.reset()
        TspManager.networkManagerProvider = { makeStubbedNetworkManager() }

        model = MyMessageModel()
        opened = []
        unreadCallCount = 0
        intent = MyMessageIntent(model: model,
                                 service: RealMessageService(),
                                 loginGate: FakeMessageLoginGate(isLoggedIn: true),
                                 openURL: { [weak self] url in self?.opened.append(url) })
        StubURLProtocol.handler = { [weak self] request in
            self?.respond(request) ?? .json(messageEnvelope(code: "100001"), status: 500)
        }
    }

    override func tearDown() {
        TspManager.networkManagerProvider = { NetworkManager.shared }
        StubURLProtocol.reset()
        model = nil
        intent = nil
        super.tearDown()
    }

    // MARK: - 全链路

    func testMessageCenterEndToEndFlow() {
        intent.viewOnAppear()

        waitUntil { self.model.contentState == .content }
        XCTAssertEqual(model.messages.map(\.messageId), [1, 2])
        XCTAssertEqual(model.chips.map(\.code), [nil, "VEHICLE", "SYSTEM"])
        XCTAssertEqual(model.unreadTotal, 3)
        XCTAssertTrue(model.hasMore)
        XCTAssertEqual(model.nextCursor, "cursor-2")

        // 加载更多：服务端重复返回 messageId=2，必须去重
        intent.onLoadMore()
        waitUntil { self.model.messages.count == 3 }
        XCTAssertEqual(model.messages.map(\.messageId), [1, 2, 3])
        XCTAssertFalse(model.hasMore)

        // 详情：服务端权威字段回写列表
        intent.onOpenDetail(messageId: 1)
        waitUntil {
            if case .content? = self.model.detailState { return true }
            return false
        }
        guard case let .content(item)? = model.detailState else {
            return XCTFail("详情应加载成功")
        }
        XCTAssertEqual(item.title, "详情标题")
        XCTAssertEqual(model.messages.first?.title, "详情标题")

        // 单条已读：服务端确认后刷新未读数
        let unreadBefore = unreadCallCount
        intent.onMarkRead(messageId: 1)
        waitUntil { self.model.messages.first?.read == true }
        waitUntil { self.unreadCallCount > unreadBefore }

        // 全部已读：展示服务端影响行数
        intent.onMarkAllRead()
        waitUntil { self.model.toast == .readAll(1) }

        // 删除：从列表移除
        intent.onDelete(messageId: 1)
        waitUntil { !self.model.messages.contains(where: { $0.messageId == 1 }) }
        XCTAssertEqual(model.toast, .deleted)

        // deepLink 白名单
        intent.onOpenDeepLink("https://example.com/message/1")
        intent.onOpenDeepLink("javascript:alert(1)")
        XCTAssertEqual(opened.map(\.scheme), ["https"])
    }

    func testUnauthorizedFlowRoutesLogin() {
        StubURLProtocol.handler = { _ in
            .json(messageEnvelope(code: "100001", message: "缺少移动端鉴权头"), status: 401)
        }
        var screens: [MyMessageRouter.ScreenType] = []
        let cancellable = model.routerSubject.screen.sink { screens.append($0) }
        defer { cancellable.cancel() }

        intent.viewOnAppear()

        waitUntil { !screens.isEmpty }
        guard case .login = screens[0] else {
            return XCTFail("401 应跳登录页")
        }
        XCTAssertEqual(model.contentState, .loginRequired)
    }

    // MARK: - 服务端替身

    private func respond(_ request: URLRequest) -> StubURLProtocol.StubResponse {
        let path = request.url?.path ?? ""
        let method = request.httpMethod ?? "GET"
        let query = messageQueryItems(request.url)

        XCTAssertNil(request.value(forHTTPHeaderField: "X-Account-Id"), "App 不得自行发送 X-Account-Id")

        if path == "/api/mobile/message/v1/categories" {
            return .json(messageEnvelope(data: [messageCategoryJSON("VEHICLE", "车辆通知", unreadCount: 1),
                                                messageCategoryJSON("SYSTEM", "系统通知", unreadCount: 2)]))
        }
        if path == "/api/mobile/message/v1/unread-count" {
            unreadCallCount += 1
            return .json(messageEnvelope(data: messageUnreadPayload(total: 3, categories: [("VEHICLE", 1), ("SYSTEM", 2)])))
        }
        if path == "/api/mobile/message/v1/page" {
            if query["cursor"] == nil {
                return .json(messageEnvelope(data: messagePagePayload(items: [messageItemJSON(1), messageItemJSON(2)],
                                                                      nextCursor: "cursor-2")))
            }
            return .json(messageEnvelope(data: messagePagePayload(items: [messageItemJSON(2), messageItemJSON(3)])))
        }
        if path == "/api/mobile/message/v1/read-all" && method == "POST" {
            return .json(messageEnvelope(data: 1))
        }
        if path == "/api/mobile/message/v1/1" && method == "GET" {
            return .json(messageEnvelope(data: messageItemJSON(1, title: "详情标题")))
        }
        if path == "/api/mobile/message/v1/1/read" && method == "POST" {
            return .json(messageEnvelope())
        }
        if path == "/api/mobile/message/v1/1" && method == "DELETE" {
            return .json(messageEnvelope())
        }
        return .json(messageEnvelope(code: "100004", message: "记录不存在"))
    }

    // MARK: - 等待工具

    private func waitUntil(timeout: TimeInterval = 5,
                           file: StaticString = #filePath,
                           line: UInt = #line,
                           _ condition: @escaping () -> Bool) {
        let deadline = Date().addingTimeInterval(timeout)
        while Date() < deadline {
            if condition() { return }
            RunLoop.current.run(until: Date().addingTimeInterval(0.02))
        }
        XCTFail("等待条件超时", file: file, line: line)
    }
}
