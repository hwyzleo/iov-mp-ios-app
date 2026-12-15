//
//  CommunityFollowContractTests.swift
//  iovTests
//
//  Created by CR IOS-APP-DSN-CR-034 on 2026/12/12.
//

import XCTest
import Alamofire
@testable import iov

/// §42.8：关注 / 取关 / 粉丝 / 关注 / 主页的请求契约与错误面。
final class CommunityFollowContractTests: XCTestCase {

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

    // MARK: - 关注 / 取关

    func testFollowSendsPostWithTargetUserId() {
        StubURLProtocol.handler = { _ in .json(communityEnvelope(data: commFollowJSON(followed: true, followerCount: 21))) }

        let state = waitFollowResult(targetUserId: "  u-1  ", follow: true)

        XCTAssertEqual(state?.followed, true)
        XCTAssertEqual(state?.followerCount, 21)
        let request = StubURLProtocol.requests.first
        XCTAssertEqual(request?.httpMethod, "POST")
        XCTAssertEqual(request?.url?.path, "/api/mobile/comm/v1/follow")
        XCTAssertEqual(requestBody(request)?["targetUserId"] as? String, "u-1", "targetUserId 需去首尾空白")
    }

    func testUnfollowSendsDeleteWithQuery() {
        StubURLProtocol.handler = { _ in .json(communityEnvelope(data: commFollowJSON(followed: false, followerCount: 20))) }

        let state = waitFollowResult(targetUserId: "u/1 +a=b", follow: false)

        XCTAssertEqual(state?.followed, false)
        let request = StubURLProtocol.requests.first
        XCTAssertEqual(request?.httpMethod, "DELETE")
        let absolute = request?.url?.absoluteString ?? ""
        XCTAssertTrue(absolute.contains("/api/mobile/comm/v1/follow?targetUserId=u%2F1%20%2Ba%3Db"),
                      "服务端为 query 参数，userId 必须严格百分号编码：\(absolute)")
    }

    func testBlankTargetSkipsRequest() {
        let follow = waitFollowResultWithoutRequest(targetUserId: "   ", follow: true)

        guard case .failure(.invalidArgument) = follow else {
            return XCTFail("空 targetUserId 必须本地拦截")
        }
        XCTAssertTrue(StubURLProtocol.requests.isEmpty, "本地拦截零请求")
    }

    func testFollowFailureMapsBusinessCodes() {
        StubURLProtocol.handler = { _ in .json(communityEnvelope(data: nil, code: "104018")) }

        let result = waitFollowResultWithoutRequest(targetUserId: "u-1", follow: true)

        guard case .failure(.forbidden) = result else {
            return XCTFail("104018（拉黑关系）应归 forbidden")
        }
    }

    func testFollowSelfIsInvalidArgument() {
        StubURLProtocol.handler = { _ in .json(communityEnvelope(data: nil, code: "104015")) }

        let result = waitFollowResultWithoutRequest(targetUserId: "u-1", follow: true)

        guard case .failure(.invalidArgument) = result else {
            return XCTFail("104015（不能对自己操作）应归 invalidArgument")
        }
    }

    func testFollowSuccessWithoutDataIsInvalidResponse() {
        StubURLProtocol.handler = { _ in .json(communityEnvelope(data: nil)) }

        let result = waitFollowResultWithoutRequest(targetUserId: "u-1", follow: true)

        guard case .failure(.invalidResponse) = result else {
            return XCTFail("成功码但缺 data 必须按响应异常")
        }
    }

    func testFollowAuthenticatedWithPublicHeaders() {
        StubURLProtocol.handler = { _ in .json(communityEnvelope(data: commFollowJSON())) }

        _ = waitFollowResult(targetUserId: "u-1", follow: true)

        let request = StubURLProtocol.requests.first
        XCTAssertNotNil(request?.value(forHTTPHeaderField: "X-Client-Id"), "写操作经 tspHeaders 统一注入公共头")
        XCTAssertNil(request?.value(forHTTPHeaderField: "X-Account-Id"), "App 不自行拼账号")
    }

    // MARK: - 粉丝 / 关注列表

    func testFollowersSendsPathAndPaging() {
        StubURLProtocol.handler = { _ in
            .json(communityEnvelope(data: commUserRefPageJSON(items: [commUserRefJSON(userId: "u-2", followed: true)],
                                                              total: 21,
                                                              page: 0,
                                                              size: 20)))
        }

        let state = waitFollowPage(userId: "user-1", followers: true, page: 0, size: 20)

        XCTAssertEqual(state?.items.map(\.userId), ["u-2"])
        XCTAssertEqual(state?.items.first?.followed, true)
        XCTAssertTrue(state?.hasMore == true)
        let request = StubURLProtocol.requests.first
        XCTAssertEqual(request?.httpMethod, "GET")
        XCTAssertEqual(request?.url?.path, "/api/mobile/comm/v1/user/user-1/followers")
        XCTAssertEqual(query(request), ["page": "0", "size": "20"])
        XCTAssertNil(request?.value(forHTTPHeaderField: "Authorization"), "匿名浏览列表不带凭证")
    }

