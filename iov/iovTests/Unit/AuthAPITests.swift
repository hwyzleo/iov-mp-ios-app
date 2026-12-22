//
//  AuthAPITests.swift
//  iovTests
//
//  Created by CR IOS-APP-DSN-CR-036 on 2026/12/22.
//

import XCTest
import Alamofire
@testable import iov

/// IOS-APP-DSN-CR-036：AuthAPI 作为分域迁移样板域的请求契约
final class AuthAPITests: XCTestCase {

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

    func testSendMobileVerifyCodeSendsContractRequest() async throws {
        StubURLProtocol.handler = { _ in .json(tspEnvelope()) }

        let api = AuthAPI(client: makeStubbedAPIClient())
        let result = await api.sendMobileVerifyCode(countryRegionCode: "86", mobile: "13800000000")

        if case let .failure(error) = result {
            return XCTFail("发送验证码应成功：\(error)")
        }
        let request = try XCTUnwrap(StubURLProtocol.requests.first)
        XCTAssertEqual(request.httpMethod, "POST")
        XCTAssertEqual(request.url?.path, "/api/mobile/auth/v1/sms/send")
        XCTAssertEqual(request.value(forHTTPHeaderField: "X-Client-Type"), "MOBILE")
        let body = try XCTUnwrap(request.avatarTestJSONBody())
        XCTAssertEqual(body["mobile"] as? String, "13800000000")
        XCTAssertEqual(body["countryCode"] as? String, "86")
    }

    func testMobileLoginSendsDeviceInfoAndSkipsRefresh() async throws {
        StubURLProtocol.handler = { _ in .json(tspEnvelope(code: "000000", data: [
            "userId": "user-1",
            "newUser": false,
            "sessionId": "session-1",
            "accessToken": "access-token-1",
            "accessTokenTtl": 3600,
            "refreshToken": "refresh-token-1",
            "nickname": "tester"
        ])) }

        let api = AuthAPI(client: makeStubbedAPIClient())
        let result = await api.mobileVerifyCodeLogin(countryRegionCode: "86",
                                                     mobile: "13800000000",
                                                     verifyCode: "123456")

        guard case let .success(response) = result else {
            return XCTFail("登录应成功")
        }
        XCTAssertEqual(response.data?.userId, "user-1")
        let request = try XCTUnwrap(StubURLProtocol.requests.first)
        XCTAssertEqual(request.httpMethod, "POST")
        XCTAssertEqual(request.url?.path, "/api/mobile/auth/v1/login/mobile")
        let body = try XCTUnwrap(request.avatarTestJSONBody())
        XCTAssertEqual(body["mobile"] as? String, "13800000000")
        XCTAssertEqual(body["countryCode"] as? String, "86")
        XCTAssertEqual(body["code"] as? String, "123456")
        let deviceInfo = try XCTUnwrap(body["deviceInfo"] as? [String: Any])
        XCTAssertNotNil(deviceInfo["language"])
        XCTAssertFalse(StubURLProtocol.requests.contains {
            $0.url?.path == "/api/mobile/auth/v1/token/refresh"
        }, "登录 / 发送验证码不得先触发 token 刷新")
    }

    func testChangeLanguageSendsLanguageBody() async throws {
        StubURLProtocol.handler = { _ in .json(tspEnvelope()) }

        let api = AuthAPI(client: makeStubbedAPIClient())
        _ = await api.changeLanguage(language: "zh-Hans")

        let request = try XCTUnwrap(StubURLProtocol.requests.first)
        XCTAssertEqual(request.httpMethod, "POST")
        XCTAssertEqual(request.url?.path, "/api/mobile/auth/v1/device/language")
        let body = try XCTUnwrap(request.avatarTestJSONBody())
        XCTAssertEqual(body["language"] as? String, "zh-Hans")
    }
}
