//
//  MyPostsMapperTests.swift
//  iovTests
//
//  Created by CR IOS-APP-DSN-CR-033 on 2026/12/11.
//

import XCTest
@testable import iov

/// CR-033：用户帖子分页映射（hasMore 口径 / 元素级容错 / 不伪造缺失字段）。
final class MyPostsMapperTests: XCTestCase {

    // MARK: - hasMore 口径 `(page + 1) * size < total`

    func testHasMoreUsesPagePlusOneTimesSize() {
        XCTAssertTrue(CommunityViewStateMapper.hasMoreUserPosts(page: 0, size: 20, total: 21))
        XCTAssertFalse(CommunityViewStateMapper.hasMoreUserPosts(page: 1, size: 20, total: 21))
        XCTAssertFalse(CommunityViewStateMapper.hasMoreUserPosts(page: 0, size: 20, total: 20))
        XCTAssertFalse(CommunityViewStateMapper.hasMoreUserPosts(page: 0, size: 20, total: 0))
        XCTAssertTrue(CommunityViewStateMapper.hasMoreUserPosts(page: 2, size: 10, total: 31))
        XCTAssertFalse(CommunityViewStateMapper.hasMoreUserPosts(page: 3, size: 10, total: 31))
    }

    func testHasMoreIsFalseForInvalidSizeOrPage() {
        XCTAssertFalse(CommunityViewStateMapper.hasMoreUserPosts(page: 0, size: 0, total: 100))
        XCTAssertFalse(CommunityViewStateMapper.hasMoreUserPosts(page: -1, size: 20, total: 100))
        XCTAssertFalse(CommunityViewStateMapper.hasMoreUserPosts(page: Int.max, size: Int.max, total: 100),
                       "溢出按无更多处理，不崩溃")
    }

    // MARK: - mapUserPosts

    func testMapsPageWithImagesAndDates() throws {
        let dto = CommPageDTO(items: [
            CommPostDTO(postId: "p1",
                        content: "正文",
                        images: ["https://cdn.example.com/1.png",
                                 "https://cdn.example.com/1.png",
                                 "ftp://cdn.example.com/2.png",
                                 "not-a-url"],
                        topics: ["#话题", "#话题", " "],
                        stat: CommStatDTO(viewCount: 10, likeCount: 2, commentCount: 1),
                        createdAt: "2026-12-11T08:00:00Z")
        ], total: 21, page: 0, size: 20)

        let state = try mapUserPosts(dto, userId: "u1")

        XCTAssertEqual(state.userId, "u1")
        XCTAssertEqual(state.total, 21)
        XCTAssertEqual(state.page, 0)
        XCTAssertEqual(state.size, 20)
        XCTAssertTrue(state.hasMore)
        XCTAssertEqual(state.items.count, 1)

        let item = try XCTUnwrap(state.items.first)
        XCTAssertEqual(item.postId, "p1")
        XCTAssertEqual(item.images.count, 1, "非法 / 非 http(s) / 重复 URL 丢弃")
        XCTAssertEqual(item.cover?.url?.absoluteString, "https://cdn.example.com/1.png")
        XCTAssertEqual(item.topics, ["#话题"], "话题去空白、去重")
        XCTAssertEqual(item.likeCount, 2)
        XCTAssertNotNil(item.createdAt)
        XCTAssertEqual(item.target, .post(postId: "p1"))
    }

    func testMissingFieldsStayNilAndAreNotFabricated() throws {
        let dto = CommPageDTO(items: [CommPostDTO(postId: "p1")], total: 1, page: 0, size: 20)

        let state = try mapUserPosts(dto, userId: "u1")

        let item = try XCTUnwrap(state.items.first)
        XCTAssertNil(item.authorName)
        XCTAssertNil(item.authorAvatarURL)
        XCTAssertNil(item.content)
        XCTAssertNil(item.likeCount, "缺失计数不补 0")
        XCTAssertNil(item.commentCount)
        XCTAssertNil(item.createdAt)
        XCTAssertTrue(item.images.isEmpty)
        XCTAssertFalse(state.hasMore)
    }

    func testInvalidPostIdItemsAreFiltered() throws {
        let dto = CommPageDTO(items: [CommPostDTO(postId: ""), CommPostDTO(postId: "p2")],
                              total: 2,
                              page: 0,
                              size: 20)

        let state = try mapUserPosts(dto, userId: "u1")

        XCTAssertEqual(state.items.map(\.postId), ["p2"])
    }

    func testNegativeTotalAndPageAreNormalized() throws {
        let dto = CommPageDTO<CommPostDTO>(items: [], total: -5, page: -3, size: 20)

        let state = try mapUserPosts(dto, userId: "u1")

        XCTAssertEqual(state.total, 0)
        XCTAssertEqual(state.page, 0)
        XCTAssertFalse(state.hasMore)
    }

    func testZeroSizePageIsNotPaginated() throws {
        let dto = CommPageDTO(items: [CommPostDTO(postId: "p1")], total: 100, page: 0, size: 0)

        let state = try mapUserPosts(dto, userId: "u1")

        XCTAssertEqual(state.size, 0)
        XCTAssertFalse(state.hasMore)
    }

    func testNegativeStatCountsAreTreatedAsMissing() throws {
        let dto = CommPageDTO(items: [
            CommPostDTO(postId: "p1", stat: CommStatDTO(viewCount: -1, likeCount: 0, commentCount: -9))
        ], total: 1, page: 0, size: 20)

        let state = try mapUserPosts(dto, userId: "u1")

        let item = try XCTUnwrap(state.items.first)
        XCTAssertNil(item.viewCount)
        XCTAssertEqual(item.likeCount, 0, "0 是有效读数")
        XCTAssertNil(item.commentCount)
    }

    func testInvalidDateIsNil() throws {
        let dto = CommPageDTO(items: [CommPostDTO(postId: "p1", createdAt: "not-a-timestamp")],
                              total: 1,
                              page: 0,
                              size: 20)

        let state = try mapUserPosts(dto, userId: "u1")

        XCTAssertNil(try XCTUnwrap(state.items.first).createdAt)
    }

    // MARK: - Helpers

    private func mapUserPosts(_ dto: CommPageDTO<CommPostDTO>,
                              userId: String) throws -> CommunityUserPostsViewState {
        switch CommunityViewStateMapper.mapUserPosts(dto, userId: userId) {
        case let .success(state):
            return state
        case let .failure(failure):
            XCTFail("映射不应失败：\(failure)")
            throw failure
        }
    }
}