    func testFollowingSendsPathAndPaging() {
        StubURLProtocol.handler = { _ in .json(communityEnvelope(data: commUserRefPageJSON(items: []))) }

        _ = waitFollowPage(userId: "user/1", followers: false, page: 2, size: 20)

        let request = StubURLProtocol.requests.first
        let absolute = request?.url?.absoluteString ?? ""
        XCTAssertTrue(absolute.contains("/api/mobile/comm/v1/user/user%2F1/following"),
                      "路径段 / 必须编码，不得改变路由层级：\(absolute)")
        XCTAssertEqual(query(request), ["page": "2", "size": "20"])
    }

    func testFollowPageClampsPaging() {
        StubURLProtocol.handler = { _ in .json(communityEnvelope(data: commUserRefPageJSON(items: []))) }

        _ = waitFollowPage(userId: "user-1", followers: true, page: -3, size: 0)

        XCTAssertEqual(query(StubURLProtocol.requests.first), ["page": "0", "size": "1"],
                       "page ≥ 0、size ≥ 1 钳制")
    }

    func testFollowPageMissingUserIdSkipsRequest() {
        let expectation = expectation(description: "followers")
        var output: Result<CommunityFollowPageViewState, CommunityFailure>?
        service.loadFollowers(userId: "   ", page: 0, size: 20) { result in
            output = result
            expectation.fulfill()
        }
        wait(for: [expectation], timeout: 1)

        guard case .failure(.invalidArgument) = output else {
            return XCTFail("缺 userId 必须本地拦截")
        }
        XCTAssertTrue(StubURLProtocol.requests.isEmpty)
    }

    func testFollowPageUnauthorizedMapsSessionExpiry() {
        StubURLProtocol.handler = { _ in .json(communityEnvelope(data: nil, code: "104012")) }

        let result = waitFollowPageResult(userId: "user-1", followers: true, page: 0, size: 20)

        guard case .failure(.unauthorized) = result else {
            return XCTFail("104012 应归 unauthorized")
        }
    }

    // MARK: - 他人主页

    func testProfileSendsPathAndMapsNicknameAvatar() {
        var payload = commProfileJSON(userId: "user-1", isSelf: false, followed: true)
        payload["nickname"] = "车友"
        payload["avatarUrl"] = "https://cdn.example.com/p.png"
        StubURLProtocol.handler = { _ in .json(communityEnvelope(data: payload)) }

        let state = waitProfile(userId: "user-1")

        XCTAssertEqual(state?.nickname, "车友")
        XCTAssertNotNil(state?.avatarURL)
        XCTAssertEqual(state?.followed, true)
        XCTAssertEqual(state?.profileVisible, true)
        let request = StubURLProtocol.requests.first
        XCTAssertEqual(request?.httpMethod, "GET")
        XCTAssertEqual(request?.url?.path, "/api/mobile/comm/v1/user/user-1/profile")
    }

    func testProfileInvisibleIsSuccessFactNotPageError() {
        StubURLProtocol.handler = { _ in .json(communityEnvelope(data: nil, code: "104002")) }

        let result = waitProfileResult(userId: "user-1")

        guard case let .success(state) = result else {
            return XCTFail("104002 应按「主页不可见」事实降级，而不是页面级错误")
        }
        XCTAssertFalse(state.profileVisible)
        XCTAssertEqual(state.followerCount, 0)
        XCTAssertFalse(state.showsFollowButton)
    }

    func testProfileBlockedIsAlsoInvisible() {
        StubURLProtocol.handler = { _ in .json(communityEnvelope(data: nil, code: "104018")) }

        let result = waitProfileResult(userId: "user-1")

        guard case let .success(state) = result else {
            return XCTFail("104018（拉黑关系）同样按不可见降级")
        }
        XCTAssertFalse(state.profileVisible)
    }

    func testProfileServerErrorIsPageFailure() {
        StubURLProtocol.handler = { _ in .json(communityEnvelope(data: nil, code: "104017")) }

        let result = waitProfileResult(userId: "user-1")

        guard case .failure(.serviceUnavailable) = result else {
            return XCTFail("104017 应归 serviceUnavailable")
        }
    }

    func testProfileHTTP500IsServiceUnavailable() {
        // 真实 5xx 不会带成功码：以未登记业务码 + HTTP 500 验证状态码优先分类
        StubURLProtocol.handler = { _ in .json(communityEnvelope(data: nil, code: "104999"), status: 500) }

        let result = waitProfileResult(userId: "user-1")

        guard case .failure(.serviceUnavailable) = result else {
            return XCTFail("HTTP 500 应归 serviceUnavailable")
        }
    }

