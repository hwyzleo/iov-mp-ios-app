//
//  CommunityDecodingTests.swift
//  iovTests
//
//  Created by CR IOS-APP-DSN-CR-026 on 2026/12/08.
//

import XCTest
@testable import iov

/// §34.10：社区组件 / 帖子 / 社群 / 评论 DTO 解码契约。
final class CommunityDecodingTests: XCTestCase {

    // MARK: - 探索页组件

    func testCommunityComponentsDecodeAndMap() throws {
        let payload = explorePage(channelCode: "recommend",
                                  components: [
                                    communityFeedComponent("feed-1",
                                                           items: [communityPostItem("post-1")],
                                                           hasMore: true,
                                                           nextCursor: "cursor-1",
                                                           sort: "HOT"),
                                    communityGroupComponent("group-1",
                                                            items: [communityGroupItem("group-1")],
                                                            total: 12,
                                                            page: 0,
                                                            size: 10,
                                                            hasMore: true,
                                                            groupType: "CAR_FRIEND",
                                                            columns: 3)
                                  ])
        let page = try mapExplorePage(payload)

        guard case let .communityFeed(feed) = page.components[0].content else {
            return XCTFail("expected community feed")
        }
        XCTAssertEqual(feed.sort, "hot")
        XCTAssertEqual(feed.items.map(\.postId), ["post-1"])
        XCTAssertEqual(feed.nextCursor, "cursor-1")
        XCTAssertTrue(feed.hasMore)

        guard case let .communityGroup(group) = page.components[1].content else {
            return XCTFail("expected community group")
        }
        XCTAssertEqual(group.columns, 3)
        XCTAssertEqual(group.groupType, "CAR_FRIEND")
        XCTAssertEqual(group.total, 12)
        XCTAssertEqual(group.items.map(\.groupId), ["group-1"])
        XCTAssertTrue(group.hasMore)
    }

    func testCommunityComponentTitleIsMapped() throws {
        let page = try mapExplorePage(explorePage(channelCode: "recommend",
                                                  components: [
                                                    communityFeedComponent("feed-1", items: [], title: "社区热帖"),
                                                    communityGroupComponent("group-1", items: [], title: "推荐社群")
                                                  ]))
        XCTAssertEqual(page.components.map(\.title), ["社区热帖", "推荐社群"],
                       "CMS 配置的组件标题必须进入视图状态，不得在映射层丢弃")
    }

    func testCommunityFeedRequiresNextCursorForHasMore() throws {
        var component = communityFeedComponent("feed-1", items: [])
        component["hasMore"] = true // 故意缺 nextCursor
        let page = try mapExplorePage(explorePage(channelCode: "recommend", components: [component]))
        guard case let .communityFeed(feed) = page.components[0].content else {
            return XCTFail("expected community feed")
        }
        XCTAssertFalse(feed.hasMore)
        XCTAssertNil(feed.nextCursor)
    }

    func testCommunityGroupHasMoreCrossCheckedByTotal() throws {
        // 服务端 hasMore=true，但 page/size 已覆盖全部 total → 判无更多
        let component = communityGroupComponent("group-1",
                                                items: [communityGroupItem("g1"), communityGroupItem("g2")],
                                                total: 2,
                                                page: 0,
                                                size: 10,
                                                hasMore: true)
        let page = try mapExplorePage(explorePage(channelCode: "recommend", components: [component]))
        guard case let .communityGroup(group) = page.components[0].content else {
            return XCTFail("expected community group")
        }
        XCTAssertFalse(group.hasMore)
    }

    func testCommunityGroupColumnsFallbackToTwo() throws {
        let component = communityGroupComponent("group-1", items: [], columns: 5)
        let page = try mapExplorePage(explorePage(channelCode: "recommend", components: [component]))
        guard case let .communityGroup(group) = page.components[0].content else {
            return XCTFail("expected community group")
        }
        XCTAssertEqual(group.columns, 2)
    }

    func testPostItemWithNullAuthorKeepsAuthorEmpty() throws {
        var item = communityPostItem("post-1")
        item["authorName"] = NSNull()
        item["authorAvatarUrl"] = NSNull()
        let page = try mapExplorePage(explorePage(channelCode: "recommend",
                                                  components: [communityFeedComponent("feed-1", items: [item])]))
        guard case let .communityFeed(feed) = page.components[0].content else {
            return XCTFail("expected community feed")
        }
        XCTAssertNil(feed.items[0].authorName)
        XCTAssertNil(feed.items[0].authorAvatarURL)
    }

    func testPostTargetPostAndGroupTargetGroup() throws {
        var post = communityPostItem("post-1")
        post["target"] = ["type": "POST", "postId": "post-1"]
        var group = communityGroupItem("group-1")
        group["target"] = ["type": "GROUP", "groupId": "group-1"]
        let page = try mapExplorePage(explorePage(channelCode: "recommend",
                                                  components: [communityFeedComponent("feed-1", items: [post]),
                                                               communityGroupComponent("group-1", items: [group])]))
        guard case let .communityFeed(feed) = page.components[0].content,
              case let .communityGroup(grid) = page.components[1].content else {
            return XCTFail("expected components")
        }
        XCTAssertEqual(feed.items[0].target, .post(postId: "post-1"))
        XCTAssertEqual(grid.items[0].target, .group(groupId: "group-1"))
    }

