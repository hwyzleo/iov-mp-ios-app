//
//  ExploreSearchContractTests.swift
//  iovTests
//
//  Created by CR IOS-APP-DSN-CR-031 on 2026/12/11.
//

import XCTest
import Alamofire
@testable import iov

/// TC-031-3：`GET /api/mobile/explore/v1/search` 请求契约与错误面。
final class ExploreSearchContractTests: XCTestCase {

    private var service: RealExploreService!

    override func setUp() {
        super.setUp()
        AuthEnvironment.shared.sessionRepository.clearSession()
        StubURLProtocol.reset()
        TspManager.networkManagerProvider = { makeStubbedNetworkManager() }
        service = RealExploreService()
    }

    override func tearDown() {
        TspManager.networkManagerProvider = { NetworkManager.shared }
        StubURLProtocol.reset()
        service = nil
        super.tearDown()
    }

    // MARK: - 请求构造

    func testSearchSendsKeywordAndFiveDomainPagingWithoutCursor() {
        StubURLProtocol.handler = { _ in
            .json(exploreEnvelope(data: exploreSearchPayload(keyword: "露营")))
        }

        let result = waitSearch(keyword: "露营",
                                pages: allFirstPages(),
                                sizes: allDefaultSizes())

        guard case .success(let search) = result else {
            return XCTFail("期望搜索成功，实际 \(result)")
        }
        XCTAssertEqual(search.keyword, "露营")

        guard let request = StubURLProtocol.requests.first else {
            return XCTFail("没有发出请求")
        }
        XCTAssertEqual(request.httpMethod, "GET")
        XCTAssertEqual(request.url?.path, "/api/mobile/explore/v1/search")

        let query = queryItems(of: request)
        XCTAssertEqual(query, [
            "keyword": "露营",
            "postsPage": "0", "postsSize": "10",
            "usersPage": "0", "usersSize": "10",
            "topicsPage": "0", "topicsSize": "10",
            "groupsPage": "0", "groupsSize": "10",
            "activitiesPage": "0", "activitiesSize": "10"
        ])
        XCTAssertNil(query["cursor"], "聚合搜索是分域页码分页，不得携带游标")
        XCTAssertNil(query["releaseId"], "搜索与发布版本无关")
        XCTAssertNil(query["componentId"], "搜索与组件无关")
    }

    func testOnlyRequestedDomainPagingIsSent() {
        StubURLProtocol.handler = { _ in
            .json(exploreEnvelope(data: exploreSearchPayload()))
        }

        _ = waitSearch(keyword: "露营", pages: [.posts: 2], sizes: [.posts: 20])

        let query = queryItems(of: StubURLProtocol.requests.first!)
        XCTAssertEqual(query, ["keyword": "露营", "postsPage": "2", "postsSize": "20"])
    }

    func testPageAndSizeAreClamped() {
        StubURLProtocol.handler = { _ in
            .json(exploreEnvelope(data: exploreSearchPayload()))
        }

        _ = waitSearch(keyword: "露营", pages: [.users: -2], sizes: [.users: 0])
        XCTAssertEqual(queryItems(of: StubURLProtocol.requests.first!),
                       ["keyword": "露营", "usersPage": "0", "usersSize": "1"])

        StubURLProtocol.reset()
        StubURLProtocol.handler = { _ in
            .json(exploreEnvelope(data: exploreSearchPayload()))
        }
        _ = waitSearch(keyword: "露营", pages: [.users: 1], sizes: [.users: 500])
        XCTAssertEqual(queryItems(of: StubURLProtocol.requests.first!),
                       ["keyword": "露营", "usersPage": "1", "usersSize": "50"])
    }

    func testKeywordIsTrimmedBeforeRequest() {
        StubURLProtocol.handler = { _ in
            .json(exploreEnvelope(data: exploreSearchPayload(keyword: "露营")))
        }

        _ = waitSearch(keyword: "  露营  ", pages: [:], sizes: [:])

        XCTAssertEqual(queryItems(of: StubURLProtocol.requests.first!)["keyword"], "露营")
    }

    // MARK: - 本地拦截

