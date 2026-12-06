//
//  CommContractTests.swift
//  iovTests
//
//  Created by CR IOS-APP-DSN-CR-023 on 2026/12/06.
//
//  TC-023-2 / TC-023-3（IOS-APP-DSN-CR-023 §7）：请求契约与错误映射。
//

import XCTest
import Alamofire
@testable import iov

final class CommContractTests: XCTestCase {

    private var service: RealCommunityProfileService!

    override func setUp() {
        super.setUp()
        AuthEnvironment.shared.sessionRepository.clearSession()
        StubURLProtocol.reset()
        TspManager.networkManagerProvider = { makeStubbedNetworkManager() }
        service = RealCommunityProfileService()
    }

    override func tearDown() {
        TspManager.networkManagerProvider = { NetworkManager.shared }
        StubURLProtocol.reset()
        service = nil
        super.tearDown()
    }

    // MARK: - 基础路径

    func testBasePathMatchesMobileContract() {
        XCTAssertEqual(TspApi.commBasePath, "/api/mobile/comm/v1")
    }

    func testProfileRequestCarriesCommonHeadersAndNoAccountHeader() {
        StubURLProtocol.handler = { _ in .json(commEnvelope(data: commProfileJSON())) }

        let result = perform { service.profile(userId: "user-1", completion: $0) }

        XCTAssertEqual(try? result.get().postCount, 3)

        let request = StubURLProtocol.requests.first
        XCTAssertEqual(request?.httpMethod, "GET")
        XCTAssertEqual(request?.url?.path, "/api/mobile/comm/v1/user/user-1/profile")
        XCTAssertEqual(request?.value(forHTTPHeaderField: "X-Client-Type"), "MOBILE")
        XCTAssertNotNil(request?.value(forHTTPHeaderField: "X-Device-Id"))
        // 账号由 SGW 解析 CIAM Token 后透传，App 不得自行发送
        XCTAssertNil(request?.value(forHTTPHeaderField: "X-Account-Id"))
    }

    func testUserIdIsTrimmedBeforeRequest() {
        StubURLProtocol.handler = { _ in .json(commEnvelope(data: commProfileJSON())) }

        _ = perform { service.profile(userId: "  user-1  ", completion: $0) }

        XCTAssertEqual(StubURLProtocol.requests.first?.url?.path, "/api/mobile/comm/v1/user/user-1/profile")
    }

    func testUserIdSeparatorIsPercentEncoded() {
        StubURLProtocol.handler = { _ in .json(commEnvelope(data: commProfileJSON())) }

        _ = perform { service.profile(userId: "user/1", completion: $0) }

        let absolute = StubURLProtocol.requests.first?.url?.absoluteString ?? ""
        XCTAssertTrue(absolute.contains("/user/user%2F1/profile"), "userId 中的 / 必须编码，不得改变路由层级：\(absolute)")
    }

    func testBlankUserIdSkipsRequest() {
        let result = perform { service.profile(userId: "   ", completion: $0) }

        XCTAssertEqual(result.failureValue, .invalidResponse)
        XCTAssertTrue(StubURLProtocol.requests.isEmpty)
    }

    // MARK: - 错误面

    func testUnauthorizedIsClassifiedByHTTPStatus() {
        StubURLProtocol.handler = { _ in
            .json(commEnvelope(code: "104002", message: "未登录"), status: 401)
        }

        let result = perform { service.profile(userId: "user-1", completion: $0) }

        XCTAssertEqual(result.failureValue, .unauthorized)
    }

    func testBusinessCodeIsNotLeakedAsUnknownMapping() {
        StubURLProtocol.handler = { _ in
            .json(commEnvelope(code: "104003", message: "用户不存在"))
        }

        let result = perform { service.profile(userId: "user-1", completion: $0) }

        XCTAssertEqual(result.failureValue, .unknown)
    }

    func testSuccessWithoutDataIsInvalidResponse() {
        StubURLProtocol.handler = { _ in .json(commEnvelope()) }

        let result = perform { service.profile(userId: "user-1", completion: $0) }

        XCTAssertEqual(result.failureValue, .invalidResponse)
    }

    func testUnparsableBodyIsInvalidResponse() {
        StubURLProtocol.handler = { _ in
            StubURLProtocol.StubResponse(status: 500,
                                         body: Data("<html>oops</html>".utf8),
                                         headers: ["Content-Type": "text/html"])
        }

        let result = perform { service.profile(userId: "user-1", completion: $0) }

        XCTAssertEqual(result.failureValue, .invalidResponse)
    }

    // MARK: - 分类入口（纯函数）

    func testStatusCodeClassification() {
        XCTAssertEqual(CommProfileError.from(statusCode: 401, code: "104002"), .unauthorized)
        XCTAssertEqual(CommProfileError.from(statusCode: 200, code: "000000"), .invalidResponse)
        XCTAssertEqual(CommProfileError.from(statusCode: 200, code: nil), .invalidResponse)
        XCTAssertEqual(CommProfileError.from(statusCode: 200, code: "104018"), .unknown)
        XCTAssertEqual(CommProfileError.from(statusCode: 500, code: ""), .invalidResponse)
    }

    func testErrorClassification() {
        XCTAssertEqual(CommProfileError.from(error: AuthError.sessionExpired), .unauthorized)
        XCTAssertEqual(CommProfileError.from(error: AuthError.tokenRefreshFailed), .unknown)
        XCTAssertEqual(CommProfileError.from(error: NSError(domain: NSURLErrorDomain, code: -1009)), .network)
        XCTAssertEqual(CommProfileError.from(error: NSError(domain: "NetworkAPIError", code: 0)), .invalidResponse)
        XCTAssertEqual(CommProfileError.from(error: CommProfileError.network), .network)
    }

    // MARK: - 工具

    private func perform<T>(_ action: (@escaping (Result<T, CommProfileError>) -> Void) -> Void) -> Result<T, CommProfileError> {
        let expectation = expectation(description: "comm profile")
        var output: Result<T, CommProfileError>?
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
