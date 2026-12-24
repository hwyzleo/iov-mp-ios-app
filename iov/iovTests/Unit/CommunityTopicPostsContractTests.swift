//
//  CommunityTopicPostsContractTests.swift
//  iovTests
//
//  Created by CR IOS-APP-DSN-CR-041 on 2026/12/24.
//

import XCTest
@testable import iov

/// §49.2 / §49.3 / §49.7：`GET /api/mobile/comm/v1/topic/{topicId}/posts` 请求契约、
/// 路径严格编码、分页参数钳制、服务层映射与错误面、空 topicId 本地拦截。
final class CommunityTopicPostsContractTests: XCTestCase {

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

    func testTopicPostsUsesGetPercentEncodedPathAndPaging() {
        StubURLProtocol.handler = { _ in
            .json(communityEnvelope(data: communityPage([
                communityPostWithTopicRefs("p-1", topics: ["汽车"],
                                           topicRefs: [["topicId": "t/1 2", "name": "汽车"]])
            ], total: 1, page: 0, size: 20)))
        }

        let page = waitLoadTopicPosts(topicId: "t/1 2", page: 0, size: 20)

        XCTAssertEqual(page?.items.map(\.id), ["p-1"])
        let request = StubURLProtocol.requests.first
        XCTAssertEqual(request?.httpMethod, "GET")
        XCTAssertEqual(URLComponents(url: request!.url!, resolvingAgainstBaseURL: false)?.percentEncodedPath,
                       "/api/mobile/comm/v1/topic/t%2F1%202/posts")
        let query = queryItems(request)
        XCTAssertEqual(query["page"], "0")
        XCTAssertEqual(query["size"], "20")
        XCTAssertNil(query["cursor"], "物理分页不带游标")
    }

    func testTopicPostsClampsNegativePageAndZeroSize() {
        StubURLProtocol.handler = { _ in
            .json(communityEnvelope(data: communityPage([], total: 0, page: 0, size: 1)))
        }

        _ = waitLoadTopicPosts(topicId: "t-1", page: -3, size: 0)

        let query = queryItems(StubURLProtocol.requests.first)
        XCTAssertEqual(query["page"], "0", "page 下限钳到 0")
        XCTAssertEqual(query["size"], "1", "size 下限钳到 1")
    }

    func testEmptyTopicIdIsRejectedLocallyWithoutRequest() {
        XCTAssertEqual(waitLoadTopicPostsFailure(topicId: "   ", page: 0, size: 20), .invalidArgument)
        XCTAssertTrue(StubURLProtocol.requests.isEmpty, "空 topicId 本地拦截，零请求")
    }

    // MARK: - 映射与分页

    func testTopicPostsMapsPayloadWithTopicRefsAndHasMore() {
        StubURLProtocol.handler = { _ in
            .json(communityEnvelope(data: communityPage([
                communityPostWithTopicRefs("p-1", topics: ["汽车"],
                                           topicRefs: [["topicId": "t-1", "name": "汽车"]]),
                ["postId": "", "content": "缺 id 的脏条目"],
                communityPostWithTopicRefs("p-2", topics: ["自驾"], topicRefs: [])
            ], total: 45, page: 0, size: 20)))
        }

        let page = waitLoadTopicPosts(topicId: "t-1", page: 0, size: 20)

        XCTAssertEqual(page?.topicId, "t-1")
        XCTAssertEqual(page?.items.map(\.id), ["p-1", "p-2"], "缺 postId 条目被丢弃")
        XCTAssertEqual(page?.items.first?.topicRefs.map(\.topicId), ["t-1"])
        XCTAssertTrue(page?.items.first?.topicRefs.first?.name == "汽车")
        XCTAssertEqual(page?.total, 45)
        XCTAssertEqual(page?.page, 0)
        XCTAssertEqual(page?.size, 20)
        XCTAssertTrue(page?.hasMore ?? false, "(0+1)*20 < 45")
    }

    func testTopicPostsLastPageHasNoMore() {
        StubURLProtocol.handler = { _ in
            .json(communityEnvelope(data: communityPage([
                communityPostWithTopicRefs("p-3", topics: [], topicRefs: [])
            ], total: 45, page: 2, size: 20)))
        }

        let page = waitLoadTopicPosts(topicId: "t-1", page: 2, size: 20)

        XCTAssertEqual(page?.page, 2)
        XCTAssertFalse(page?.hasMore ?? true, "(2+1)*20 = 60 不小于 45")
    }

    func testTopicPostsHasMoreGuardsOverflow() {
        let state = CommunityViewStateMapper.mapTopicPosts(
            CommPageDTO<CommPostDTO>(items: [], total: Int64(Int.max), page: Int.max, size: 20),
            topicId: "t-1"
        )
        XCTAssertFalse(state.hasMore, "页码乘法溢出按无更多处理")

        let zeroSize = CommunityViewStateMapper.mapTopicPosts(
            CommPageDTO<CommPostDTO>(items: [], total: 100, page: 0, size: 0),
            topicId: "t-1"
        )
        XCTAssertFalse(zeroSize.hasMore, "size 为 0 不无限翻页")
    }

    func testTopicPostsSuccessWithoutDataIsInvalidResponse() {
        StubURLProtocol.handler = { _ in .json(communityEnvelope(data: nil)) }

        XCTAssertEqual(waitLoadTopicPostsFailure(topicId: "t-1", page: 0, size: 20), .invalidResponse)
    }

    // MARK: - 错误面

    func testTopicPostsMapsUnauthorizedHttp401() {
        StubURLProtocol.handler = { _ in
            .json(communityEnvelope(data: nil, code: "100001"), status: 401)
        }
        XCTAssertEqual(waitLoadTopicPostsFailure(topicId: "t-1", page: 0, size: 20), .unauthorized)
    }

    func testTopicPostsMapsBusinessCodes() {
        StubURLProtocol.handler = { _ in .json(communityEnvelope(data: nil, code: "104011")) }
        XCTAssertEqual(waitLoadTopicPostsFailure(topicId: "t-1", page: 0, size: 20), .invalidArgument)

        StubURLProtocol.reset()
        StubURLProtocol.handler = { _ in .json(communityEnvelope(data: nil, code: "104000")) }
        XCTAssertEqual(waitLoadTopicPostsFailure(topicId: "t-1", page: 0, size: 20), .notFound)
    }

    func testTopicPostsMapsServerError() {
        StubURLProtocol.handler = { _ in .json(communityEnvelope(data: nil, code: "104000"), status: 500) }
        XCTAssertEqual(waitLoadTopicPostsFailure(topicId: "t-1", page: 0, size: 20), .serviceUnavailable)
    }

    // MARK: - Helpers

    private func waitLoadTopicPosts(topicId: String, page: Int, size: Int) -> CommunityTopicPostsViewState? {
        let expectation = expectation(description: "loadTopicPosts")
        var value: CommunityTopicPostsViewState?
        service.loadTopicPosts(topicId: topicId, page: page, size: size) { result in
            if case let .success(state) = result { value = state }
            expectation.fulfill()
        }
        wait(for: [expectation], timeout: 3)
        return value
    }

    private func waitLoadTopicPostsFailure(topicId: String, page: Int, size: Int) -> CommunityFailure? {
        let expectation = expectation(description: "loadTopicPosts failure")
        var failure: CommunityFailure?
        service.loadTopicPosts(topicId: topicId, page: page, size: size) { result in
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
