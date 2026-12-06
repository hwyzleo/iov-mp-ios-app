//
//  PointsContractTests.swift
//  iovTests
//
//  Created by CR IOS-APP-DSN-CR-024 on 2026/12/06.
//

import XCTest
import Alamofire
@testable import iov

/// TC-024-2：请求路径 / 查询参数 / 分页钳位 / 错误面（HTTP 401、107000~107011）。
final class PointsContractTests: XCTestCase {

    private var service: RealPointsService!

    override func setUp() {
        super.setUp()
        AuthEnvironment.shared.sessionRepository.clearSession()
        StubURLProtocol.reset()
        TspManager.networkManagerProvider = { makeStubbedNetworkManager() }
        service = RealPointsService()
    }

    override func tearDown() {
        TspManager.networkManagerProvider = { NetworkManager.shared }
        StubURLProtocol.reset()
        service = nil
        super.tearDown()
    }

    // MARK: - 基础路径 / 请求头

    func testBasePathAndPagingConstantsMatchServer() {
        XCTAssertEqual(TspApi.pointsBasePath, "/api/mobile/points/v1")
        XCTAssertEqual(TspApi.pointsDefaultPageSize, 10)
        XCTAssertEqual(TspApi.pointsMaxPageSize, 50)
    }

    func testAccountRequestCarriesCommonHeadersAndNoAccountHeader() {
        StubURLProtocol.handler = { _ in .json(pointsEnvelope(data: pointsAccountJSON())) }

        let result = perform { service.account(completion: $0) }

        XCTAssertNotNil(try? result.get())
        let request = StubURLProtocol.requests.first
        XCTAssertEqual(request?.httpMethod, "GET")
        XCTAssertEqual(request?.url?.path, "/api/mobile/points/v1/accounts/my")
        XCTAssertEqual(request?.value(forHTTPHeaderField: "X-Client-Type"), "MOBILE")
        XCTAssertNil(request?.value(forHTTPHeaderField: "X-Account-Id"), "账号由服务端从登录上下文取")
        XCTAssertTrue(pointsQueryItems(request?.url).isEmpty)
    }

    // MARK: - 流水查询参数

    func testLedgersQueryCarriesDirectionPageAndSize() {
        StubURLProtocol.handler = { _ in .json(pointsEnvelope(data: pointsPagePayload(items: []))) }

        _ = perform {
            service.ledgers(direction: .consumeRefund, page: 2, size: 10, completion: $0)
        }

        let request = StubURLProtocol.requests.first
        XCTAssertEqual(request?.httpMethod, "GET")
        XCTAssertEqual(request?.url?.path, "/api/mobile/points/v1/accounts/my/ledgers")
        let query = pointsQueryItems(request?.url)
        XCTAssertEqual(query["direction"], "CONSUME_REFUND")
        XCTAssertEqual(query["page"], "2")
        XCTAssertEqual(query["size"], "10")
    }

    func testAllDirectionOmitsDirectionQuery() {
        StubURLProtocol.handler = { _ in .json(pointsEnvelope(data: pointsPagePayload(items: []))) }

        _ = perform { service.ledgers(direction: nil, page: 0, size: 10, completion: $0) }

        let query = pointsQueryItems(StubURLProtocol.requests.first?.url)
        XCTAssertNil(query["direction"])
        XCTAssertEqual(query["page"], "0")
        XCTAssertEqual(query["size"], "10")
    }

    func testPagingIsClampedToServerLimits() {
        StubURLProtocol.handler = { _ in .json(pointsEnvelope(data: pointsPagePayload(items: []))) }

        _ = perform { service.ledgers(direction: nil, page: -3, size: 500, completion: $0) }
        var query = pointsQueryItems(StubURLProtocol.requests.first?.url)
        XCTAssertEqual(query["page"], "0")
        XCTAssertEqual(query["size"], "50")

        StubURLProtocol.reset()
        StubURLProtocol.handler = { _ in .json(pointsEnvelope(data: pointsPagePayload(items: []))) }
        _ = perform { service.ledgers(direction: nil, page: 0, size: 0, completion: $0) }
        query = pointsQueryItems(StubURLProtocol.requests.first?.url)
        XCTAssertEqual(query["size"], "1")
    }

    func testLedgersFilterInvalidLedgerIds() {
        let payload = pointsPagePayload(items: [pointsLedgerJSON(ledgerId: "a"),
                                                pointsLedgerJSON(ledgerId: "  "),
                                                pointsLedgerJSON(ledgerId: "b")],
                                        total: 3)
        StubURLProtocol.handler = { _ in .json(pointsEnvelope(data: payload)) }

        let result = perform { service.ledgers(direction: nil, page: 0, size: 10, completion: $0) }

        XCTAssertEqual(try? result.get().items.map(\.ledgerId), ["a", "b"])
    }

