//
//  ExploreSearchTestSupport.swift
//  iovTests
//
//  Created by CR IOS-APP-DSN-CR-031 on 2026/12/11.
//

import Foundation
import XCTest
@testable import iov

// MARK: - JSON 载荷

/// 单域结果载荷
func exploreSearchDomain(items: [[String: Any]]?,
                         total: Any? = nil,
                         page: Any? = nil,
                         size: Any? = nil,
                         hasMore: Any? = nil,
                         unavailable: Any? = nil) -> [String: Any] {
    var payload: [String: Any] = ["items": items ?? []]
    if let total = total { payload["total"] = total }
    if let page = page { payload["page"] = page }
    if let size = size { payload["size"] = size }
    if let hasMore = hasMore { payload["hasMore"] = hasMore }
    if let unavailable = unavailable { payload["unavailable"] = unavailable }
    return payload
}

/// 五域聚合载荷（缺省域给空结果）
func exploreSearchPayload(keyword: String = "露营",
                          posts: [String: Any]? = nil,
                          users: [String: Any]? = nil,
                          topics: [String: Any]? = nil,
                          groups: [String: Any]? = nil,
                          activities: [String: Any]? = nil) -> [String: Any] {
    return [
        "keyword": keyword,
        "posts": posts ?? exploreSearchDomain(items: []),
        "users": users ?? exploreSearchDomain(items: []),
        "topics": topics ?? exploreSearchDomain(items: []),
        "groups": groups ?? exploreSearchDomain(items: []),
        "activities": activities ?? exploreSearchDomain(items: [])
    ]
}

/// 帖子条目（字段与 CMS `ExploreSearchPostItem` 一致：无 target）
func exploreSearchPost(_ postId: String,
                       userId: String? = "u1",
                       authorName: String? = "阿星",
                       authorAvatarUrl: String? = "https://cdn.example.com/a.png",
                       content: String? = "周末去露营",
                       images: [Any]? = nil,
                       topics: [Any]? = nil,
                       groupId: String? = nil,
                       viewCount: Any? = nil,
                       likeCount: Any? = nil,
                       commentCount: Any? = nil,
                       createdAt: String? = "2026-12-10T08:00:00Z") -> [String: Any] {
    var payload: [String: Any] = ["postId": postId]
    if let userId = userId { payload["userId"] = userId }
    if let authorName = authorName { payload["authorName"] = authorName }
    if let authorAvatarUrl = authorAvatarUrl { payload["authorAvatarUrl"] = authorAvatarUrl }
    if let content = content { payload["content"] = content }
    payload["images"] = images ?? []
    payload["topics"] = topics ?? []
    if let groupId = groupId { payload["groupId"] = groupId }
    if let viewCount = viewCount { payload["viewCount"] = viewCount }
    if let likeCount = likeCount { payload["likeCount"] = likeCount }
    if let commentCount = commentCount { payload["commentCount"] = commentCount }
    if let createdAt = createdAt { payload["createdAt"] = createdAt }
    return payload
}

func exploreSearchUser(_ userId: String,
                       nickname: String? = "阿星",
                       avatarUrl: String? = "https://cdn.example.com/u.png") -> [String: Any] {
    var payload: [String: Any] = ["userId": userId]
    if let nickname = nickname { payload["nickname"] = nickname }
    if let avatarUrl = avatarUrl { payload["avatarUrl"] = avatarUrl }
    return payload
}

func exploreSearchTopic(_ topicId: String,
                        name: String? = "露营",
                        postCount: Any? = 12) -> [String: Any] {
    var payload: [String: Any] = ["topicId": topicId]
    if let name = name { payload["name"] = name }
    if let postCount = postCount { payload["postCount"] = postCount }
    return payload
}

func exploreSearchGroup(_ groupId: String,
                        name: String? = "露营车友会",
                        groupType: String? = "INTEREST",
                        avatar: String? = "https://cdn.example.com/g.png",
                        description: String? = "一起出发",
                        memberCount: Any? = 128,
                        vehicleSeriesName: String? = "星越") -> [String: Any] {
    var payload: [String: Any] = ["groupId": groupId]
    if let name = name { payload["name"] = name }
    if let groupType = groupType { payload["groupType"] = groupType }
    if let avatar = avatar { payload["avatar"] = avatar }
    if let description = description { payload["description"] = description }
    if let memberCount = memberCount { payload["memberCount"] = memberCount }
    if let vehicleSeriesName = vehicleSeriesName { payload["vehicleSeriesName"] = vehicleSeriesName }
    return payload
}

