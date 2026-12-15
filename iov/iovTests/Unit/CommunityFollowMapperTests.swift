//
//  CommunityFollowMapperTests.swift
//  iovTests
//
//  Created by CR IOS-APP-DSN-CR-034 on 2026/12/12.
//

import XCTest
@testable import iov

/// §42.4：关注结果 / 他人主页 / 用户引用分页的纯映射。
final class CommunityFollowMapperTests: XCTestCase {

    // MARK: - 关注结果

    func testFollowResultMapsServerConfirmation() {
        let state = CommunityViewStateMapper.mapFollowResult(CommFollowDTO(followed: true, followerCount: 12))

        XCTAssertTrue(state.followed)
        XCTAssertEqual(state.followerCount, 12)
    }

    func testFollowResultNormalizesNegativeCountToZero() {
        let state = CommunityViewStateMapper.mapFollowResult(CommFollowDTO(followed: false, followerCount: -5))

        XCTAssertFalse(state.followed)
        XCTAssertEqual(state.followerCount, 0, "负值不展示为负数读数")
    }

    func testFollowResultClampsOverflow() {
        let state = CommunityViewStateMapper.mapFollowResult(CommFollowDTO(followed: true, followerCount: Int64.max))

        XCTAssertEqual(state.followerCount, Int.max)
    }

    // MARK: - 帖子作者关注态（mkt-comm 直连列表）

    func testMapPostCarriesServerFollowedState() throws {
        let json: [String: Any] = [
            "postId": "p1",
            "userId": "u-1",
            "content": "正文",
            "images": [],
            "topics": [],
            "stat": ["likeCount": 1, "commentCount": 2, "viewCount": 3],
            "followed": true,
            "createdAt": "2026-12-12T08:00:00Z"
        ]
        let dto = try JSONDecoder().decode(CommPostDTO.self,
                                           from: JSONSerialization.data(withJSONObject: json))

        let state = CommunityViewStateMapper.mapPost(dto)

        XCTAssertEqual(state?.followed, true, "群帖子等 mkt-comm 直连列表带真实关注态")
    }

    func testMapPostItemPassesThroughOptionalFollowedFromCms() throws {
        func decode(_ payload: [String: Any]) throws -> ExploreItemDTO {
            try JSONDecoder().decode(ExploreItemDTO.self, from: JSONSerialization.data(withJSONObject: payload))
        }
        var base: [String: Any] = [
            "itemType": "POST",
            "postId": "p1",
            "userId": "u-1",
            "content": "正文",
            "images": [],
            "topics": [],
            "createdAt": "2026-12-12T08:00:00Z",
            "target": ["type": "POST", "postId": "p1"]
        ]

        let withoutField = ExploreViewStateMapper.mapPostItem(try decode(base))
        XCTAssertNil(withoutField?.followed, "CMS 未下发关注态时为 nil（卡片不渲染按钮，不伪造）")

        base["followed"] = true
        let withField = ExploreViewStateMapper.mapPostItem(try decode(base))
        XCTAssertEqual(withField?.followed, true, "上游补齐 followed 后无需客户端改动即生效")
    }

    func testPageAppliesAuthorFollowInCommunityFeed() {
        let page = ExplorePageViewState(
            schemaVersion: 1,
            channelCode: "RECOMMEND",
            channelName: "推荐",
            releaseId: "r1",
            publishedAt: nil,
            components: [
                ExploreComponentViewState(id: "c1",
                                          sortNo: 1,
                                          title: nil,
                                          content: .communityFeed(ExploreCommunityFeedComponentViewState(
                                            sort: nil,
                                            items: [communityPostState("p1", followed: nil),
                                                    communityPostState("p2", followed: nil)],
                                            hasMore: false,
                                            nextCursor: nil)))
            ]
        )

        let updated = page.applyingAuthorFollow(followed: true, userId: "u-1")

        XCTAssertEqual(updated.communityFeed(componentId: "c1")?.items.map(\.followed), [true, true])
        XCTAssertEqual(page.communityFeed(componentId: "c1")?.items.map(\.followed), [nil, nil], "原页面不被就地修改")
    }

    // MARK: - 他人主页

    func testUserProfileMapsHeaderFields() throws {
        let dto = makeCommProfile(userId: "u-1",
                                  postCount: 7,
                                  followerCount: 11,
                                  followeeCount: 13,
                                  isSelf: false,
                                  followed: true)
        let state = try CommunityViewStateMapper.mapUserProfile(dto, expectedUserId: "u-1").get()

        XCTAssertEqual(state.userId, "u-1")
        XCTAssertEqual(state.followerCount, 11)
        XCTAssertEqual(state.followeeCount, 13)
        XCTAssertEqual(state.postCount, 7)
        XCTAssertTrue(state.followed)
        XCTAssertFalse(state.isSelf)
        XCTAssertTrue(state.profileVisible)
        XCTAssertTrue(state.showsFollowButton)
    }

    func testUserProfileHidesFollowButtonForSelf() throws {
        let dto = makeCommProfile(userId: "u-1", isSelf: true, followed: false)
        let state = try CommunityViewStateMapper.mapUserProfile(dto, expectedUserId: "u-1").get()

        XCTAssertTrue(state.isSelf)
        XCTAssertFalse(state.showsFollowButton, "本人主页不展示关注按钮")
    }

