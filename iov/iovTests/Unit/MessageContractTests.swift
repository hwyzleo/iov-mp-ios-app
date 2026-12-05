//
//  MessageContractTests.swift
//  iovTests
//
//  Created by CR IOS-APP-DSN-CR-022 on 2026/12/05.
//

import XCTest
import Alamofire
@testable import iov

/// TC-022-2 / TC-022-5 / TC-022-6 / TC-022-8：请求路径、方法、查询参数与错误面。
final class MessageContractTests: XCTestCase {

    private var service: RealMessageService!

    override func setUp() {
        super.setUp()
        AuthEnvironment.shared.sessionRepository.clearSession()
        StubURLProtocol.reset()
        TspManager.networkManagerProvider = { makeStubbedNetworkManager() }
        service = RealMessageService()
    }

    override func tearDown() {
        TspManager.networkManagerProvider = { NetworkManager.shared }
        StubURLProtocol.reset()
        service = nil
        super.tearDown()
    }

    // MARK: - 基础路径 / 请求头

    func testBasePathMatchesMobileContract() {
        XCTAssertEqual(TspApi.messageBasePath, "/api/mobile/message/v1")
        XCTAssertEqual(TspApi.messageDefaultPageSize, 20)
        XCTAssertEqual(TspApi.messageMaxPageSize, 50)
    }

    func testCategoriesRequestCarriesCommonHeadersAndNoAccountHeader() {
        StubURLProtocol.handler = { _ in .json(messageEnvelope(data: [messageCategoryJSON("SYSTEM", "系统通知")])) }

        let result = perform { service.categories(completion: $0) }

        XCTAssertEqual(try? result.get().count, 1)
        let request = StubURLProtocol.requests.first
        XCTAssertEqual(request?.httpMethod, "GET")
        XCTAssertEqual(request?.url?.path, "/api/mobile/message/v1/categories")
        XCTAssertEqual(request?.value(forHTTPHeaderField: "X-Client-Type"), "MOBILE")
        // 账号由 SGW 解析 CIAM Token 后透传，App 不得自行发送
        XCTAssertNil(request?.value(forHTTPHeaderField: "X-Account-Id"))
    }

    // MARK: - 游标分页

    func testPageQueryCarriesCursorPageSizeAndCategory() {
        StubURLProtocol.handler = { _ in .json(messageEnvelope(data: messagePagePayload(items: []))) }

        _ = perform {
            service.page(cursor: "cursor-1", pageSize: 20, categoryCode: "VEHICLE", completion: $0)
        }

        let request = StubURLProtocol.requests.first
        XCTAssertEqual(request?.httpMethod, "GET")
        XCTAssertEqual(request?.url?.path, "/api/mobile/message/v1/page")
        let query = messageQueryItems(request?.url)
        XCTAssertEqual(query["cursor"], "cursor-1")
        XCTAssertEqual(query["pageSize"], "20")
        XCTAssertEqual(query["categoryCode"], "VEHICLE")
    }

    func testFirstPageOmitsCursorAndCategory() {
        StubURLProtocol.handler = { _ in .json(messageEnvelope(data: messagePagePayload(items: []))) }

        _ = perform {
            service.page(cursor: "   ", pageSize: 20, categoryCode: " ", completion: $0)
        }

        let query = messageQueryItems(StubURLProtocol.requests.first?.url)
        XCTAssertNil(query["cursor"])
        XCTAssertNil(query["categoryCode"])
        XCTAssertEqual(query["pageSize"], "20")
    }

    func testPageSizeIsClampedToServerLimits() {
        StubURLProtocol.handler = { _ in .json(messageEnvelope(data: messagePagePayload(items: []))) }

        _ = perform { service.page(cursor: nil, pageSize: 500, categoryCode: nil, completion: $0) }
        XCTAssertEqual(messageQueryItems(StubURLProtocol.requests.first?.url)["pageSize"], "50")

        StubURLProtocol.reset()
        StubURLProtocol.handler = { _ in .json(messageEnvelope(data: messagePagePayload(items: []))) }
        _ = perform { service.page(cursor: nil, pageSize: 0, categoryCode: nil, completion: $0) }
        XCTAssertEqual(messageQueryItems(StubURLProtocol.requests.first?.url)["pageSize"], "1")
    }

    func testPageFiltersItemsWithoutMessageId() {
        let payload = messagePagePayload(items: [messageItemJSON(1),
                                                 messageItemJSON(0, title: "脏数据"),
                                                 messageItemJSON(2)],
                                         nextCursor: "c")
        StubURLProtocol.handler = { _ in .json(messageEnvelope(data: payload)) }

        let result = perform { service.page(cursor: nil, pageSize: 20, categoryCode: nil, completion: $0) }

        let page = try? result.get()
        XCTAssertEqual(page?.items.map(\.messageId), [1, 2])
        XCTAssertEqual(page?.nextCursor, "c")
    }

    // MARK: - 未读数 / 详情

    func testUnreadCountRequest() {
        StubURLProtocol.handler = {
            _ in .json(messageEnvelope(data: messageUnreadPayload(total: 5, categories: [("SYSTEM", 5)])))
        }

        let result = perform { service.unreadCount(completion: $0) }

        XCTAssertEqual(try? result.get().total, 5)
        XCTAssertEqual(StubURLProtocol.requests.first?.url?.path, "/api/mobile/message/v1/unread-count")
    }

