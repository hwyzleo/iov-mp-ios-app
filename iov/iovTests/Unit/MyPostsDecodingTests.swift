//
//  MyPostsDecodingTests.swift
//  iovTests
//
//  Created by CR IOS-APP-DSN-CR-033 on 2026/12/11.
//

import XCTest
@testable import iov

/// CR-033：用户帖子分页解码（`CommPageView<CommPostView>`，复用既有 `CommPostDTO` 容错口径）。
final class MyPostsDecodingTests: XCTestCase {

    func testDecodesUserPostsPageWithTolerantFields() throws {
        let payload: [String: Any] = [
            "items": [[
                "postId": "p1",
                "userId": "u1",
                "authorName": "作者",
                "authorAvatarUrl": "https://cdn.example.com/a.png",
                "content": "正文",
                "images": ["https://cdn.example.com/1.png", 5, "  ", ""],
                "topics": ["#车友", "#车友", " "],
                "status": "PUBLISHED",
                "stat": ["viewCount": "12", "likeCount": 3, "commentCount": -1],
                "liked": "true",
                "createdAt": "2026-12-11T08:00:00Z"
            ]],
            "total": "21",
            "page": 0,
            "size": 20
        ]

        let page = try decodePage(payload)

        XCTAssertEqual(page.total, 21, "total 支持数字字符串")
        XCTAssertEqual(page.page, 0)
        XCTAssertEqual(page.size, 20)
        XCTAssertEqual(page.items.count, 1)

        let post = try XCTUnwrap(page.items.first)
        XCTAssertEqual(post.postId, "p1")
        XCTAssertEqual(post.userId, "u1")
        XCTAssertEqual(post.status, "PUBLISHED")
        XCTAssertEqual(post.images, ["https://cdn.example.com/1.png", "  ", ""], "非字符串元素丢弃，字符串原样保留")
        XCTAssertEqual(post.topics, ["#车友", "#车友", " "])
        XCTAssertEqual(post.stat?.viewCount, 12)
        XCTAssertEqual(post.stat?.likeCount, 3)
        XCTAssertEqual(post.stat?.commentCount, -1, "DTO 不洗负值，映射层按缺失处理")
        XCTAssertTrue(post.liked)
        XCTAssertEqual(post.createdAt, "2026-12-11T08:00:00Z")
    }

    func testDecodesPageWithBitmapFieldsAsStrings() throws {
        let payload: [String: Any] = [
            "items": [[
                "postId": "p2",
                "images": NSNull(),
                "topics": NSNull(),
                "stat": NSNull(),
                "liked": 1,
                "favorited": "false"
            ]],
            "total": NSNull(),
            "page": "0",
            "size": "20"
        ]

        let page = try decodePage(payload)

        XCTAssertEqual(page.total, 0, "缺失 total 归 0")
        XCTAssertEqual(page.page, 0, "字符串 page 无法解码时归 0")
        XCTAssertEqual(page.size, 0)
        let post = try XCTUnwrap(page.items.first)
        XCTAssertEqual(post.images, [])
        XCTAssertEqual(post.topics, [])
        XCTAssertNil(post.stat)
        XCTAssertTrue(post.liked)
        XCTAssertFalse(post.favorited)
        XCTAssertNil(post.content)
        XCTAssertNil(post.authorName)
    }

    func testDecodesPageWithDirtyItemsDoesNotFailWholePage() throws {
        let payload: [String: Any] = [
            "items": [
                ["postId": "p1"],
                ["postId": NSNull()],
                ["postId": "p3", "images": ["https://cdn.example.com/3.png"]]
            ],
            "total": 3,
            "page": 0,
            "size": 20
        ]

        let page = try decodePage(payload)

        XCTAssertEqual(page.items.map(\.postId), ["p1", "", "p3"], "缺 postId 的条目由映射层过滤，不拖垮整页")
    }

    func testPageItemsAsNonArrayFallsBackToEmpty() throws {
        let payload: [String: Any] = [
            "items": "not-an-array",
            "total": 0,
            "page": 0,
            "size": 20
        ]

        let page = try decodePage(payload)

        XCTAssertTrue(page.items.isEmpty)
    }

    // MARK: - Helpers

    private func decodePage(_ payload: [String: Any]) throws -> CommPageDTO<CommPostDTO> {
        let data = try JSONSerialization.data(withJSONObject: payload)
        return try JSONDecoder().decode(CommPageDTO<CommPostDTO>.self, from: data)
    }
}
