//
//  PointsFlowIntegrationTests.swift
//  iovTests
//
//  Created by CR IOS-APP-DSN-CR-024 on 2026/12/06.
//

import XCTest
@testable import iov

/// TC-024-6：全链路集成
/// MVI Intent → RealPointsService → TspApi → StubURLProtocol → DTO → 页面状态。
final class PointsFlowIntegrationTests: XCTestCase {

    override func setUp() {
        super.setUp()
        AuthEnvironment.shared.sessionRepository.clearSession()
        StubURLProtocol.reset()
    }

    override func tearDown() {
        StubURLProtocol.reset()
        super.tearDown()
    }

    // MARK: - 我的积分

    func testAccountLoadsEndToEnd() {
        StubURLProtocol.handler = { _ in
            .json(pointsEnvelope(data: pointsAccountJSON(balance: 57,
                                                         totalEarned: 100,
                                                         totalConsumed: 43,
                                                         status: "ENABLED")))
        }
        let expiry = PointsSessionExpirySpy()
        let model = MyPointsModel()
        let intent = MyPointsIntent(model: model,
                                    service: RealPointsService(api: makeStubbedDependencies().pointsAPI),
                                    sessionExpiryHandler: { expiry.handle() })

        intent.viewOnAppear()
        waitUntil { model.contentState == .content }

        XCTAssertEqual(model.account?.balance, 57)
        XCTAssertEqual(model.account?.totalEarned, 100)
        XCTAssertEqual(model.account?.totalConsumed, 43)
        XCTAssertEqual(StubURLProtocol.requests.first?.url?.path, "/api/mobile/points/v1/accounts/my")
        XCTAssertEqual(expiry.count, 0)
    }

    func testAccountNotFoundShowsZeroWithoutError() {
        StubURLProtocol.handler = {
            _ in .json(pointsEnvelope(code: "107005", message: "积分账户不存在"), status: 404)
        }
        let expiry = PointsSessionExpirySpy()
        let model = MyPointsModel()
        let intent = MyPointsIntent(model: model,
                                    service: RealPointsService(api: makeStubbedDependencies().pointsAPI),
                                    sessionExpiryHandler: { expiry.handle() })

        intent.viewOnAppear()
        waitUntil { model.contentState == .content }

        XCTAssertNil(model.account)
        XCTAssertEqual(expiry.count, 0)
    }

    func testAccountUnauthorizedTriggersSessionExpiry() {
        StubURLProtocol.handler = {
            _ in .json(pointsEnvelope(code: "107011", message: "请先登录"), status: 401)
        }
        let expiry = PointsSessionExpirySpy()
        let model = MyPointsModel()
        let intent = MyPointsIntent(model: model,
                                    service: RealPointsService(api: makeStubbedDependencies().pointsAPI),
                                    sessionExpiryHandler: { expiry.handle() })

        intent.viewOnAppear()
        waitUntil { model.contentState == .error(.unauthorized) }

        XCTAssertEqual(expiry.count, 1)
    }

    func testAccountUnavailableShowsRetryableError() {
        StubURLProtocol.handler = {
            _ in .json(pointsEnvelope(code: "107009", message: "积分服务暂不可用"), status: 503)
        }
        let model = MyPointsModel()
        let intent = MyPointsIntent(model: model,
                                    service: RealPointsService(api: makeStubbedDependencies().pointsAPI),
                                    sessionExpiryHandler: {})

        intent.viewOnAppear()
        waitUntil { model.contentState == .error(.temporarilyUnavailable) }

        if case let .error(failure) = model.contentState {
            XCTAssertTrue(failure.isRetryable)
        } else {
            XCTFail("应展示可重试错误态")
        }
    }

    // MARK: - 积分明细

