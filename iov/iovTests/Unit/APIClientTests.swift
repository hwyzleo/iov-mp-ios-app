//
//  APIClientTests.swift
//  iovTests
//
//  Created by CR IOS-APP-DSN-CR-036 on 2026/12/22.
//

import XCTest
import Alamofire
@testable import iov

/// IOS-APP-DSN-CR-036：APIClient 统一承载 token 注入 / 刷新编排 / 元信息 / 条件 GET / 直传 / 日志脱敏
final class APIClientTests: XCTestCase {

    override func setUp() {
        super.setUp()
        AuthEnvironment.shared.sessionRepository.clearSession()
        StubURLProtocol.reset()
    }

    override func tearDown() {
        AuthEnvironment.shared.sessionRepository.clearSession()
        StubURLProtocol.reset()
        super.tearDown()
    }

    // MARK: - Token 注入与公共头

    func testStandardRequestInjectsAuthorizationAndPublicHeaders() async throws {
        try? AuthEnvironment.shared.sessionRepository.saveSession(makeSession(accessToken: "access-token-9", expiresIn: 3600))
        StubURLProtocol.handler = { _ in .json(tspEnvelope()) }

        let api = AuthAPI(client: makeStubbedAPIClient())
        let result = await api.logout()

        if case let .failure(error) = result {
            return XCTFail("请求应成功：\(error)")
        }
        let request = try XCTUnwrap(StubURLProtocol.requests.first)
        XCTAssertEqual(request.httpMethod, "POST")
        XCTAssertEqual(request.url?.path, "/api/mobile/auth/v1/logout")
        XCTAssertEqual(request.value(forHTTPHeaderField: "Authorization"), "Bearer access-token-9")
        XCTAssertEqual(request.value(forHTTPHeaderField: "X-Client-Type"), "MOBILE")
        XCTAssertNotNil(request.value(forHTTPHeaderField: "X-Client-Id"))
        XCTAssertNotNil(request.value(forHTTPHeaderField: "X-Device-Id"))
    }

    func testRefreshTokenEndpointSkipsAuthorizationAndUsesBaseHeaders() async throws {
        try? AuthEnvironment.shared.sessionRepository.saveSession(makeSession(accessToken: "access-token-9", expiresIn: 3600))
        StubURLProtocol.handler = { _ in .json(tspEnvelope(code: "000000", data: [
            "userId": "user-1",
            "newUser": false,
            "sessionId": "session-2",
            "accessToken": "access-token-2",
            "accessTokenTtl": 3600,
            "refreshToken": "refresh-token-2"
        ])) }

        let api = AuthAPI(client: makeStubbedAPIClient())
        _ = await api.refreshToken(refreshToken: "refresh-token-1")

        let request = try XCTUnwrap(StubURLProtocol.requests.first)
        XCTAssertEqual(request.url?.path, "/api/mobile/auth/v1/token/refresh")
        XCTAssertNil(request.value(forHTTPHeaderField: "Authorization"), "刷新请求不得携带 Authorization")
        XCTAssertEqual(request.value(forHTTPHeaderField: "X-Client-Type"), "MOBILE")
        let body = try XCTUnwrap(request.avatarTestJSONBody())
        XCTAssertEqual(body["refreshToken"] as? String, "refresh-token-1")
    }

    // MARK: - 元信息响应

    func testMetadataRequestPreservesStatusCodeAndHeaders() async throws {
        try? AuthEnvironment.shared.sessionRepository.saveSession(makeSession(expiresIn: 3600))
        StubURLProtocol.handler = { _ in
            .json(RemoteControlFixtures.envelope(data: RemoteControlFixtures.operationPayload()),
                  status: 200,
                  headers: ["Content-Type": "application/json", "X-Trace-Id": "trace-1"])
        }

        let api = RemoteControlAPI(client: makeStubbedAPIClient())
        let result = await api.queryRemoteOperation(operationId: "RMT01J8ZQ4M8W7K3D5F6G7H8J9K0")

        guard case let .success(envelope) = result else {
            return XCTFail("元信息请求应成功")
        }
        XCTAssertEqual(envelope.statusCode, 200)
        XCTAssertEqual(envelope.headerValue("X-Trace-Id"), "trace-1")
        XCTAssertEqual(envelope.envelope.data?.parsedState, .succeeded)
    }

    // MARK: - 条件 GET

