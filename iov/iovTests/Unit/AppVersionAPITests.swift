//
//  AppVersionAPITests.swift
//  iovTests
//
//  Created by CR IOS-APP-DSN-CR-049 on 2026/12/30.
//

import XCTest
import Alamofire
@testable import iov

final class AppVersionAPITests: XCTestCase {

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

    func testCheckRequestPathQueryAndAnonymousHeaders() async throws {
        try? AuthEnvironment.shared.sessionRepository.saveSession(makeSession(accessToken: "expired-ish-token", expiresIn: 100))
        StubURLProtocol.handler = { _ in
            .json(appVersionResponseData(appVersionCheckJSON(latestVersion: appVersionLatestJSON())))
        }
        let api = AppVersionAPI(client: makeStubbedAPIClient())
        let result = await api.check(platform: " IOS ",
                                     channel: " APP_STORE ",
                                     currentVersion: " 0.0.4 ",
                                     buildNumber: " 42 ")
        guard case let .success(envelope) = result else {
            return XCTFail("检查请求应成功")
        }
        XCTAssertEqual(envelope.response.data?.hasUpdate, true)
        XCTAssertEqual(envelope.metadata.statusCode, 200)
        let requests = StubURLProtocol.requests
        XCTAssertEqual(requests.count, 1, "匿名检查只发一次请求，不触发 token 刷新")
        let request = requests[0]
        XCTAssertEqual(request.httpMethod, "GET")
        XCTAssertEqual(request.url?.path, "/api/mobile/app/version/v1/check")
        let query = queryItems(request)
        XCTAssertEqual(query["platform"], "IOS")
        XCTAssertEqual(query["channel"], "APP_STORE")
        XCTAssertEqual(query["currentVersion"], "0.0.4")
        XCTAssertEqual(query["buildNumber"], "42")
        XCTAssertNil(request.value(forHTTPHeaderField: "Authorization"), "anonymous 模式不得携带 Authorization")
        XCTAssertNotNil(request.value(forHTTPHeaderField: "X-Client-Id"))
        XCTAssertNotNil(request.value(forHTTPHeaderField: "X-Device-Id"))
        XCTAssertNotNil(request.value(forHTTPHeaderField: "X-Client-Type"))
        XCTAssertFalse(requests.contains { $0.url?.path == "/api/mobile/auth/v1/token/refresh" })
        XCTAssertTrue(AppVersionAPI.basePath == "/api/mobile/app/version/v1")
        XCTAssertTrue(AppVersionAPI.checkPath == "/api/mobile/app/version/v1/check")
    }

    func testBuildNumberOptionalWhenNilOrBlank() async {
        StubURLProtocol.handler = { _ in
            .json(appVersionResponseData(appVersionCheckJSON(hasUpdate: false, updateType: "NONE", latestVersion: nil)))
        }
        let api = AppVersionAPI(client: makeStubbedAPIClient())
        _ = await api.check(platform: "IOS", channel: "APP_STORE", currentVersion: "0.0.4", buildNumber: nil)
        _ = await api.check(platform: "IOS", channel: "APP_STORE", currentVersion: "0.0.4", buildNumber: "   ")
        let requests = StubURLProtocol.requests
        XCTAssertEqual(requests.count, 2)
        for request in requests {
            let query = queryItems(request)
            XCTAssertNil(query["buildNumber"])
            XCTAssertEqual(query["platform"], "IOS")
        }
    }

    func testInvalidParametersAreInterceptedLocallyWithZeroRequests() async {
        StubURLProtocol.handler = { _ in .json(appVersionResponseData(appVersionCheckJSON())) }
        let api = AppVersionAPI(client: makeStubbedAPIClient())
        let cases: [(String, String, String)] = [
            ("", "APP_STORE", "0.0.4"),
            ("IOS", " ", "0.0.4"),
            ("IOS", "APP_STORE", ""),
            ("IOS", "APP_STORE", "0.0"),
            ("IOS", "APP_STORE", "0.0.4.1"),
            ("IOS", "APP_STORE", "v0.0.4")
        ]
        for (platform, channel, version) in cases {
            let result = await api.check(platform: platform, channel: channel, currentVersion: version)
            guard case let .failure(error) = result else {
                XCTFail("非法参数应本地拦截: \(platform)/\(channel)/\(version)")
                continue
            }
            XCTAssertEqual(error as? AppVersionAPIError, .invalidParameters)
        }
        XCTAssertTrue(StubURLProtocol.requests.isEmpty, "本地参数拦截必须零请求")
    }

    func testAnonymousModeDoesNotRefreshExpiringTokenOrInjectAuthorization() async {
        let credentialStore = FakeCredentialStore()
        credentialStore.stored = makeSession(accessToken: "access-token-expiring", expiresIn: 100)
        let repository = AuthSessionRepository(credentialStore: credentialStore,
                                               legacyStore: FakeLegacyCredentialStore())
        let refresher = FakeTokenRefresher()
        let coordinator = TokenRefreshCoordinator(repository: repository,
                                                  refresher: refresher,
                                                  onSessionExpired: {})
        let client = APIClient(networkManager: makeStubbedNetworkManager(),
                               sessionRepository: repository,
                               refreshCoordinator: coordinator,
                               baseURL: { AppConfig.baseURL })
        StubURLProtocol.handler = { _ in
            .json(appVersionResponseData(appVersionCheckJSON(latestVersion: appVersionLatestJSON())))
        }
        let api = AppVersionAPI(client: client)
        let result = await api.check(platform: "IOS", channel: "APP_STORE", currentVersion: "0.0.4", buildNumber: "4")
        guard case .success = result else {
            return XCTFail("anonymous 请求不应因 token 即将过期失败")
        }
        XCTAssertEqual(refresher.callCount, 0, "anonymous 不得触发 token 刷新")
        XCTAssertEqual(credentialStore.saveCount, 0)
        let request = StubURLProtocol.requests.first
        XCTAssertNil(request?.value(forHTTPHeaderField: "Authorization"))
        XCTAssertEqual(StubURLProtocol.requests.count, 1)
        XCTAssertFalse(StubURLProtocol.requests.contains { $0.url?.path == "/api/mobile/auth/v1/token/refresh" })
    }

    private func queryItems(_ request: URLRequest) -> [String: String] {
        let items = URLComponents(url: request.url!, resolvingAgainstBaseURL: false)?.queryItems ?? []
        return Dictionary(uniqueKeysWithValues: items.map { ($0.name, $0.value ?? "") })
    }
}
