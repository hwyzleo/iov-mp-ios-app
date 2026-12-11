//
//  ExploreSearchMapperTests.swift
//  iovTests
//
//  Created by CR IOS-APP-DSN-CR-031 on 2026/12/11.
//

import XCTest
@testable import iov

/// TC-031-2：DTO → ViewState 映射（目标合成 / 图片过滤 / 降级语义）。
final class ExploreSearchMapperTests: XCTestCase {

    private func decodeDomain<Item: Codable>(_ payload: [String: Any],
                                             as type: ExploreSearchDomainDTO<Item>.Type) throws -> ExploreSearchDomainDTO<Item> {
        let data = try JSONSerialization.data(withJSONObject: payload)
        return try JSONDecoder().decode(type, from: data)
    }

    // MARK: - 目标合成

    func testPostTargetIsSynthesizedFromPostId() throws {
        let domain = try decodeDomain(exploreSearchDomain(items: [exploreSearchPost("p1")]),
                                      as: ExploreSearchDomainDTO<ExploreSearchPostDTO>.self)
        let mapped = ExploreSearchMapper.mapPosts(domain)
        XCTAssertEqual(mapped.items.count, 1)
        XCTAssertEqual(mapped.items.first?.target, .post(postId: "p1"))
    }

    func testGroupAndActivityTargetsAreSynthesized() throws {
        let groups = try decodeDomain(exploreSearchDomain(items: [exploreSearchGroup("g1")]),
                                      as: ExploreSearchDomainDTO<ExploreSearchGroupDTO>.self)
        let activities = try decodeDomain(exploreSearchDomain(items: [exploreSearchActivity("a1")]),
                                          as: ExploreSearchDomainDTO<ExploreSearchActivityDTO>.self)

        XCTAssertEqual(ExploreSearchMapper.mapGroups(groups).items.first?.target, .group(groupId: "g1"))
        XCTAssertEqual(ExploreSearchMapper.mapActivities(activities).items.first?.target, .activity(activityId: "a1"))
    }

    func testItemsWithoutIdentityAreDropped() throws {
        let posts = try decodeDomain(exploreSearchDomain(items: [["content": "无 id"]]),
                                    as: ExploreSearchDomainDTO<ExploreSearchPostDTO>.self)
        let users = try decodeDomain(exploreSearchDomain(items: [["nickname": "无 id"]]),
                                     as: ExploreSearchDomainDTO<ExploreSearchUserDTO>.self)
        let topics = try decodeDomain(exploreSearchDomain(items: [["name": "无 id"]]),
                                      as: ExploreSearchDomainDTO<ExploreSearchTopicDTO>.self)
        let groups = try decodeDomain(exploreSearchDomain(items: [["name": "无 id"]]),
                                      as: ExploreSearchDomainDTO<ExploreSearchGroupDTO>.self)
        let activities = try decodeDomain(exploreSearchDomain(items: [["title": "无 id"]]),
                                          as: ExploreSearchDomainDTO<ExploreSearchActivityDTO>.self)

        XCTAssertTrue(ExploreSearchMapper.mapPosts(posts).items.isEmpty)
        XCTAssertTrue(ExploreSearchMapper.mapUsers(users).items.isEmpty)
        XCTAssertTrue(ExploreSearchMapper.mapTopics(topics).items.isEmpty)
        XCTAssertTrue(ExploreSearchMapper.mapGroups(groups).items.isEmpty)
        XCTAssertTrue(ExploreSearchMapper.mapActivities(activities).items.isEmpty)
    }

    // MARK: - 帖子图片

    func testPostImagesFilterInvalidAndDuplicateURLsAndDeriveLayout() throws {
        let domain = try decodeDomain(exploreSearchDomain(items: [
            exploreSearchPost("p1",
                              images: ["https://cdn.example.com/1.png",
                                       "https://cdn.example.com/1.png",
                                       "ftp://cdn.example.com/2.png",
                                       "not-a-url",
                                       "https://cdn.example.com/3.png"])
        ]), as: ExploreSearchDomainDTO<ExploreSearchPostDTO>.self)

        let item = ExploreSearchMapper.mapPosts(domain).items.first
        XCTAssertEqual(item?.images.count, 2)
        XCTAssertEqual(item?.imageCount, 2)
        XCTAssertEqual(item?.imageLayout, .twoColumns)
        XCTAssertEqual(item?.cover?.url?.absoluteString, "https://cdn.example.com/1.png")
    }