func exploreSearchActivity(_ activityId: String,
                           title: String? = "冬令营",
                           summary: String? = "雪地试驾",
                           cover: [String: Any]? = nil,
                           regionText: String? = "长白山",
                           startAt: String? = "2026-12-20T00:00:00Z",
                           endAt: String? = "2026-12-22T00:00:00Z",
                           phase: String? = "UPCOMING",
                           likeCount: Any? = 5,
                           commentCount: Any? = 2,
                           interactionsUnavailable: Bool? = nil) -> [String: Any] {
    var payload: [String: Any] = ["activityId": activityId]
    if let title = title { payload["title"] = title }
    if let summary = summary { payload["summary"] = summary }
    payload["cover"] = cover ?? exploreImage("https://cdn.example.com/cover.png", width: 1200, height: 900)
    if let regionText = regionText { payload["regionText"] = regionText }
    if let startAt = startAt { payload["startAt"] = startAt }
    if let endAt = endAt { payload["endAt"] = endAt }
    if let phase = phase { payload["phase"] = phase }
    if let likeCount = likeCount { payload["likeCount"] = likeCount }
    if let commentCount = commentCount { payload["commentCount"] = commentCount }
    if let interactionsUnavailable = interactionsUnavailable {
        payload["interactionsUnavailable"] = interactionsUnavailable
    }
    return payload
}

// MARK: - 视图状态构造

func makeSearchPostItem(_ postId: String,
                        authorName: String? = "阿星",
                        content: String? = "周末去露营",
                        likeCount: Int? = 3,
                        commentCount: Int? = 1) -> ExplorePostItemViewState {
    ExplorePostItemViewState(id: postId,
                             postId: postId,
                             userId: "u1",
                             authorName: authorName,
                             authorAvatarURL: nil,
                             content: content,
                             cover: nil,
                             images: [],
                             imageCount: 0,
                             imageLayout: nil,
                             topics: [],
                             groupId: nil,
                             viewCount: nil,
                             likeCount: likeCount,
                             commentCount: commentCount,
                             createdAt: nil,
                             target: .post(postId: postId))
}

func makeSearchGroupItem(_ groupId: String, name: String? = "露营车友会") -> ExploreGroupItemViewState {
    ExploreGroupItemViewState(id: groupId,
                              groupId: groupId,
                              name: name,
                              groupType: "INTEREST",
                              avatarURL: nil,
                              description: "一起出发",
                              memberCount: 128,
                              vehicleSeriesName: "星越",
                              target: .group(groupId: groupId))
}

func makeSearchActivityItem(_ activityId: String, title: String? = "冬令营") -> ExploreActivityItemViewState {
    ExploreActivityItemViewState(id: activityId,
                                 activityId: activityId,
                                 title: title,
                                 summary: "雪地试驾",
                                 cover: nil,
                                 regionText: "长白山",
                                 startAt: nil,
                                 endAt: nil,
                                 phase: .upcoming,
                                 likeCount: 5,
                                 commentCount: 2,
                                 interactionsUnavailable: false,
                                 target: .activity(activityId: activityId))
}

func makeSearchUserItem(_ userId: String, nickname: String? = "阿星") -> ExploreSearchUserItemViewState {
    ExploreSearchUserItemViewState(userId: userId, nickname: nickname, avatarURL: nil)
}

func makeSearchTopicItem(_ topicId: String, name: String? = "露营", postCount: Int? = 12) -> ExploreSearchTopicItemViewState {
    ExploreSearchTopicItemViewState(topicId: topicId, name: name, postCount: postCount)
}

func makeSearchPage<Item: Equatable>(_ items: [Item],
                                     total: Int? = nil,
                                     page: Int = 0,
                                     size: Int = 10,
                                     hasMore: Bool = false,
                                     unavailable: Bool = false) -> ExploreSearchDomainViewState<Item> {
    ExploreSearchDomainViewState(items: items,
                                total: total ?? items.count,
                                page: page,
                                size: size,
                                hasMore: hasMore,
                                unavailable: unavailable)
}

func makeSearchViewState(keyword: String = "露营",
                         posts: ExploreSearchPostsViewState? = nil,
                         users: ExploreSearchUsersViewState? = nil,
                         topics: ExploreSearchTopicsViewState? = nil,
                         groups: ExploreSearchGroupsViewState? = nil,
                         activities: ExploreSearchActivitiesViewState? = nil) -> ExploreSearchViewState {
    ExploreSearchViewState(keyword: keyword,
                           domains: ExploreSearchDomainsViewState(
                               posts: posts ?? makeSearchPage([]),
                               users: users ?? makeSearchPage([]),
                               topics: topics ?? makeSearchPage([]),
                               groups: groups ?? makeSearchPage([]),
                               activities: activities ?? makeSearchPage([])
                           ))
}

// MARK: - 临时 UserDefaults

func makeTemporaryUserDefaults() -> (UserDefaults, String) {
    let suite = "explore-search-tests-\(UUID().uuidString)"
    let defaults = UserDefaults(suiteName: suite)!
    defaults.removePersistentDomain(forName: suite)
    return (defaults, suite)
}