    func testDetailUsesMessageIdPath() {
        StubURLProtocol.handler = { _ in .json(messageEnvelope(data: messageItemJSON(1001))) }

        let result = perform { service.detail(messageId: 1001, completion: $0) }

        XCTAssertEqual(try? result.get().messageId, 1001)
        let request = StubURLProtocol.requests.first
        XCTAssertEqual(request?.httpMethod, "GET")
        XCTAssertEqual(request?.url?.path, "/api/mobile/message/v1/1001")
    }

    func testDetailWithInvalidIdSkipsRequest() {
        let result = perform { service.detail(messageId: 0, completion: $0) }

        XCTAssertEqual(result.failureValue, .invalidArgument(nil))
        XCTAssertTrue(StubURLProtocol.requests.isEmpty)
    }

    // MARK: - 已读

    func testMarkReadUsesPostAndAcceptsEmptyData() {
        StubURLProtocol.handler = { _ in .json(messageEnvelope()) }

        let result = perform { service.markRead(messageId: 1001, completion: $0) }

        XCTAssertNoThrow(try result.get())
        let request = StubURLProtocol.requests.first
        XCTAssertEqual(request?.httpMethod, "POST")
        XCTAssertEqual(request?.url?.path, "/api/mobile/message/v1/1001/read")
    }

    func testMarkAllReadWithoutCategory() {
        StubURLProtocol.handler = { _ in .json(messageEnvelope(data: 3)) }

        let result = perform { service.markAllRead(categoryCode: nil, completion: $0) }

        XCTAssertEqual(try? result.get(), 3)
        let request = StubURLProtocol.requests.first
        XCTAssertEqual(request?.httpMethod, "POST")
        XCTAssertEqual(request?.url?.path, "/api/mobile/message/v1/read-all")
        XCTAssertNil(messageQueryItems(request?.url)["categoryCode"])
    }

    func testMarkAllReadCarriesCategoryInQuery() {
        StubURLProtocol.handler = { _ in .json(messageEnvelope(data: 1)) }

        let result = perform { service.markAllRead(categoryCode: "SYSTEM", completion: $0) }

        XCTAssertEqual(try? result.get(), 1)
        XCTAssertEqual(messageQueryItems(StubURLProtocol.requests.first?.url)["categoryCode"], "SYSTEM")
    }

    // MARK: - 删除

    func testDeleteUsesDeleteAndAcceptsEmptyData() {
        StubURLProtocol.handler = { _ in .json(messageEnvelope()) }

        let result = perform { service.delete(messageId: 1001, completion: $0) }

        XCTAssertNoThrow(try result.get())
        let request = StubURLProtocol.requests.first
        XCTAssertEqual(request?.httpMethod, "DELETE")
        XCTAssertEqual(request?.url?.path, "/api/mobile/message/v1/1001")
    }

    // MARK: - 错误面

    func testUnauthorizedIsClassifiedByHTTPStatus() {
        StubURLProtocol.handler = {
            _ in .json(messageEnvelope(code: "100001", message: "缺少移动端鉴权头"), status: 401)
        }

        let result = perform { service.categories(completion: $0) }

        XCTAssertEqual(result.failureValue, .unauthorized)
    }

    func testInvalidCursorIsInvalidArgument() {
        StubURLProtocol.handler = {
            _ in .json(messageEnvelope(code: "100001", message: "cursor 非法"))
        }

        let result = perform { service.page(cursor: "bad", pageSize: 20, categoryCode: nil, completion: $0) }

        XCTAssertEqual(result.failureValue, .invalidArgument("cursor 非法"))
    }

    func testRecordNotFound() {
        StubURLProtocol.handler = {
            _ in .json(messageEnvelope(code: "100004", message: "记录不存在"))
        }

        let result = perform { service.detail(messageId: 99, completion: $0) }

        XCTAssertEqual(result.failureValue, .notFound)
    }

    func testUnparsableBodyIsInvalidResponse() {
        StubURLProtocol.handler = { _ in
            StubURLProtocol.StubResponse(status: 500,
                                         body: Data("<html>oops</html>".utf8),
                                         headers: ["Content-Type": "text/html"])
        }

        let result = perform { service.unreadCount(completion: $0) }

        XCTAssertEqual(result.failureValue, .invalidResponse)
    }

    func testCategoriesFiltersEmptyCode() {
        StubURLProtocol.handler = {
            _ in .json(messageEnvelope(data: [messageCategoryJSON("", "脏数据"),
                                              messageCategoryJSON("SYSTEM", "系统通知")]))
        }

        let result = perform { service.categories(completion: $0) }

        XCTAssertEqual(try? result.get().map(\.code), ["SYSTEM"])
    }

    // MARK: - 工具

    private func perform<T>(_ action: (@escaping (Result<T, MessageError>) -> Void) -> Void) -> Result<T, MessageError> {
        let expectation = expectation(description: "message")
        var output: Result<T, MessageError>?
        let lock = NSLock()
        action { result in
            lock.lock()
            output = result
            lock.unlock()
            expectation.fulfill()
        }
        wait(for: [expectation], timeout: 3)
        return output ?? .failure(.invalidResponse)
    }
}

extension Result {
    var failureValue: Failure? {
        if case let .failure(error) = self { return error }
        return nil
    }
}