    func testPostWithoutImagesHasNoLayout() throws {
        let domain = try decodeDomain(exploreSearchDomain(items: [exploreSearchPost("p1", images: [])]),
                                      as: ExploreSearchDomainDTO<ExploreSearchPostDTO>.self)
        let item = ExploreSearchMapper.mapPosts(domain).items.first
        XCTAssertEqual(item?.imageCount, 0)
        XCTAssertNil(item?.imageLayout)
        XCTAssertNil(item?.cover)
    }

    func testPostNegativeCountersBecomeNil() throws {
        let domain = try decodeDomain(exploreSearchDomain(items: [exploreSearchPost("p1",
                                                                                    viewCount: -1,
                                                                                    likeCount: -5,
                                                                                    commentCount: 0)]),
                                      as: ExploreSearchDomainDTO<ExploreSearchPostDTO>.self)
        let item = ExploreSearchMapper.mapPosts(domain).items.first
        XCTAssertNil(item?.viewCount)
        XCTAssertNil(item?.likeCount)
        // 0 是真实读数，必须保留
        XCTAssertEqual(item?.commentCount, 0)
    }

    func testPostTopicsAreNormalizedAndDeduplicated() throws {
        let domain = try decodeDomain(exploreSearchDomain(items: [exploreSearchPost("p1",
                                                                                    topics: [" 露营 ", "露营", "", "雪地"])]),
                                      as: ExploreSearchDomainDTO<ExploreSearchPostDTO>.self)
        XCTAssertEqual(ExploreSearchMapper.mapPosts(domain).items.first?.topics, ["露营", "雪地"])
    }

    func testPostAvatarRequiresHTTPURL() throws {
        let valid = try decodeDomain(exploreSearchDomain(items: [exploreSearchPost("p1",
                                                                                   authorAvatarUrl: "https://cdn.example.com/a.png")]),
                                     as: ExploreSearchDomainDTO<ExploreSearchPostDTO>.self)
        let invalid = try decodeDomain(exploreSearchDomain(items: [exploreSearchPost("p1",
                                                                                     authorAvatarUrl: "file:///tmp/a.png")]),
                                       as: ExploreSearchDomainDTO<ExploreSearchPostDTO>.self)
        XCTAssertNotNil(ExploreSearchMapper.mapPosts(valid).items.first?.authorAvatarURL)
        XCTAssertNil(ExploreSearchMapper.mapPosts(invalid).items.first?.authorAvatarURL)
    }

    // MARK: - 活动计数降级

    func testActivityInteractionCountersAreDroppedWhenUnavailable() throws {
        let domain = try decodeDomain(exploreSearchDomain(items: [
            exploreSearchActivity("a1", likeCount: 9, commentCount: 3, interactionsUnavailable: true)
        ]), as: ExploreSearchDomainDTO<ExploreSearchActivityDTO>.self)

        let item = ExploreSearchMapper.mapActivities(domain).items.first
        XCTAssertNil(item?.likeCount)
        XCTAssertNil(item?.commentCount)
        XCTAssertEqual(item?.interactionsUnavailable, true)
        XCTAssertTrue(item?.showsMetrics ?? false)
    }

    func testActivityPhaseAndTimesAreMapped() throws {
        let domain = try decodeDomain(exploreSearchDomain(items: [
            exploreSearchActivity("a1", phase: "ONGOING")
        ]), as: ExploreSearchDomainDTO<ExploreSearchActivityDTO>.self)

        let item = ExploreSearchMapper.mapActivities(domain).items.first
        XCTAssertEqual(item?.phase, .ongoing)
        XCTAssertNotNil(item?.startAt)
        XCTAssertNotNil(item?.endAt)
    }

    // MARK: - 用户 / 话题