    func testProfileSuccessfulCodeWithHTTP500IsResponseAnomaly() {
        StubURLProtocol.handler = { _ in .json(communityEnvelope(data: nil, code: "000000"), status: 500) }

        let result = waitProfileResult(userId: "user-1")

        guard case .failure(.invalidResponse) = result else {
            return XCTFail("成功码 + 缺 data 必须按响应异常处理（不复用错误码猜测）")
        }
    }

    func testProfileMissingUserIdSkipsRequest() {
        let result = waitProfileResult(userId: "  ")

        guard case .failure(.invalidArgument) = result else {
            return XCTFail("缺 userId 必须本地拦截")
        }
        XCTAssertTrue(StubURLProtocol.requests.isEmpty)
    }

    // MARK: - Helpers

    private func requestBody(_ request: URLRequest?) -> [String: Any]? {
        guard let request = request else { return nil }
        if let body = request.httpBody {
            return try? JSONSerialization.jsonObject(with: body) as? [String: Any]
        }
        guard let stream = request.httpBodyStream else { return nil }
        stream.open()
        defer { stream.close() }
        var data = Data()
        let bufferSize = 1024
        let buffer = UnsafeMutablePointer<UInt8>.allocate(capacity: bufferSize)
        defer { buffer.deallocate() }
        while stream.hasBytesAvailable {
            let read = stream.read(buffer, maxLength: bufferSize)
            if read <= 0 { break }
            data.append(buffer, count: read)
        }
        return try? JSONSerialization.jsonObject(with: data) as? [String: Any]
    }

    private func query(_ request: URLRequest?) -> [String: String] {
        guard let url = request?.url,
              let components = URLComponents(url: url, resolvingAgainstBaseURL: false) else {
            return [:]
        }
        return Dictionary(uniqueKeysWithValues: (components.queryItems ?? []).map { ($0.name, $0.value ?? "") })
    }

    private func waitFollowResult(targetUserId: String,
                                  follow: Bool) -> CommunityFollowResultViewState? {
        switch waitFollowResultWithoutRequest(targetUserId: targetUserId, follow: follow) {
        case let .success(state):
            return state
        case .failure:
            return nil
        }
    }

    private func waitFollowResultWithoutRequest(targetUserId: String,
                                                follow: Bool) -> Result<CommunityFollowResultViewState, CommunityFailure> {
        let expectation = expectation(description: "follow")
        var output: Result<CommunityFollowResultViewState, CommunityFailure>?
        let completion: (Result<CommunityFollowResultViewState, CommunityFailure>) -> Void = { result in
            output = result
            expectation.fulfill()
        }
        if follow {
            service.follow(targetUserId: targetUserId, completion: completion)
        } else {
            service.unfollow(targetUserId: targetUserId, completion: completion)
        }
        wait(for: [expectation], timeout: 2)
        return output ?? .failure(.unknown)
    }

    private func waitFollowPage(userId: String,
                                followers: Bool,
                                page: Int,
                                size: Int) -> CommunityFollowPageViewState? {
        switch waitFollowPageResult(userId: userId, followers: followers, page: page, size: size) {
        case let .success(state):
            return state
        case .failure:
            return nil
        }
    }

    private func waitFollowPageResult(userId: String,
                                      followers: Bool,
                                      page: Int,
                                      size: Int) -> Result<CommunityFollowPageViewState, CommunityFailure> {
        let expectation = expectation(description: "follow page")
        var output: Result<CommunityFollowPageViewState, CommunityFailure>?
        let completion: (Result<CommunityFollowPageViewState, CommunityFailure>) -> Void = { result in
            output = result
            expectation.fulfill()
        }
        if followers {
            service.loadFollowers(userId: userId, page: page, size: size, completion: completion)
        } else {
            service.loadFollowing(userId: userId, page: page, size: size, completion: completion)
        }
        wait(for: [expectation], timeout: 2)
        return output ?? .failure(.unknown)
    }

    private func waitProfile(userId: String) -> CommunityUserProfileViewState? {
        switch waitProfileResult(userId: userId) {
        case let .success(state):
            return state
        case .failure:
            return nil
        }
    }

    private func waitProfileResult(userId: String) -> Result<CommunityUserProfileViewState, CommunityFailure> {
        let expectation = expectation(description: "profile")
        var output: Result<CommunityUserProfileViewState, CommunityFailure>?
        service.profile(userId: userId) { result in
            output = result
            expectation.fulfill()
        }
        wait(for: [expectation], timeout: 2)
        return output ?? .failure(.unknown)
    }
}
