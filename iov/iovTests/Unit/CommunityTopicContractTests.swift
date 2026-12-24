//
//  CommunityTopicContractTests.swift
//  iovTests
//
//  Created by CR IOS-APP-DSN-CR-040 on 2026/12/23.
//

import XCTest
@testable import iov

/// §48.2 / §48.3 / §48.7：`GET /api/mobile/comm/v1/topic` 请求契约、分页参数钳制与服务层映射。
final class CommunityTopicContractTests: XCTestCase {

    private var service: RealCommunityService!

    override func setUp() {
        super.setUp()
        AuthEnvironment.shared.sessionRepository.clearSession()
        StubURLProtocol.reset()
        service = RealCommunityService(api: makeStubbedDependencies().communityAPI)
    }

    override func tearDown() {
        StubURLProtocol.reset()
        service = nil
        super.tearDown()
    }

    // MARK: - 请求契约

    func testTopicsUsesGetAndBasePathWithPaging() {
        StubURLProtocol.handler = { _ in
            .json(communityEnvelope(data: communityTopicPageJSON([
                communityTopicJSON("t-1", name: "汽车", postCount: 12, top: true)
            ], total: 1, page: 0, size: 20)))
        }

        let page = waitLoadTopics(page: 0, size: 20)

        XCTAssertEqual(page?.items.count, 1)
        let request = StubURLProtocol.requests.first
        XCTAssertEqual(request?.httpMethod, "GET")
        XCTAssertEqual(request?.url?.path, "/api/mobile/comm/v1/topic")
        let query = queryItems(request)
        XCTAssertEqual(query["page"], "0")
        XCTAssertEqual(query["size"], "20")
        XCTAssertNil(query["keyword"], "话题接口无关键词搜索参数")
        XCTAssertNil(query["cursor"], "物理分页不带游标")
    }

    func testTopicsClampsNegativePageAndZeroSize() {
        StubURLProtocol.handler = { _ in
            .json(communityEnvelope(data: communityTopicPageJSON([], total: 0, page: 0, size: 1)))
        }

        _ = waitLoadTopics(page: -3, size: 0)

        let query = queryItems(StubURLProtocol.requests.first)
        XCTAssertEqual(query["page"], "0", "page 下限钳到 0")
        XCTAssertEqual(query["size"], "1", "size 下限钳到 1")
    }

    // MARK: - 映射与分页

    func testTopicsMapsPayloadAndHasMore() {
        StubURLProtocol.handler = { _ in
            .json(communityEnvelope(data: communityTopicPageJSON([
                communityTopicJSON("t-1", name: "汽车", postCount: "12", top: "true",
                                   icon: "https://cdn.example.com/i.png"),
                communityTopicJSON("t-2", name: "自驾", postCount: 0, top: false,
                                   icon: "not a url")
            ], total: 45, page: 0, size: 20)))
        }

        let page = waitLoadTopics(page: 0, size: 20)

        XCTAssertEqual(page?.items.map { $0.topicId }, ["t-1", "t-2"])
        XCTAssertEqual(page?.items.first?.name, "汽车")
        XCTAssertEqual(page?.items.first?.postCount, 12)
        XCTAssertEqual(page?.items.first?.top, true)
        XCTAssertEqual(page?.items.first?.iconURL?.absoluteString, "https://cdn.example.com/i.png")
        XCTAssertNil(page?.items.last?.iconURL, "非法 icon URL 丢弃")
        XCTAssertEqual(page?.items.last?.postCount, 0)
        XCTAssertEqual(page?.total, 45)
        XCTAssertEqual(page?.page, 0)
        XCTAssertEqual(page?.size, 20)
        XCTAssertTrue(page?.hasMore ?? false)
    }

    func testTopicsSuccessWithoutDataIsInvalidResponse() {
        StubURLProtocol.handler = { _ in .json(communityEnvelope(data: nil)) }

        XCTAssertEqual(waitLoadTopicsFailure(page: 0, size: 20), .invalidResponse)
    }

    // MARK: - 错误面

    func testTopicsMapsUnauthorizedHttp401() {
        StubURLProtocol.handler = { _ in
            .json(communityEnvelope(data: nil, code: "100001"), status: 401)
        }
        XCTAssertEqual(waitLoadTopicsFailure(page: 0, size: 20), .unauthorized)
    }

    func testTopicsMapsBusinessCodes() {
        StubURLProtocol.handler = { _ in .json(communityEnvelope(data: nil, code: "104011")) }
        XCTAssertEqual(waitLoadTopicsFailure(page: 0, size: 20), .invalidArgument)

        StubURLProtocol.reset()
        StubURLProtocol.handler = { _ in .json(communityEnvelope(data: nil, code: "104000")) }
        XCTAssertEqual(waitLoadTopicsFailure(page: 0, size: 20), .notFound)
    }

    func testTopicsMapsServerError() {
        StubURLProtocol.handler = { _ in .json(communityEnvelope(data: nil, code: "104000"), status: 500) }
        XCTAssertEqual(waitLoadTopicsFailure(page: 0, size: 20), .serviceUnavailable)
    }

    func testTopicsMapsTransportAndDecodeErrors() {
        XCTAssertEqual(CommunityFailure.from(error: URLError(.timedOut)), .network)
        XCTAssertEqual(CommunityFailure.from(error: NSError(domain: "NetworkAPIError", code: 1)),
                       .invalidResponse)
    }

    // MARK: - Helpers

    private func waitLoadTopics(page: Int, size: Int) -> CommunityTopicPageViewState? {
        let expectation = expectation(description: "loadTopics")
        var value: CommunityTopicPageViewState?
        service.loadTopics(page: page, size: size) { result in
            if case let .success(page) = result { value = page }
            expectation.fulfill()
        }
        wait(for: [expectation], timeout: 3)
        return value
    }

    private func waitLoadTopicsFailure(page: Int, size: Int) -> CommunityFailure? {
        let expectation = expectation(description: "loadTopics failure")
        var failure: CommunityFailure?
        service.loadTopics(page: page, size: size) { result in
            if case let .failure(value) = result { failure = value }
            expectation.fulfill()
        }
        wait(for: [expectation], timeout: 3)
        return failure
    }

    private func queryItems(_ request: URLRequest?) -> [String: String] {
        guard let url = request?.url,
              let components = URLComponents(url: url, resolvingAgainstBaseURL: false),
              let items = components.queryItems else { return [:] }
        var result: [String: String] = [:]
        for item in items {
            result[item.name] = item.value ?? ""
        }
        return result
    }
}