    func testPostTargetMissingIdIsInvalid() throws {
        var post = communityPostItem("post-1")
        post["target"] = ["type": "POST"]
        let page = try mapExplorePage(explorePage(channelCode: "recommend",
                                                  components: [communityFeedComponent("feed-1", items: [post])]))
        guard case let .communityFeed(feed) = page.components[0].content else {
            return XCTFail("expected community feed")
        }
        XCTAssertEqual(feed.items[0].target, .invalid)
    }

    // MARK: - 分页响应

    func testCommunityFeedPageMismatchReleaseIsReleaseChanged() throws {
        let dto = try decodeExplore(ExploreCommunityFeedPageDTO.self, [
            "releaseId": "release-2",
            "componentId": "feed-1",
            "items": [],
            "hasMore": false
        ])
        switch ExploreViewStateMapper.mapCommunityFeedPage(dto,
                                                           expectedReleaseId: "release-1",
                                                           expectedComponentId: "feed-1") {
        case .failure(.releaseChanged):
            break
        default:
            XCTFail("expected releaseChanged")
        }
    }

    func testCommunityFeedPageMismatchComponentIsInvalidArgument() throws {
        let dto = try decodeExplore(ExploreCommunityFeedPageDTO.self, [
            "releaseId": "release-1",
            "componentId": "other",
            "items": [],
            "hasMore": false
        ])
        switch ExploreViewStateMapper.mapCommunityFeedPage(dto,
                                                           expectedReleaseId: "release-1",
                                                           expectedComponentId: "feed-1") {
        case .failure(.invalidArgument):
            break
        default:
            XCTFail("expected invalidArgument")
        }
    }

    func testCommunityGroupPageUsesExpectedPageWhenServerOmitsIt() throws {
        let dto = try decodeExplore(ExploreCommunityGroupPageDTO.self, [
            "releaseId": "release-1",
            "componentId": "group-1",
            "items": [communityGroupItem("g1")],
            "total": 30,
            "size": 10,
            "hasMore": true
        ])
        switch ExploreViewStateMapper.mapCommunityGroupPage(dto,
                                                            expectedReleaseId: "release-1",
                                                            expectedComponentId: "group-1",
                                                            expectedPage: 1) {
        case let .success(page):
            XCTAssertEqual(page.page, 1)
            XCTAssertTrue(page.hasMore)
        case let .failure(failure):
            XCTFail("unexpected failure \(failure)")
        }
    }

    // MARK: - 社区域 DTO

    func testCommPostTolerantDecoding() throws {
        let payload: [String: Any] = [
            "postId": "post-1",
            "userId": 123,
            "authorName": "  ",
            "images": ["https://example.com/1.png", 42],
            "topics": NSNull(),
            "stat": ["viewCount": "10", "likeCount": 2, "commentCount": NSNull()],
            "liked": 1,
            "createdAt": 1_700_000_000_000
        ]
        let dto = try decodeExplore(CommPostDTO.self, payload)
        XCTAssertEqual(dto.postId, "post-1")
        XCTAssertNil(dto.userId, "数字 userId 非契约形态，不猜测")
        XCTAssertNil(dto.authorName, "空白昵称视为缺失")
        XCTAssertEqual(dto.images.count, 1, "非法元素丢弃")
        XCTAssertTrue(dto.topics.isEmpty)
        XCTAssertEqual(dto.stat?.viewCount, 10)
        XCTAssertNil(dto.stat?.commentCount, "缺失计数为 nil，不用 0 冒充")
        XCTAssertTrue(dto.liked)
        XCTAssertNotNil(dto.createdAt)
    }

    func testCommCommentDecoding() throws {
        let dto = try decodeExplore(CommCommentDTO.self, communityCommentDTO("c1", replyCount: 2))
        XCTAssertEqual(dto.commentId, "c1")
        XCTAssertEqual(dto.replyCount, 2)
        XCTAssertEqual(dto.authorName, "评论者")
        XCTAssertNotNil(dto.createdAt)
    }

    func testCommPageAndDetailDecoding() throws {
        let pagePayload = communityPage([communityCommentDTO("c1"), communityCommentDTO("c2")],
                                       total: 5,
                                       page: 0,
                                       size: 20)
        let page = try decodeExplore(CommPageDTO<CommCommentDTO>.self, pagePayload)
        XCTAssertEqual(page.items.count, 2)
        XCTAssertEqual(page.total, 5)
        XCTAssertEqual(page.size, 20)

        let detail = try decodeExplore(CommPostDetailDTO.self, [
            "post": communityPostDTO("post-1"),
            "comments": pagePayload
        ])
        XCTAssertEqual(detail.post?.postId, "post-1")
        XCTAssertEqual(detail.comments?.items.count, 2)
    }

    func testCommGroupDecoding() throws {
        let dto = try decodeExplore(CommGroupDTO.self,
                                    communityGroupDTO("group-1", memberCount: 12, relation: "MEMBER"))
        XCTAssertEqual(dto.groupId, "group-1")
        XCTAssertEqual(dto.memberCount, 12)
        XCTAssertEqual(dto.relation, "MEMBER")
        XCTAssertEqual(dto.vehicleSeriesName, "XREHC")
    }

    func testEmptyOptionalFieldsDoNotThrow() throws {
        let dto = try decodeExplore(CommPostDTO.self, ["postId": "post-1"])
        XCTAssertTrue(dto.images.isEmpty)
        XCTAssertNil(dto.stat)
        XCTAssertFalse(dto.liked)
    }
}
