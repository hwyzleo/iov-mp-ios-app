//
//  ExploreSearchDecodingTests.swift
//  iovTests
//
//  Created by CR IOS-APP-DSN-CR-031 on 2026/12/11.
//

import XCTest
@testable import iov

/// TC-031-1：聚合搜索 DTO 解码（字段容错 / 缺字段 / 域结构异常）。
final class ExploreSearchDecodingTests: XCTestCase {

    private func decode(_ payload: [String: Any]) throws -> ExploreSearchDTO {
        let data = try JSONSerialization.data(withJSONObject: payload)
        return try JSONDecoder().decode(ExploreSearchDTO.self, from: data)
    }

    func testDecodesAllFiveDomains() throws {
        let dto = try decode(exploreSearchPayload(
            keyword: "露营",
            posts: exploreSearchDomain(items: [exploreSearchPost("p1",
                                                                 viewCount: 30,
                                                                 likeCount: 8,
                                                                 commentCount: 2,
                                                                 createdAt: "2026-12-10T08:00:00Z")],
                                       total: 31, page: 0, size: 10, hasMore: true, unavailable: false),
            users: exploreSearchDomain(items: [exploreSearchUser("u1")],
                                       total: 1, page: 0, size: 10, hasMore: false),
            topics: exploreSearchDomain(items: [exploreSearchTopic("t1", postCount: 9)],
                                        total: 1, page: 0, size: 10, hasMore: false),
            groups: exploreSearchDomain(items: [exploreSearchGroup("g1", memberCount: 128)],
                                        total: 2, page: 0, size: 10, hasMore: true),
            activities: exploreSearchDomain(items: [exploreSearchActivity("a1",
                                                                         likeCount: 5,
                                                                         commentCount: 2)],
                                            total: 1, page: 0, size: 10, hasMore: false)
        ))

        XCTAssertEqual(dto.keyword, "露营")
        XCTAssertEqual(dto.posts?.items?.count, 1)
        XCTAssertEqual(dto.posts?.items?.first?.postId, "p1")
        XCTAssertEqual(dto.posts?.items?.first?.viewCount, 30)
        XCTAssertEqual(dto.posts?.total, 31)
        XCTAssertEqual(dto.posts?.hasMore, true)
        XCTAssertEqual(dto.posts?.unavailable, false)
        XCTAssertEqual(dto.users?.items?.first?.nickname, "阿星")
        XCTAssertEqual(dto.topics?.items?.first?.postCount, 9)
        XCTAssertEqual(dto.groups?.items?.first?.memberCount, 128)
        XCTAssertEqual(dto.activities?.items?.first?.activityId, "a1")
        XCTAssertEqual(dto.activities?.items?.first?.likeCount, 5)
    }

    func testOptionalFieldsAndEmptyDomainsDoNotThrow() throws {
        let dto = try decode(["keyword": "露营"])
        XCTAssertNil(dto.posts)
        XCTAssertNil(dto.users)
        XCTAssertEqual(dto.keyword, "露营")
    }

    func testDomainWithoutItemsDecodesAsEmptyItems() throws {
        let dto = try decode(exploreSearchPayload(
            posts: ["total": 0, "page": 0, "size": 10, "hasMore": false, "unavailable": false]
        ))
        XCTAssertNil(dto.posts?.items)
        XCTAssertEqual(dto.posts?.total, 0)
    }

    func testTolerantNumbersAndBooleans() throws {
        let dto = try decode(exploreSearchPayload(
            posts: exploreSearchDomain(items: [exploreSearchPost("p1", viewCount: 12.0, likeCount: "7")],
                                       total: "42",
                                       page: "3",
                                       size: "10",
                                       hasMore: 1,
                                       unavailable: "false")
        ))
        XCTAssertEqual(dto.posts?.total, 42)
        XCTAssertEqual(dto.posts?.page, 3)
        XCTAssertEqual(dto.posts?.size, 10)
        XCTAssertEqual(dto.posts?.hasMore, true)
        XCTAssertEqual(dto.posts?.unavailable, false)
        XCTAssertEqual(dto.posts?.items?.first?.likeCount, 7)
        XCTAssertEqual(dto.posts?.items?.first?.viewCount, 12)
    }

    func testPostImagesAndTopicsDropNonStringElements() throws {
        let dto = try decode(exploreSearchPayload(
            posts: exploreSearchDomain(items: [
                exploreSearchPost("p1",
                                  images: ["https://cdn.example.com/1.png", NSNull(), 42, ["bad": 1]],
                                  topics: ["露营", NSNull(), 7])
            ])
        ))
        XCTAssertEqual(dto.posts?.items?.first?.images, ["https://cdn.example.com/1.png"])
        XCTAssertEqual(dto.posts?.items?.first?.topics, ["露营"])
    }

    func testActivityCoverAndNullableCounters() throws {
        let dto = try decode(exploreSearchPayload(
            activities: exploreSearchDomain(items: [
                exploreSearchActivity("a1",
                                      cover: exploreImage("https://cdn.example.com/cover.png", width: 1200, height: 900),
                                      likeCount: NSNull(),
                                      commentCount: NSNull(),
                                      interactionsUnavailable: true)
            ])
        ))
        let activity = dto.activities?.items?.first
        XCTAssertEqual(activity?.cover?.url, "https://cdn.example.com/cover.png")
        XCTAssertNil(activity?.likeCount)
        XCTAssertNil(activity?.commentCount)
        XCTAssertEqual(activity?.interactionsUnavailable, true)
    }

    func testMalformedDomainDoesNotBreakOtherDomains() throws {
        // posts 为字符串：单域结构异常只让该域缺失，其余域照常解码
        let payload: [String: Any] = [
            "keyword": "露营",
            "posts": "unexpected",
            "users": exploreSearchDomain(items: [exploreSearchUser("u1")])
        ]
        let dto = try decode(payload)
        XCTAssertNil(dto.posts)
        XCTAssertEqual(dto.users?.items?.count, 1)
    }

    func testPostItemMissingFieldsKeepsEmptyCollections() throws {
        let dto = try decode(exploreSearchPayload(
            posts: exploreSearchDomain(items: [["postId": "p1"]])
        ))
        XCTAssertEqual(dto.posts?.items?.first?.images, [])
        XCTAssertEqual(dto.posts?.items?.first?.topics, [])
        XCTAssertNil(dto.posts?.items?.first?.likeCount)
    }

    func testDTOsCarryNoTargetFields() throws {
        // 契约事实：搜索条目不返回 target，客户端按 id 合成路由
        let data = try JSONSerialization.data(withJSONObject: exploreSearchPayload(
            posts: exploreSearchDomain(items: [exploreSearchPost("p1")]),
            groups: exploreSearchDomain(items: [exploreSearchGroup("g1")]),
            activities: exploreSearchDomain(items: [exploreSearchActivity("a1")])
        ))
        let json = String(data: data, encoding: .utf8) ?? ""
        XCTAssertFalse(json.contains("\"target\""))
    }
}