    func testBlankKeywordFailsLocallyWithoutRequest() {
        let result = waitSearch(keyword: "   ", pages: allFirstPages(), sizes: allDefaultSizes())
        guard case .failure(let failure) = result else {
            return XCTFail("空关键词必须本地拦截")
        }
        XCTAssertEqual(failure, .invalidArgument)
        XCTAssertTrue(StubURLProtocol.requests.isEmpty)
    }

    func testOverlongKeywordFailsLocallyWithoutRequest() {
        let keyword = String(repeating: "长", count: RealExploreService.searchKeywordMaxLength + 1)
        let result = waitSearch(keyword: keyword, pages: allFirstPages(), sizes: allDefaultSizes())
        guard case .failure(let failure) = result else {
            return XCTFail("超长关键词必须本地拦截")
        }
        XCTAssertEqual(failure, .invalidArgument)
        XCTAssertTrue(StubURLProtocol.requests.isEmpty)
    }

    // MARK: - 错误面

    func testInvalidArgumentBusinessCodeMapsToInvalidArgument() {
        StubURLProtocol.handler = { _ in
            .json(exploreEnvelope(data: nil, code: "105009"))
        }
        guard case .failure(let failure) = waitSearch(keyword: "露营", pages: [:], sizes: [:]) else {
            return XCTFail("105009 必须失败")
        }
        XCTAssertEqual(failure, .invalidArgument)
    }

    func testServiceUnavailableBusinessCodeMapsToServiceUnavailable() {
        StubURLProtocol.handler = { _ in
            .json(exploreEnvelope(data: nil, code: "105016"))
        }
        guard case .failure(let failure) = waitSearch(keyword: "露营", pages: [:], sizes: [:]) else {
            return XCTFail("105016 必须失败")
        }
        XCTAssertEqual(failure, .serviceUnavailable)
    }

    func testMissingDataIsInvalidResponse() {
        StubURLProtocol.handler = { _ in
            .json(exploreEnvelope(data: nil))
        }
        guard case .failure(let failure) = waitSearch(keyword: "露营", pages: [:], sizes: [:]) else {
            return XCTFail("缺 data 必须失败")
        }
        XCTAssertEqual(failure, .invalidResponse)
    }

    func testHTTPErrorMapsToInvalidResponse() {
        StubURLProtocol.handler = { _ in
            StubURLProtocol.StubResponse(status: 500, body: Data("<html>error</html>".utf8),
                                         headers: ["Content-Type": "text/html"])
        }
        guard case .failure(let failure) = waitSearch(keyword: "露营", pages: [:], sizes: [:]) else {
            return XCTFail("HTTP 500 必须失败")
        }
        XCTAssertEqual(failure, .invalidResponse)
    }

    func testTransportErrorClassification() {
        XCTAssertEqual(RealExploreService.mapTransportError(URLError(.notConnectedToInternet)), .network)
        XCTAssertEqual(RealExploreService.mapTransportError(NSError(domain: "NetworkAPIError", code: 0)), .invalidResponse)
        XCTAssertEqual(RealExploreService.mapBusinessCode("401001"), .unauthorized)
    }

    // MARK: - 辅助

    private func allFirstPages() -> [ExploreSearchDomain: Int] {
        var pages: [ExploreSearchDomain: Int] = [:]
        for domain in ExploreSearchDomain.allCases { pages[domain] = 0 }
        return pages
    }

    private func allDefaultSizes() -> [ExploreSearchDomain: Int] {
        var sizes: [ExploreSearchDomain: Int] = [:]
        for domain in ExploreSearchDomain.allCases { sizes[domain] = RealExploreService.searchPageSize }
        return sizes
    }

    private func queryItems(of request: URLRequest) -> [String: String] {
        let components = URLComponents(url: request.url!, resolvingAgainstBaseURL: false)
        return Dictionary(uniqueKeysWithValues: (components?.queryItems ?? []).map { ($0.name, $0.value ?? "") })
    }

    private func waitSearch(keyword: String,
                            pages: [ExploreSearchDomain: Int],
                            sizes: [ExploreSearchDomain: Int]) -> Result<ExploreSearchViewState, ExploreFailure> {
        let expectation = expectation(description: "search")
        var captured: Result<ExploreSearchViewState, ExploreFailure> = .failure(.unknown)
        service.search(keyword: keyword, pages: pages, sizes: sizes) { result in
            captured = result
            expectation.fulfill()
        }
        wait(for: [expectation], timeout: 5)
        return captured
    }
}
