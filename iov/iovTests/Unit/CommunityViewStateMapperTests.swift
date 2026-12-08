//
//  CommunityViewStateMapperTests.swift
//  iovTests
//
//  Created by CR IOS-APP-DSN-CR-026 on 2026/12/08.
//

import XCTest
@testable import iov

/// §34.3 / §34.9：社区域 DTO → ViewState 映射（作者缺失、计数、图片、分页）。
final class CommunityViewStateMapperTests: XCTestCase {

    func testMapPostKeepsReadOnlyMetricsAndDropsInvalidImages() throws {
        let dto = try decodeExplore(CommPostDTO.self, communityPostDTO(
            "post-1",
            images: ["https://example.com/1.png", "not-a-url", "file:///tmp/a.png", "https://example.com/1.png"],
            topics: [" 车友 ", "", "车友", "自驾"]
        ))
        let post = try XCTUnwrap(CommunityViewStateMapper.mapPost(dto))

        XCTAssertEqual(post.postId, "post-1")
        XCTAssertEqual(post.images.count, 1, "非法 / 重复图片丢弃")
        XCTAssertEqual(post.imageCount, 1)
        XCTAssertEqual(post.imageLayout, .single)
        XCTAssertEqual(post.topics, ["车友", "自驾"])
        XCTAssertEqual(post.viewCount, 10)
        XCTAssertEqual(post.likeCount, 2)
        XCTAssertEqual(post.commentCount, 1)
        XCTAssertEqual(post.target, .post(postId: "post-1"))
    }

    func testMapPostTreatsNegativeCountsAsMissing() throws {
        let dto = try decodeExplore(CommPostDTO.self, communityPostDTO("post-1",
                                                                       viewCount: -1,
                                                                       likeCount: -2,
                                                                       commentCount: 0))
        let post = try XCTUnwrap(CommunityViewStateMapper.mapPost(dto))
        XCTAssertNil(post.viewCount)
        XCTAssertNil(post.likeCount)
        XCTAssertEqual(post.commentCount, 0, "0 是真实读数，必须保留")
    }

    func testMapPostRejectsEmptyPostId() throws {
        let dto = try decodeExplore(CommPostDTO.self, ["postId": ""])
        XCTAssertNil(CommunityViewStateMapper.mapPost(dto))
    }

    func testMapCommentCanDeleteOnlyForCurrentUser() {
        let comment = communityCommentState("c1")
        XCTAssertTrue(comment.canDelete(currentUserId: "u-c1"))
        XCTAssertFalse(comment.canDelete(currentUserId: "u-other"))
        XCTAssertFalse(comment.canDelete(currentUserId: nil))
        XCTAssertFalse(comment.canDelete(currentUserId: "  "))
    }

    func testMapPostDetailRejectsMismatchedPost() throws {
        let dto = try decodeExplore(CommPostDetailDTO.self, [
            "post": communityPostDTO("post-2"),
            "comments": communityPage([], total: 0, page: 0, size: 20)
        ])
        switch CommunityViewStateMapper.mapPostDetail(dto, expectedPostId: "post-1") {
        case .failure(.invalidResponse):
            break
        default:
            XCTFail("expected invalidResponse for mismatched post")
        }
    }

    func testMapPostDetailMapsRootCommentPage() throws {
        let dto = try decodeExplore(CommPostDetailDTO.self, [
            "post": communityPostDTO("post-1"),
            "comments": communityPage([communityCommentDTO("c1", replyCount: 2)],
                                      total: 3,
                                      page: 0,
                                      size: 20)
        ])
        guard case let .success(detail) = CommunityViewStateMapper.mapPostDetail(dto, expectedPostId: "post-1") else {
            return XCTFail("expected success")
        }
        XCTAssertEqual(detail.comments.map(\.id), ["c1"])
        XCTAssertEqual(detail.comments[0].replyCount, 2)
        XCTAssertEqual(detail.commentTotal, 3)
        XCTAssertEqual(detail.commentSize, 20)
    }

    func testMapRepliesComputesHasMore() throws {
        let dto = try decodeExplore(CommPageDTO<CommCommentDTO>.self,
                                    communityPage([communityCommentDTO("c1"), communityCommentDTO("c2")],
                                                  total: 5,
                                                  page: 0,
                                                  size: 2))
        guard case let .success(page) = CommunityViewStateMapper.mapReplies(dto, rootId: "c-root") else {
            return XCTFail("expected success")
        }
        XCTAssertEqual(page.rootId, "c-root")
        XCTAssertTrue(page.hasMore)
        XCTAssertEqual(page.items.map(\.id), ["c1", "c2"])
    }

    func testMapRepliesStopsWhenPageFilled() throws {
        let dto = try decodeExplore(CommPageDTO<CommCommentDTO>.self,
                                    communityPage([communityCommentDTO("c1")],
                                                  total: 1,
                                                  page: 0,
                                                  size: 20))
        guard case let .success(page) = CommunityViewStateMapper.mapReplies(dto, rootId: "c-root") else {
            return XCTFail("expected success")
        }
        XCTAssertFalse(page.hasMore)
    }

    func testMapGroupMapsFieldsAndRejectsMismatch() throws {
        let dto = try decodeExplore(CommGroupDTO.self,
                                    communityGroupDTO("group-1", memberCount: 12, relation: "MEMBER"))
        guard case let .success(group) = CommunityViewStateMapper.mapGroup(dto, expectedGroupId: "group-1") else {
            return XCTFail("expected success")
        }
        XCTAssertEqual(group.name, "车友群")
        XCTAssertEqual(group.groupType, "CAR_FRIEND")
        XCTAssertEqual(group.vehicleSeriesName, "XREHC")
        XCTAssertEqual(group.memberCount, 12)
        XCTAssertEqual(group.relation, "MEMBER")

        switch CommunityViewStateMapper.mapGroup(dto, expectedGroupId: "group-2") {
        case .failure(.invalidResponse):
            break
        default:
            XCTFail("expected invalidResponse for mismatched group")
        }
    }

    func testMapGroupPostsComputesHasMoreAndMapsItems() throws {
        let dto = try decodeExplore(CommPageDTO<CommPostDTO>.self,
                                    communityPage([communityPostDTO("p1"), communityPostDTO("p2")],
                                                  total: 30,
                                                  page: 1,
                                                  size: 10))
        guard case let .success(page) = CommunityViewStateMapper.mapGroupPosts(dto, groupId: "group-1") else {
            return XCTFail("expected success")
        }
        XCTAssertEqual(page.groupId, "group-1")
        XCTAssertEqual(page.items.map(\.postId), ["p1", "p2"])
        XCTAssertTrue(page.hasMore)
    }

    func testImageLayoutDerivedFromCount() {
        XCTAssertEqual(ExploreViewStateMapper.resolveImageLayout(declared: nil, count: 0), nil)
        XCTAssertEqual(ExploreViewStateMapper.resolveImageLayout(declared: nil, count: 1), .single)
        XCTAssertEqual(ExploreViewStateMapper.resolveImageLayout(declared: nil, count: 2), .twoColumns)
        XCTAssertEqual(ExploreViewStateMapper.resolveImageLayout(declared: nil, count: 4), .twoByTwo)
        XCTAssertEqual(ExploreViewStateMapper.resolveImageLayout(declared: nil, count: 10), .nineGridWithCount)
    }
}