    func testUserAndTopicMappingKeepsIdentityAndDropsNegativeCount() throws {
        let users = try decodeDomain(exploreSearchDomain(items: [exploreSearchUser("u1")]),
                                     as: ExploreSearchDomainDTO<ExploreSearchUserDTO>.self)
        let topics = try decodeDomain(exploreSearchDomain(items: [exploreSearchTopic("t1", postCount: -3)]),
                                      as: ExploreSearchDomainDTO<ExploreSearchTopicDTO>.self)

        let user = ExploreSearchMapper.mapUsers(users).items.first
        XCTAssertEqual(user?.id, "u1")
        XCTAssertEqual(user?.nickname, "阿星")

        let topic = ExploreSearchMapper.mapTopics(topics).items.first
        XCTAssertEqual(topic?.id, "t1")
        XCTAssertNil(topic?.postCount)
    }

    // MARK: - 域降级语义

    func testUnavailableDomainDropsItemsAndKeepsFlag() throws {
        let domain = try decodeDomain(exploreSearchDomain(items: [exploreSearchPost("p1")],
                                                          total: 10,
                                                          page: 2,
                                                          size: 10,
                                                          hasMore: true,
                                                          unavailable: true),
                                      as: ExploreSearchDomainDTO<ExploreSearchPostDTO>.self)
        let mapped = ExploreSearchMapper.mapPosts(domain)
        XCTAssertTrue(mapped.items.isEmpty)
        XCTAssertTrue(mapped.unavailable)
        XCTAssertFalse(mapped.hasMore)
        XCTAssertFalse(mapped.showsEmptyContent)
    }

    func testMissingDomainIsTreatedAsUnavailable() {
        let mapped = ExploreSearchMapper.mapPosts(nil)
        XCTAssertTrue(mapped.unavailable)
        XCTAssertTrue(mapped.items.isEmpty)
    }

    func testEmptyDomainWithZeroTotalIsEmptyContentNotUnavailable() throws {
        let domain = try decodeDomain(exploreSearchDomain(items: [], total: 0, page: 0, size: 10,
                                                          hasMore: false, unavailable: false),
                                      as: ExploreSearchDomainDTO<ExploreSearchPostDTO>.self)
        let mapped = ExploreSearchMapper.mapPosts(domain)
        XCTAssertFalse(mapped.unavailable)
        XCTAssertTrue(mapped.showsEmptyContent)
    }

    func testAggregatedEmptyStateRequiresAllDomainsEmptyAndAvailable() {
        let allEmpty = ExploreSearchMapper.mapSearch(ExploreSearchDTO(keyword: "x",
                                                                      posts: nil,
                                                                      users: nil,
                                                                      topics: nil,
                                                                      groups: nil,
                                                                      activities: nil))
        // 缺域按不可用处理：整体不得显示「真无结果」
        XCTAssertFalse(allEmpty.domains.showsEmptyContent)

        let domains = ExploreSearchDomainsViewState(
            posts: makeSearchPage([ExplorePostItemViewState]()),
            users: makeSearchPage([ExploreSearchUserItemViewState]()),
            topics: makeSearchPage([ExploreSearchTopicItemViewState]()),
            groups: makeSearchPage([ExploreGroupItemViewState]()),
            activities: makeSearchPage([ExploreActivityItemViewState]())
        )
        XCTAssertTrue(ExploreSearchViewState(keyword: "x", domains: domains).domains.showsEmptyContent)

        let withUnavailable = ExploreSearchDomainsViewState(
            posts: makeSearchPage([ExplorePostItemViewState](), unavailable: true),
            users: domains.users,
            topics: domains.topics,
            groups: domains.groups,
            activities: domains.activities
        )
        XCTAssertFalse(withUnavailable.showsEmptyContent)
    }

    func testKeywordIsPreserved() throws {
        let dto = try JSONDecoder().decode(ExploreSearchDTO.self,
                                           from: JSONSerialization.data(withJSONObject: exploreSearchPayload(keyword: "露营")))
        XCTAssertEqual(ExploreSearchMapper.mapSearch(dto).keyword, "露营")
    }
}
