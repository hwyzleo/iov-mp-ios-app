//
//  MyPostsContractTests.swift
//  iovTests
//
//  Created by CR IOS-APP-DSN-CR-033 on 2026/12/11.
//

import XCTest
import Alamofire
@testable import iov

/// CR-033：用户帖子分页请求契约（路径 / 参数 / userId 编码 / 错误面）。
final class MyPostsContractTests: XCTestCase {

    private var service: RealCommunityService!

    override func setUp() {
        super.setUp()
        AuthEnvironment.shared.sessionRepository.clearSession()
        StubURLProtocol.reset()
        TspManager.networkManagerProvider = { makeStubbedNetworkManager() }
        service = RealCommunityService()
    }

    override func tearDown() {
        TspManager.networkManagerProvider = { NetworkManager.shared }
        StubURLProtocol.reset()
        service = nil
        super.tearDown()
    }

    // MARK: - 请求契约

    func testUserPostsSendsPathAndPaging() {
        StubURLProtocol.handler = { _ in
            .json(communityEnvelope(data: [
                "items": [self.postJSON("p1")],
                "total": 21,
                "page": 0,
                "size": 20
            ]))
        }

        let state = waitUserPosts(userId: "user-1", page: 0, size: 20)

        XCTAssertEqual(state?.items.map(\.postId), ["p1"])
        XCTAssertEqual(state?.userId, "user-1")
        XCTAssertEqual(state?.total, 21)

        let request = StubURLProtocol.requests.first
        XCTAssertEqual(request?.httpMethod, "GET")
        XCTAssertEqual(request?.url?.path, "/api/mobile/comm/v1/user/user-1/posts")
        XCTAssertEqual(query(request), ["page": "0", "size": "20"])
        XCTAssertNil(request?.value(forHTTPHeaderField: "Authorization"), "匿名浏览不带凭证")
    }

    func testUserIdSeparatorIsPercentEncoded() {
        StubURLProtocol.handler = { _ in
            .json(communityEnvelope(data: ["items": [], "total": 0, "page": 0, "size": 20]))
        }

        _ = waitUserPosts(userId: "user/1 +a=b", page: 0, size: 20)

        let absolute = StubURLProtocol.requests.first?.url?.absoluteString ?? ""
        XCTAssertTrue(absolute.contains("/user/user%2F1%20%2Ba%3Db/posts"),
                      "userId 中的 / 空格 + = 必须编码，不得改变路由层级：\(absolute)")
    }

    func testUserIdIsTrimmedBeforeRequest() {
        StubURLProtocol.handler = { _ in
            .json(communityEnvelope(data: ["items": [], "total": 0, "page": 0, "size": 20]))
        }

        _ = waitUserPosts(userId: "  user-1  ", page: 0, size: 20)

        XCTAssertEqual(StubURLProtocol.requests.first?.url?.path, "/api/mobile/comm/v1/user/user-1/posts")
    }

    func testBlankUserIdSkipsRequest() {
        let result = waitUserPostsResult(userId: "   ", page: 0, size: 20)

        XCTAssertEqual(result.failureValue, .invalidArgument)
        XCTAssertTrue(StubURLProtocol.requests.isEmpty, "缺 userId 零请求")
    }

    func testNegativePageAndZeroSizeAreClamped() {
        StubURLProtocol.handler = { _ in
            .json(communityEnvelope(data: ["items": [], "total": 0, "page": 0, "size": 1]))
        }

        _ = waitUserPosts(userId: "user-1", page: -3, size: 0)

        XCTAssertEqual(query(StubURLProtocol.requests.first), ["page": "0", "size": "1"])
    }

    // MARK: - 错误面

    func testUnauthorizedIsClassifiedByHTTPStatus() {
        StubURLProtocol.handler = { _ in
            .json(communityEnvelope(data: nil, code: "701304"), status: 401)
        }

        XCTAssertEqual(waitUserPostsResult(userId: "user-1", page: 0, size: 20).failureValue,
                       .unauthorized)
    }

    func testBusinessCodesAreClassified() {
        StubURLProtocol.handler = { _ in .json(communityEnvelope(data: nil, code: "104017")) }
        XCTAssertEqual(waitUserPostsResult(userId: "user-1", page: 0, size: 20).failureValue,
                       .serviceUnavailable)

        StubURLProtocol.reset()
        StubURLProtocol.handler = { _ in .json(communityEnvelope(data: nil, code: "104031")) }
        XCTAssertEqual(waitUserPostsResult(userId: "user-1", page: 0, size: 20).failureValue,
                       .forbidden)

        StubURLProtocol.reset()
        StubURLProtocol.handler = { _ in .json(communityEnvelope(data: nil, code: "104999")) }
        XCTAssertEqual(waitUserPostsResult(userId: "user-1", page: 0, size: 20).failureValue,
                       .unknown, "未登记业务码不猜语义")
    }

    func testSuccessWithoutDataIsInvalidResponse() {
        StubURLProtocol.handler = { _ in .json(communityEnvelope(data: nil)) }

        XCTAssertEqual(waitUserPostsResult(userId: "user-1", page: 0, size: 20).failureValue,
                       .invalidResponse)
    }

    func testSuccessEnvelopeMapsPage() {
        StubURLProtocol.handler = { _ in
            .json(communityEnvelope(data: [
                "items": [self.postJSON("p1"), self.postJSON("p2")],
                "total": 3,
                "page": 0,
                "size": 2
            ]))
        }

        let state = waitUserPosts(userId: "user-1", page: 0, size: 2)

        XCTAssertEqual(state?.items.map(\.postId), ["p1", "p2"])
        XCTAssertEqual(state?.hasMore, true, "(0 + 1) * 2 < 3")
    }

    // MARK: - Helpers

    private func postJSON(_ postId: String) -> [String: Any] {
        return [
            "postId": postId,
            "userId": "u1",
            "content": "正文-\(postId)",
            "images": ["https://cdn.example.com/\(postId).png"],
            "topics": [],
            "stat": ["likeCount": 1, "commentCount": 0, "viewCount": 5],
            "createdAt": "2026-12-11T08:00:00Z"
        ]
    }

    private func query(_ request: URLRequest?) -> [String: String] {
        guard let url = request?.url,
              let components = URLComponents(url: url, resolvingAgainstBaseURL: false) else {
            return [:]
        }
        return Dictionary(uniqueKeysWithValues: (components.queryItems ?? []).map { ($0.name, $0.value ?? "") })
    }

    private func waitUserPosts(userId: String,
                               page: Int,
                               size: Int) -> CommunityUserPostsViewState? {
        switch waitUserPostsResult(userId: userId, page: page, size: size) {
        case let .success(state):
            return state
        case .failure:
            return nil
        }
    }

    private func waitUserPostsResult(userId: String,
                                     page: Int,
                                     size: Int) -> Result<CommunityUserPostsViewState, CommunityFailure> {
        let expectation = expectation(description: "user posts")
        var output: Result<CommunityUserPostsViewState, CommunityFailure>?
        let lock = NSLock()
        service.loadUserPosts(userId: userId, page: page, size: size) { result in
            lock.lock()
            output = result
            lock.unlock()
            expectation.fulfill()
        }
        wait(for: [expectation], timeout: 3)
        return output ?? .failure(.invalidResponse)
    }
}

// MARK: - Result 便捷读取

private extension Result where Failure == CommunityFailure {
    var failureValue: CommunityFailure? {
        if case let .failure(failure) = self { return failure }
        return nil
    }
}
