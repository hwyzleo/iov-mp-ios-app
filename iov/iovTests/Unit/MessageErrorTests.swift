//
//  MessageErrorTests.swift
//  iovTests
//
//  Created by CR IOS-APP-DSN-CR-022 on 2026/12/05.
//

import XCTest
@testable import iov

/// TC-022-8：错误分类映射（HTTP 401 / 100001 / 100004 / 解码 / 网络）。
final class MessageErrorTests: XCTestCase {

    func testUnauthorizedWinsOverBusinessCode() {
        let error = MessageError.from(statusCode: 401, code: "100001", message: "缺少移动端鉴权头")

        XCTAssertEqual(error, .unauthorized)
        XCTAssertTrue(error.requiresLogin)
        XCTAssertFalse(error.isRetryable)
        XCTAssertEqual(error.messageKey, "message_error_unauthorized")
    }

    func testInvalidCursorIsInvalidArgumentOverHTTP200() {
        let error = MessageError.from(statusCode: 200, code: "100001", message: "cursor 非法")

        XCTAssertEqual(error, .invalidArgument("cursor 非法"))
        XCTAssertTrue(error.isInvalidCursor)
        XCTAssertFalse(error.requiresLogin)
        XCTAssertFalse(error.isRetryable)
        XCTAssertEqual(error.serverMessage, "cursor 非法")
    }

    func testInvalidArgumentOverHTTP400() {
        let error = MessageError.from(statusCode: 400, code: "100001", message: "参数校验失败")

        XCTAssertEqual(error, .invalidArgument("参数校验失败"))
        XCTAssertTrue(error.isInvalidCursor)
    }

    func testNotFound() {
        let error = MessageError.from(statusCode: 200, code: "100004", message: "记录不存在")

        XCTAssertEqual(error, .notFound)
        XCTAssertFalse(error.isInvalidCursor)
        XCTAssertEqual(error.messageKey, "message_error_not_found")
    }

    func testUnknownBusinessCodeFallsBackToOther() {
        let error = MessageError.from(statusCode: 200, code: "100999", message: "服务端细节")

        XCTAssertEqual(error, .other(code: "100999", message: "服务端细节"))
        XCTAssertTrue(error.isRetryable)
        XCTAssertEqual(error.serverMessage, "服务端细节")
        XCTAssertEqual(error.messageKey, "message_error_default")
    }

    func testSuccessCodeTreatedAsInvalidResponse() {
        XCTAssertEqual(MessageError.from(statusCode: 200, code: "000000"), .invalidResponse)
        XCTAssertEqual(MessageError.from(statusCode: 200, code: ""), .invalidResponse)
    }

    func testNetworkErrorClassification() {
        let network = NSError(domain: NSURLErrorDomain, code: NSURLErrorNotConnectedToInternet)
        XCTAssertEqual(MessageError.from(error: network), .network)

        let decode = NSError(domain: "NetworkAPIError", code: 0)
        XCTAssertEqual(MessageError.from(error: decode), .invalidResponse)

        XCTAssertEqual(MessageError.from(error: MessageError.notFound), .notFound)
    }

    func testMessageKeysAreStable() {
        let errors: [MessageError] = [.unauthorized, .invalidArgument(nil), .notFound,
                                      .network, .invalidResponse, .other(code: "", message: nil)]
        let keys = errors.map(\.messageKey)

        XCTAssertEqual(Set(keys).count, errors.count)
        XCTAssertTrue(keys.allSatisfy { $0.hasPrefix("message_error_") })
    }
}