    func testConditionalGetHandles304AndForwardsIfNoneMatch() async throws {
        try? AuthEnvironment.shared.sessionRepository.saveSession(makeSession(expiresIn: 3600))
        StubURLProtocol.handler = { _ in
            StubURLProtocol.StubResponse(status: 304, body: Data(), headers: ["ETag": "\"release-1\""])
        }

        let api = ExploreAPI(client: makeStubbedAPIClient())
        let result = await api.getExploreCurrentPage(channelCode: "recommend", pageSize: 10, ifNoneMatch: "\"release-0\"")

        guard case let .success(outcome) = result else {
            return XCTFail("条件 GET 应成功")
        }
        guard case let .notModified(etag) = outcome else {
            return XCTFail("304 应解析为 notModified")
        }
        XCTAssertEqual(etag, "\"release-1\"")
        let request = try XCTUnwrap(StubURLProtocol.requests.first)
        XCTAssertEqual(request.httpMethod, "GET")
        XCTAssertEqual(request.value(forHTTPHeaderField: "If-None-Match"), "\"release-0\"")
        XCTAssertEqual(request.url?.path, "/api/mobile/explore/v1/pages/current")
    }

    // MARK: - 预签名二进制直传

    func testPutBinaryUsesAbsoluteURLWithoutAuthHeaders() async throws {
        try? AuthEnvironment.shared.sessionRepository.saveSession(makeSession(expiresIn: 3600))
        StubURLProtocol.handler = { _ in .empty(status: 200) }

        let api = CommunityAPI(client: makeStubbedAPIClient())
        let result = await api.commImagePutBinary(url: "https://cos.example.com/upload/path?sig=abc",
                                                  data: Data([1, 2, 3]),
                                                  contentType: "image/jpeg")

        guard case let .success(status) = result else {
            return XCTFail("直传应返回状态码")
        }
        XCTAssertEqual(status, 200)
        let request = try XCTUnwrap(StubURLProtocol.requests.first)
        XCTAssertEqual(request.httpMethod, "PUT")
        XCTAssertEqual(request.url?.host, "cos.example.com")
        XCTAssertEqual(request.url?.path, "/upload/path")
        XCTAssertEqual(request.url?.query, "sig=abc")
        XCTAssertEqual(request.value(forHTTPHeaderField: "Content-Type"), "image/jpeg")
        XCTAssertNil(request.value(forHTTPHeaderField: "Authorization"), "直传不得携带业务凭证")
        XCTAssertNil(request.value(forHTTPHeaderField: "X-Client-Id"))
    }

    // MARK: - Token 刷新编排（复用单飞协调器）

    func testEnsureTokenValidTriggersSingleFlightRefreshWhenExpiring() async throws {
        let credentialStore = FakeCredentialStore()
        credentialStore.stored = makeSession(accessToken: "access-token-1", expiresIn: 100)
        let repository = AuthSessionRepository(credentialStore: credentialStore,
                                               legacyStore: FakeLegacyCredentialStore())
        StubURLProtocol.handler = { request in
            if request.url?.path == "/api/mobile/auth/v1/token/refresh" {
                return .json(tspEnvelope(code: "000000", data: [
                    "userId": "user-1",
                    "newUser": false,
                    "sessionId": "session-2",
                    "accessToken": "access-token-2",
                    "accessTokenTtl": 3600,
                    "refreshToken": "refresh-token-2"
                ]))
            }
            return .json(tspEnvelope())
        }
        let refreshAPI = AuthAPI(client: makeStubbedAPIClient())
        let coordinator = TokenRefreshCoordinator(repository: repository,
                                                  refresher: StubbedTokenRefresher(api: refreshAPI),
                                                  onSessionExpired: {})
        let client = APIClient(networkManager: makeStubbedNetworkManager(),
                               sessionRepository: repository,
                               refreshCoordinator: coordinator,
                               baseURL: { AppConfig.baseURL })

        async let first = client.ensureTokenValid()
        async let second = client.ensureTokenValid()
        let firstResult = await first
        let secondResult = await second

        for result in [firstResult, secondResult] {
            if case let .failure(error) = result {
                XCTFail("刷新应成功：\(error)")
            }
        }
        let refreshRequests = StubURLProtocol.requests.filter {
            $0.url?.path == "/api/mobile/auth/v1/token/refresh"
        }
        XCTAssertEqual(refreshRequests.count, 1, "并发调用只允许单次远程刷新")
        XCTAssertEqual(credentialStore.stored?.accessToken, "access-token-2")
    }
}

/// 测试用刷新器：经 StubURLProtocol 的 AuthAPI 刷新（受控网络）
private struct StubbedTokenRefresher: TokenRefreshing {
    let api: AuthAPI

    func refresh(refreshToken: String, completion: @escaping (Result<TspResponse<LoginResponse>, Error>) -> Void) {
        Task {
            completion(await api.refreshToken(refreshToken: refreshToken))
        }
    }
}
