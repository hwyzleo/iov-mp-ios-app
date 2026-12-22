//
//  LoginResponseValidatorTests.swift
//  iovTests
//
//  Created by CR IOS-APP-DSN-CR-001 on 2026/11/9.
//

import XCTest
@testable import iov

/// TC-001-4：空 Token、非法 TTL、挑战响应均不崩溃且不登录。
///
/// 业务码 / data 缺失的映射已下沉到 `RealLoginService`（服务层解包），
/// 此处只验证「合法响应数据 → AuthSession」的字段级校验。
final class LoginResponseValidatorTests: XCTestCase {

    func testValidResponseBuildsSession() {
        let now = Date()
        let data = makeLoginResponse()
        let result = LoginResponseValidator.session(from: data, now: now)

        guard case let .success(session) = result else {
            return XCTFail("合法响应应生成会话")
        }
        XCTAssertEqual(session.accessToken, "access-token-1")
        XCTAssertEqual(session.refreshToken, "refresh-token-1")
        XCTAssertEqual(session.sessionId, "session-1")
        XCTAssertEqual(session.userId, "user-1")
        XCTAssertEqual(session.accessTokenExpiresAt.timeIntervalSince1970, now.addingTimeInterval(3600).timeIntervalSince1970, accuracy: 0.001)
    }

    func testEmptyAccessTokenRejected() {
        let data = makeLoginResponse(["accessToken": ""])
        XCTAssertEqual(LoginResponseValidator.session(from: data), .failure(.invalidServerResponse))
    }

    func testEmptyRefreshTokenRejected() {
        let data = makeLoginResponse(["refreshToken": ""])
        XCTAssertEqual(LoginResponseValidator.session(from: data), .failure(.invalidServerResponse))
    }

    func testNonPositiveTtlRejected() {
        let zero = makeLoginResponse(["accessTokenTtl": 0])
        XCTAssertEqual(LoginResponseValidator.session(from: zero), .failure(.invalidServerResponse))

        let negative = makeLoginResponse(["accessTokenTtl": -1])
        XCTAssertEqual(LoginResponseValidator.session(from: negative), .failure(.invalidServerResponse))
    }

    func testEmptySessionIdRejected() {
        let data = makeLoginResponse(["sessionId": ""])
        XCTAssertEqual(LoginResponseValidator.session(from: data), .failure(.invalidServerResponse))
    }

    func testChallengeRequiredRejected() {
        let data = makeLoginResponse(["challengeRequired": true])
        XCTAssertEqual(LoginResponseValidator.session(from: data), .failure(.challengeUnsupported))
    }

    func testFallbackRequiredRejected() {
        let data = makeLoginResponse(["fallbackRequired": true])
        XCTAssertEqual(LoginResponseValidator.session(from: data), .failure(.challengeUnsupported))
    }

    // MARK: - 刷新响应（仍接收 TspResponse，刷新链路不经 LoginService 解包）

    func testRefreshedSessionPreservesMetadataWhenResponseOmitsIt() {
        let previous = makeSession()
        let response = makeLoginResponsePayload(
            code: "000000",
            data: makeLoginResponse(["accessToken": "access-token-2", "refreshToken": "", "sessionId": ""])
        )

        guard case let .success(session) = LoginResponseValidator.refreshedSession(from: response, previous: previous) else {
            return XCTFail("刷新响应应生成新会话")
        }
        XCTAssertEqual(session.accessToken, "access-token-2")
        XCTAssertEqual(session.refreshToken, previous.refreshToken)
        XCTAssertEqual(session.sessionId, previous.sessionId)
        XCTAssertEqual(session.userId, previous.userId)
    }

    func testRefreshedSessionRejectsMissingAccessToken() {
        let previous = makeSession()
        let response = makeLoginResponsePayload(
            code: "000000",
            data: makeLoginResponse(["accessToken": ""])
        )
        XCTAssertEqual(LoginResponseValidator.refreshedSession(from: response, previous: previous), .failure(.invalidServerResponse))
    }

    func testRefreshedSessionMapsAuthRejectionToSessionExpired() {
        let previous = makeSession()
        let response = makeLoginResponsePayload(code: "701403", data: nil)
        XCTAssertEqual(LoginResponseValidator.refreshedSession(from: response, previous: previous), .failure(.sessionExpired))
    }
}
