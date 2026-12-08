//
//  CommunityFailureTests.swift
//  iovTests
//
//  Created by CR IOS-APP-DSN-CR-026 on 2026/12/08.
//

import XCTest
import Alamofire
@testable import iov

/// §34.9：104xxx 集中分类、HTTP 状态、网络 / 解码分层。
final class CommunityFailureTests: XCTestCase {

    func testNotFoundCodes() {
        XCTAssertEqual(CommunityFailure.from(code: "104000"), .notFound)
        XCTAssertEqual(CommunityFailure.from(code: "104001"), .notFound)
        XCTAssertEqual(CommunityFailure.from(code: "104013"), .notFound)
        XCTAssertEqual(CommunityFailure.from(code: "104019"), .notFound)
    }

    func testForbiddenCodes() {
        for code in ["104002", "104008", "104018", "104020", "104024", "104025", "104026"] {
            XCTAssertEqual(CommunityFailure.from(code: code), .forbidden, code)
        }
        XCTAssertEqual(CommunityFailure.from(code: "sgw-403001"), .forbidden)
    }

    func testUnauthorizedCodes() {
        XCTAssertEqual(CommunityFailure.from(code: "104012"), .unauthorized)
        XCTAssertEqual(CommunityFailure.from(code: "701304"), .unauthorized)
        XCTAssertEqual(CommunityFailure.from(code: "701403"), .unauthorized)
        XCTAssertEqual(CommunityFailure.from(code: "SGW-401001"), .unauthorized)
    }

    func testInvalidArgumentCodes() {
        for code in ["104003", "104004", "104005", "104006", "104009", "104010", "104011",
                     "104014", "104015", "104016", "104021", "104022", "104023", "104027", "104028"] {
            XCTAssertEqual(CommunityFailure.from(code: code), .invalidArgument, code)
        }
    }

    func testServiceUnavailableAndRateLimit() {
        XCTAssertEqual(CommunityFailure.from(code: "104017"), .serviceUnavailable)
        XCTAssertEqual(CommunityFailure.from(code: "701003"), .rateLimited)
        XCTAssertEqual(CommunityFailure.from(code: "SGW-404001"), .invalidResponse)
    }

    func testUnregisteredCodeIsUnknown() {
        XCTAssertEqual(CommunityFailure.from(code: "104999"), .unknown)
        XCTAssertEqual(CommunityFailure.from(code: "abc"), .unknown)
    }

    func testStatusCodesTakePriority() {
        XCTAssertEqual(CommunityFailure.from(statusCode: 401, code: "104000"), .unauthorized)
        XCTAssertEqual(CommunityFailure.from(statusCode: 403, code: "000000"), .forbidden)
        XCTAssertEqual(CommunityFailure.from(statusCode: 404, code: "000000"), .invalidResponse)
        XCTAssertEqual(CommunityFailure.from(statusCode: 429, code: "000000"), .rateLimited)
        XCTAssertEqual(CommunityFailure.from(statusCode: 500, code: "000000"), .serviceUnavailable)
        XCTAssertEqual(CommunityFailure.from(statusCode: 200, code: "000000"), .invalidResponse,
                       "成功码走到分类说明 data 缺失")
        XCTAssertEqual(CommunityFailure.from(statusCode: 200, code: "104019"), .notFound)
    }

    func testErrorLayering() {
        XCTAssertEqual(CommunityFailure.from(error: URLError(.timedOut)), .network)
        XCTAssertEqual(CommunityFailure.from(error: NSError(domain: "NetworkAPIError", code: 1)), .invalidResponse)
        XCTAssertEqual(CommunityFailure.from(error: AuthError.sessionExpired), .unauthorized)
        XCTAssertEqual(CommunityFailure.from(error: AuthError.networkUnavailable), .unknown)
        XCTAssertEqual(CommunityFailure.from(error: CommunityFailure.forbidden), .forbidden)
    }

    func testLocalizedKeysAreDistinctPerCase() {
        let keys: [String] = [
            "\(L10n.community_error_unauthorized)",
            "\(L10n.community_error_not_found)",
            "\(L10n.community_error_forbidden)",
            "\(L10n.community_error_invalid_argument)",
            "\(L10n.community_error_rate_limited)",
            "\(L10n.community_error_service_unavailable)",
            "\(L10n.community_error_invalid_response)",
            "\(L10n.community_error_network)",
            "\(L10n.community_error_unknown)"
        ]
        XCTAssertEqual(Set(keys).count, keys.count)
    }
}
