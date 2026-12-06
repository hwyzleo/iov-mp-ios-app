//
//  CommDecodingTests.swift
//  iovTests
//
//  Created by CR IOS-APP-DSN-CR-023 on 2026/12/06.
//
//  TC-023-1（IOS-APP-DSN-CR-023 §7）：CommProfile 解码容错。
//

import XCTest
@testable import iov

final class CommDecodingTests: XCTestCase {

    // MARK: - 正常形态

    func testDecodesFullPayload() throws {
        let profile = try decodeCommProfile(commProfileJSON())

        XCTAssertEqual(profile.userId, "user-1")
        XCTAssertEqual(profile.postCount, 3)
        XCTAssertEqual(profile.followerCount, 4)
        XCTAssertEqual(profile.followeeCount, 5)
        XCTAssertEqual(profile.favoriteCount, 6)
        XCTAssertEqual(profile.profileVisibility, "PUBLIC")
        XCTAssertEqual(profile.favoriteVisibility, "PUBLIC")
        XCTAssertTrue(profile.isSelf)
        XCTAssertFalse(profile.followed)
    }

    func testDecodesNumericStrings() throws {
        let profile = try decodeCommProfile(commProfileJSON(postCount: "30",
                                                          followerCount: "40",
                                                          followeeCount: "50",
                                                          favoriteCount: "60"))

        XCTAssertEqual(profile.postCount, 30)
        XCTAssertEqual(profile.followerCount, 40)
        XCTAssertEqual(profile.followeeCount, 50)
        XCTAssertEqual(profile.favoriteCount, 60)
    }

    func testDecodesLargeCounts() throws {
        let profile = try decodeCommProfile(commProfileJSON(followerCount: Int64.max))

        XCTAssertEqual(profile.followerCount, Int64.max)
    }

    // MARK: - 缺失 / 异常

    func testMissingCountsDefaultToZero() throws {
        let data = try JSONSerialization.data(withJSONObject: ["userId": "user-1"])
        let profile = try JSONDecoder().decode(CommProfile.self, from: data)

        XCTAssertEqual(profile.userId, "user-1")
        XCTAssertEqual(profile.postCount, 0)
        XCTAssertEqual(profile.followerCount, 0)
        XCTAssertEqual(profile.followeeCount, 0)
        XCTAssertEqual(profile.favoriteCount, 0)
        XCTAssertNil(profile.profileVisibility)
        XCTAssertNil(profile.favoriteVisibility)
        XCTAssertFalse(profile.isSelf)
        XCTAssertFalse(profile.followed)
    }

    func testNonNumericCountsFallBackToZero() throws {
        let profile = try decodeCommProfile(commProfileJSON(postCount: "N/A", favoriteCount: ["bad": 1]))

        XCTAssertEqual(profile.postCount, 0)
        XCTAssertEqual(profile.favoriteCount, 0)
    }

    func testBlankUserIdAndVisibilityAreNormalizedToEmptyOrNil() throws {
        let payload: [String: Any] = ["userId": "   ", "profileVisibility": "  ", "favoriteVisibility": ""]
        let profile = try decodeCommProfile(payload)

        XCTAssertEqual(profile.userId, "")
        XCTAssertNil(profile.profileVisibility)
        XCTAssertNil(profile.favoriteVisibility)
    }

    // MARK: - `self` / `followed` 形态

    func testSelfAcceptsBoolIntAndStringForms() throws {
        XCTAssertTrue(try decodeCommProfile(commProfileJSON(isSelf: true)).isSelf)
        XCTAssertTrue(try decodeCommProfile(commProfileJSON(isSelf: 1)).isSelf)
        XCTAssertTrue(try decodeCommProfile(commProfileJSON(isSelf: "true")).isSelf)
        XCTAssertTrue(try decodeCommProfile(commProfileJSON(isSelf: "1")).isSelf)
        XCTAssertFalse(try decodeCommProfile(commProfileJSON(isSelf: false)).isSelf)
        XCTAssertFalse(try decodeCommProfile(commProfileJSON(isSelf: 0)).isSelf)
        XCTAssertFalse(try decodeCommProfile(commProfileJSON(isSelf: "false")).isSelf)
        XCTAssertFalse(try decodeCommProfile(commProfileJSON(isSelf: "oops")).isSelf)
    }

    func testFollowedAcceptsBoolIntAndStringForms() throws {
        XCTAssertTrue(try decodeCommProfile(commProfileJSON(followed: true)).followed)
        XCTAssertTrue(try decodeCommProfile(commProfileJSON(followed: 1)).followed)
        XCTAssertTrue(try decodeCommProfile(commProfileJSON(followed: "1")).followed)
        XCTAssertFalse(try decodeCommProfile(commProfileJSON(followed: 0)).followed)
    }

    // MARK: - 线上字段名

    func testEncodesSelfKeyAsDesignField() throws {
        let data = try JSONEncoder().encode(makeCommProfile())
        let json = try XCTUnwrap(try JSONSerialization.jsonObject(with: data) as? [String: Any])

        XCTAssertNotNil(json["self"], "线上字段名必须是 self，不能泄漏本地命名 isSelf")
        XCTAssertNil(json["isSelf"])
        XCTAssertEqual(json["userId"] as? String, "user-1")
    }

    func testUnknownFieldsAreIgnored() throws {
        var payload = commProfileJSON()
        payload["unknownField"] = "ignored"

        let profile = try decodeCommProfile(payload)

        XCTAssertEqual(profile.userId, "user-1")
    }
}