    func testUserProfileNormalizesNicknameAvatarAndNegativeCounts() throws {
        var dto = makeCommProfile(userId: "u-1", postCount: -1, followerCount: -2, followeeCount: -3)
        dto.nickname = "  "
        dto.avatarUrl = "not-a-url"

        let state = try CommunityViewStateMapper.mapUserProfile(dto, expectedUserId: "u-1").get()

        XCTAssertNil(state.nickname, "空白昵称归一 nil，不伪造占位串")
        XCTAssertNil(state.avatarURL, "非法头像地址丢弃")
        XCTAssertEqual(state.postCount, 0)
        XCTAssertEqual(state.followerCount, 0)
        XCTAssertEqual(state.followeeCount, 0)
    }

    func testUserProfileRejectsMismatchedEchoedUserId() {
        let dto = makeCommProfile(userId: "u-other")

        let result = CommunityViewStateMapper.mapUserProfile(dto, expectedUserId: "u-1")

        guard case .failure(.invalidResponse) = result else {
            return XCTFail("回显 userId 与请求不一致必须拒绝")
        }
    }

    func testUserProfileToleratesEmptyEchoedUserId() throws {
        let dto = makeCommProfile(userId: "")

        let state = try CommunityViewStateMapper.mapUserProfile(dto, expectedUserId: "u-1").get()

        XCTAssertEqual(state.userId, "u-1", "缺回显时以请求 userId 为准")
    }

    func testInvisibleProfileCarriesNoFakeCounts() {
        let state = CommunityUserProfileViewState.invisible(userId: "u-1")

        XCTAssertFalse(state.profileVisible)
        XCTAssertEqual(state.followerCount, 0)
        XCTAssertEqual(state.followeeCount, 0)
        XCTAssertEqual(state.postCount, 0)
        XCTAssertFalse(state.showsFollowButton)
    }

    // MARK: - 用户引用分页

    func testUserRefFiltersMissingUserIdAndInvalidAvatar() {
        let valid = CommunityViewStateMapper.mapUserRef(CommUserRefDTO(userId: "u-1",
                                                                       nickname: "车友",
                                                                       avatarUrl: "https://cdn.example.com/a.png",
                                                                       followed: true))
        let missingId = CommunityViewStateMapper.mapUserRef(CommUserRefDTO(userId: "  "))
        let badAvatar = CommunityViewStateMapper.mapUserRef(CommUserRefDTO(userId: "u-2",
                                                                           nickname: nil,
                                                                           avatarUrl: "ftp://x/y.png",
                                                                           followed: false))

        XCTAssertEqual(valid?.userId, "u-1")
        XCTAssertEqual(valid?.nickname, "车友")
        XCTAssertNotNil(valid?.avatarURL)
        XCTAssertTrue(valid?.followed == true)
        XCTAssertNil(missingId, "缺 userId 的条目丢弃")
        XCTAssertNotNil(badAvatar)
        XCTAssertNil(badAvatar?.avatarURL, "非 http(s) 头像丢弃")
    }

    func testUserRefPageMapsItemsAndHasMore() throws {
        let dto = CommPageDTO<CommUserRefDTO>(items: [CommUserRefDTO(userId: "u-1"),
                                                      CommUserRefDTO(userId: ""),
                                                      CommUserRefDTO(userId: "u-2")],
                                              total: 21,
                                              page: 0,
                                              size: 20)
        let state = try CommunityViewStateMapper.mapUserRefPage(dto, userId: "u-1").get()

        XCTAssertEqual(state.userId, "u-1")
        XCTAssertEqual(state.items.map(\.userId), ["u-1", "u-2"])
        XCTAssertEqual(state.total, 21)
        XCTAssertTrue(state.hasMore)
    }

    func testUserRefPageLastPageHasNoMore() throws {
        let dto = CommPageDTO<CommUserRefDTO>(items: [CommUserRefDTO(userId: "u-1")],
                                              total: 21,
                                              page: 1,
                                              size: 20)
        let state = try CommunityViewStateMapper.mapUserRefPage(dto, userId: "u-1").get()

        XCTAssertFalse(state.hasMore, "(page+1)*size < total")
    }

    func testUserRefPageNormalizesNegativeMetadata() throws {
        let dto = CommPageDTO<CommUserRefDTO>(items: [],
                                              total: -1,
                                              page: -2,
                                              size: -3)
        let state = try CommunityViewStateMapper.mapUserRefPage(dto, userId: "u-1").get()

        XCTAssertEqual(state.total, 0)
        XCTAssertEqual(state.page, 0)
        XCTAssertEqual(state.size, 0)
        XCTAssertFalse(state.hasMore)
    }

    func testUserRefPageHasMoreGuardsOverflow() {
        XCTAssertFalse(CommunityViewStateMapper.hasMoreUserPosts(page: Int.max, size: 20, total: Int.max))
        XCTAssertFalse(CommunityViewStateMapper.hasMoreUserPosts(page: Int.max - 1, size: Int.max, total: Int.max))
        XCTAssertFalse(CommunityViewStateMapper.hasMoreUserPosts(page: 0, size: 0, total: 100))
    }
}