    func testLedgerLoadsEndToEndWithPageAndDirection() {
        StubURLProtocol.handler = { request in
            let query = self.pointsQueryItems(request.url)
            if query["direction"] == "CONSUME" {
                return .json(pointsEnvelope(data: pointsPagePayload(items: [pointsLedgerJSON(ledgerId: "consume-1",
                                                                                             direction: "CONSUME",
                                                                                             amount: 5,
                                                                                             balanceAfter: 95)],
                                                                     total: 1,
                                                                     page: 0,
                                                                     size: 10)))
            }
            return .json(pointsEnvelope(data: pointsPagePayload(items: [pointsLedgerJSON(ledgerId: "earn-1")],
                                                                 total: 1,
                                                                 page: 0,
                                                                 size: 10)))
        }
        let expiry = PointsSessionExpirySpy()
        let model = MyPointsLedgerModel()
        let intent = MyPointsLedgerIntent(model: model,
                                          service: RealPointsService(api: makeStubbedDependencies().pointsAPI),
                                          sessionExpiryHandler: { expiry.handle() })

        intent.viewOnAppear()
        waitUntil { model.contentState == .content }
        XCTAssertEqual(model.items.map(\.ledgerId), ["earn-1"])
        XCTAssertEqual(StubURLProtocol.requests.first?.url?.path, "/api/mobile/points/v1/accounts/my/ledgers")

        intent.onSelectDirection(.consume)
        waitUntil { model.selectedDirection == .consume && model.items.map(\.ledgerId) == ["consume-1"] }

        let lastRequest = StubURLProtocol.requests.last
        let query = pointsQueryItems(lastRequest?.url)
        XCTAssertEqual(query["direction"], "CONSUME")
        XCTAssertEqual(query["page"], "0")
        XCTAssertEqual(query["size"], "10")
        XCTAssertEqual(expiry.count, 0)
    }

    func testLedgerLoadMoreUsesNextPageAndDeduplicates() {
        StubURLProtocol.handler = { request in
            let query = self.pointsQueryItems(request.url)
            if query["page"] == "1" {
                return .json(pointsEnvelope(data: pointsPagePayload(items: [pointsLedgerJSON(ledgerId: "b"),
                                                                             pointsLedgerJSON(ledgerId: "c")],
                                                                     total: 15,
                                                                     page: 1,
                                                                     size: 10)))
            }
            return .json(pointsEnvelope(data: pointsPagePayload(items: [pointsLedgerJSON(ledgerId: "a"),
                                                                         pointsLedgerJSON(ledgerId: "b")],
                                                                 total: 15,
                                                                 page: 0,
                                                                 size: 10)))
        }

        let model = MyPointsLedgerModel()
        let intent = MyPointsLedgerIntent(model: model,
                                          service: RealPointsService(api: makeStubbedDependencies().pointsAPI),
                                          sessionExpiryHandler: {})

        intent.viewOnAppear()
        waitUntil { model.contentState == .content }
        XCTAssertTrue(model.hasMore)

        intent.onLoadMore()
        waitUntil { model.items.map(\.ledgerId) == ["a", "b", "c"] }

        XCTAssertEqual(StubURLProtocol.requests.last?.url?.path, "/api/mobile/points/v1/accounts/my/ledgers")
        XCTAssertEqual(pointsQueryItems(StubURLProtocol.requests.last?.url)["page"], "1")
    }

    func testLedgerUnauthorizedTriggersSessionExpiry() {
        StubURLProtocol.handler = {
            _ in .json(pointsEnvelope(code: "107011", message: "请先登录"), status: 401)
        }
        let expiry = PointsSessionExpirySpy()
        let model = MyPointsLedgerModel()
        let intent = MyPointsLedgerIntent(model: model,
                                          service: RealPointsService(api: makeStubbedDependencies().pointsAPI),
                                          sessionExpiryHandler: { expiry.handle() })

        intent.viewOnAppear()
        waitUntil { model.contentState == .error(.unauthorized) }

        XCTAssertEqual(expiry.count, 1)
    }

    // MARK: - 工具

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

    private func waitUntil(timeout: TimeInterval = 3,
                           file: StaticString = #filePath,
                           line: UInt = #line,
                           _ condition: () -> Bool) {
        let deadline = Date().addingTimeInterval(timeout)
        while Date() < deadline {
            if condition() { return }
            RunLoop.current.run(until: Date().addingTimeInterval(0.01))
        }
        XCTFail("等待条件超时", file: file, line: line)
    }
}