    // MARK: - 账户错误面

    func testAccountMissingReturnsAccountNotFound() {
        StubURLProtocol.handler = {
            _ in .json(pointsEnvelope(code: "107005", message: "积分账户不存在"), status: 404)
        }

        let result = perform { service.account(completion: $0) }

        XCTAssertEqual(result.failureValue, .accountNotFound)
        XCTAssertEqual(result.failureValue?.isAccountNotFound, true)
        XCTAssertFalse(result.failureValue?.isRetryable ?? true)
    }

    func testAccountUnauthorizedMapsToUnauthorized() {
        StubURLProtocol.handler = {
            _ in .json(pointsEnvelope(code: "107011", message: "请先登录"), status: 401)
        }

        let result = perform { service.account(completion: $0) }

        XCTAssertEqual(result.failureValue, .unauthorized)
        XCTAssertTrue(result.failureValue?.requiresLogin ?? false)
    }

    func testAccountInvalidArgument() {
        StubURLProtocol.handler = {
            _ in .json(pointsEnvelope(code: "107000", message: "参数不合法"), status: 400)
        }

        let result = perform { service.account(completion: $0) }

        XCTAssertEqual(result.failureValue, .invalidArgument("参数不合法"))
    }

    func testAccountFrozen() {
        StubURLProtocol.handler = {
            _ in .json(pointsEnvelope(code: "107006", message: "积分账户已冻结"), status: 409)
        }

        let result = perform { service.account(completion: $0) }

        XCTAssertEqual(result.failureValue, .accountFrozen)
    }

    func testAccountTemporarilyUnavailable() {
        StubURLProtocol.handler = {
            _ in .json(pointsEnvelope(code: "107009", message: "积分服务暂不可用"), status: 503)
        }

        let result = perform { service.account(completion: $0) }

        XCTAssertEqual(result.failureValue, .temporarilyUnavailable)
        XCTAssertTrue(result.failureValue?.isRetryable ?? false)
    }

    func testAccountInsufficientBalanceIsClassified() {
        StubURLProtocol.handler = {
            _ in .json(pointsEnvelope(code: "107004", message: "积分余额不足"), status: 409)
        }

        let result = perform { service.account(completion: $0) }

        XCTAssertEqual(result.failureValue, .insufficientBalance)
    }

    func testUnknownCodeFallsBackToOtherWithoutExposingRawCode() {
        StubURLProtocol.handler = {
            _ in .json(pointsEnvelope(code: "107012", message: "无权限"), status: 403)
        }

        let result = perform { service.account(completion: $0) }

        XCTAssertEqual(result.failureValue, .other(code: "107012", message: "无权限"))
        XCTAssertEqual(result.failureValue?.messageKey, "points_error_default")
    }

    func testSuccessWithoutDataIsInvalidResponse() {
        StubURLProtocol.handler = { _ in .json(pointsEnvelope()) }

        let result = perform { service.account(completion: $0) }

        XCTAssertEqual(result.failureValue, .invalidResponse)
    }

    func testMalformedBodyIsInvalidResponseNotNetwork() {
        StubURLProtocol.handler = {
            _ in StubURLProtocol.StubResponse(status: 500,
                                             body: Data("<html>oops</html>".utf8),
                                             headers: ["Content-Type": "text/html"])
        }

        let result = perform { service.account(completion: $0) }

        XCTAssertEqual(result.failureValue, .invalidResponse)
    }

    // MARK: - 流水错误面

    func testLedgersUnauthorized() {
        StubURLProtocol.handler = {
            _ in .json(pointsEnvelope(code: "107011", message: "请先登录"), status: 401)
        }

        let result = perform { service.ledgers(direction: nil, page: 0, size: 10, completion: $0) }

        XCTAssertEqual(result.failureValue, .unauthorized)
    }

    func testLedgersSuccessWithoutDataIsInvalidResponse() {
        StubURLProtocol.handler = { _ in .json(pointsEnvelope()) }

        let result = perform { service.ledgers(direction: nil, page: 0, size: 10, completion: $0) }

        XCTAssertEqual(result.failureValue, .invalidResponse)
    }

    // MARK: - 工具

    private func perform<T>(_ action: (@escaping (Result<T, PointsError>) -> Void) -> Void) -> Result<T, PointsError> {
        let expectation = expectation(description: "points")
        var output: Result<T, PointsError>?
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

    private func pointsQueryItems(_ url: URL?) -> [String: String] {
        guard let url = url,
              let components = URLComponents(url: url, resolvingAgainstBaseURL: false),
              let items = components.queryItems else { return [:] }
        var result: [String: String] = [:]
        for item in items {
            result[item.name] = item.value ?? ""
        }
        return result
    }
}
