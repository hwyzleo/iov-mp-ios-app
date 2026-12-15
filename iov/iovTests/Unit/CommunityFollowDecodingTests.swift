//
//  CommunityFollowDecodingTests.swift
//  iovTests
//
//  Created by CR IOS-APP-DSN-CR-034 on 2026/12/12.
//

import XCTest
@testable import iov

/// §42.8：关注 / 用户引用 / 主页昵称头像的容错解码。
final class CommunityFollowDecodingTests: XCTestCase {

    private func decode<T: Decodable>(_ type: T.Type, _ payload: Any) throws -> T {
        let data = try JSONSerialization.data(withJSONObject: payload)
        return try JSONDecoder().decode(T.self, from: data)
    }

    // MARK: - CommFollowDTO

    func testFollowDecodesFullPayload() throws {
        let dto = try decode(CommFollowDTO.self, commFollowJSON(followed: true, followerCount: 12))

        XCTAssertTrue(dto.followed)
        XCTAssertEqual(dto.followerCount, 12)
    }

    func testFollowToleratesStringAndNumericBooleans() throws {
        XCTAssertTrue(try decode(CommFollowDTO.self, commFollowJSON(followed: "true")).followed)
        XCTAssertTrue(try decode(CommFollowDTO.self, commFollowJSON(followed: 1)).followed)
        XCTAssertFalse(try decode(CommFollowDTO.self, commFollowJSON(followed: "0")).followed)
        XCTAssertEqual(try decode(CommFollowDTO.self, commFollowJSON(followerCount: "42")).followerCount, 42)
    }

    func testFollowMissingFieldsFallBackToDefaults() throws {
        let dto = try decode(CommFollowDTO.self, [:])

        XCTAssertFalse(dto.followed)
        XCTAssertEqual(dto.followerCount, 0)
    }

    func testFollowKeepsNegativeCountForMapperToNormalize() throws {
        let dto = try decode(CommFollowDTO.self, commFollowJSON(followerCount: -3))

        XCTAssertEqual(dto.followerCount, -3, "DTO 不伪造读数，负值由映射层归 0")
    }

    // MARK: - CommUserRefDTO

    func testUserRefDecodesFullPayload() throws {
        let dto = try decode(CommUserRefDTO.self,
                             commUserRefJSON(userId: "u-1", nickname: "车友", followed: true))

        XCTAssertEqual(dto.userId, "u-1")
        XCTAssertEqual(dto.nickname, "车友")
        XCTAssertEqual(dto.avatarUrl, "https://cdn.example.com/a.png")
        XCTAssertTrue(dto.followed)
        XCTAssertTrue(dto.isValid)
    }

    func testUserRefNormalizesBlankNicknameAndAvatar() throws {
        let dto = try decode(CommUserRefDTO.self,
                             commUserRefJSON(nickname: "   ", avatarUrl: ""))

        XCTAssertNil(dto.nickname, "空白昵称归一 nil，不回退 userId")
        XCTAssertNil(dto.avatarUrl)
    }

    func testUserRefDropsMissingUserId() throws {
        let dto = try decode(CommUserRefDTO.self, commUserRefJSON(userId: ""))

        XCTAssertFalse(dto.isValid, "缺 userId 的条目在映射层被过滤")
    }

    func testUserRefToleratesNumericAndStringFollowed() throws {
        XCTAssertTrue(try decode(CommUserRefDTO.self, commUserRefJSON(followed: 1)).followed)
        XCTAssertTrue(try decode(CommUserRefDTO.self, commUserRefJSON(followed: "true")).followed)
        XCTAssertFalse(try decode(CommUserRefDTO.self, commUserRefJSON(followed: "false")).followed)
        XCTAssertFalse(try decode(CommUserRefDTO.self, commUserRefJSON(followed: "oops")).followed)
    }

    // MARK: - CommProfile 昵称头像（MKT-COMM-DSN-CR-010）

    func testProfileDecodesNicknameAndAvatar() throws {
        var payload = commProfileJSON(userId: "u-9")
        payload["nickname"] = "张三"
        payload["avatarUrl"] = "https://cdn.example.com/p.png"

        let profile = try decode(CommProfile.self, payload)

        XCTAssertEqual(profile.nickname, "张三")
        XCTAssertEqual(profile.avatarUrl, "https://cdn.example.com/p.png")
    }

    func testProfileBlankNicknameAndAvatarBecomeNil() throws {
        var payload = commProfileJSON(userId: "u-9")
        payload["nickname"] = "  "
        payload["avatarUrl"] = " "

        let profile = try decode(CommProfile.self, payload)

        XCTAssertNil(profile.nickname)
        XCTAssertNil(profile.avatarUrl)
    }

    func testProfileWithoutNicknameFieldsStillDecodes() throws {
        let profile = try decode(CommProfile.self, commProfileJSON(userId: "u-9"))

        XCTAssertNil(profile.nickname)
        XCTAssertNil(profile.avatarUrl)
        XCTAssertEqual(profile.followerCount, 4, "既有计数口径不变")
    }
}
