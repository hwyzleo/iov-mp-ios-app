//
//  ExploreSearchViewState.swift
//  iov
//
//  Created by CR IOS-APP-DSN-CR-031 on 2026/12/11.
//

import Foundation

// MARK: - 搜索域

/// 聚合搜索五域（顺序即服务端响应键顺序与端上 Tab 顺序）
enum ExploreSearchDomain: String, CaseIterable, Equatable {
    case posts
    case users
    case topics
    case groups
    case activities

    /// 请求 query 前缀：`postsPage / postsSize …`
    var queryKey: String { rawValue }
}

// MARK: - 单域结果

/// 单域搜索结果。
///
/// `unavailable` 与「真无结果」是两种事实，视图必须分别渲染「暂不可用」与「暂无内容」。
struct ExploreSearchDomainViewState<Item: Equatable>: Equatable {
    let items: [Item]
    /// 服务端该域命中总数（不可用时无业务含义，按 0 处理）
    let total: Int
    /// 该域页码（0 基）
    let page: Int
    /// 该域页大小
    let size: Int
    let hasMore: Bool
    let unavailable: Bool

    var isEmpty: Bool { items.isEmpty }

    /// 空态语义：仅当「不可用」与「有结果」都不成立时才是真无结果
    var showsEmptyContent: Bool { !unavailable && items.isEmpty }
}

typealias ExploreSearchPostsViewState = ExploreSearchDomainViewState<ExplorePostItemViewState>
typealias ExploreSearchGroupsViewState = ExploreSearchDomainViewState<ExploreGroupItemViewState>
typealias ExploreSearchActivitiesViewState = ExploreSearchDomainViewState<ExploreActivityItemViewState>
typealias ExploreSearchUsersViewState = ExploreSearchDomainViewState<ExploreSearchUserItemViewState>
typealias ExploreSearchTopicsViewState = ExploreSearchDomainViewState<ExploreSearchTopicItemViewState>

// MARK: - 用户 / 话题条目

/// 用户结果：只有昵称与头像，本期仅展示、点击不跳转。
struct ExploreSearchUserItemViewState: Identifiable, Equatable {
    var id: String { userId }
    let userId: String
    let nickname: String?
    let avatarURL: URL?
}

/// 话题结果：名称与帖子数，本期仅展示、点击不跳转。
struct ExploreSearchTopicItemViewState: Identifiable, Equatable {
    var id: String { topicId }
    let topicId: String
    let name: String?
    /// 缺失 / 负数按 nil，不用 0 冒充
    let postCount: Int?
}

// MARK: - 五域聚合

struct ExploreSearchDomainsViewState: Equatable {
    let posts: ExploreSearchPostsViewState
    let users: ExploreSearchUsersViewState
    let topics: ExploreSearchTopicsViewState
    let groups: ExploreSearchGroupsViewState
    let activities: ExploreSearchActivitiesViewState

    /// 五域全部「真无结果」且无域不可用：整页空态
    var showsEmptyContent: Bool {
        !posts.unavailable && !users.unavailable && !topics.unavailable
            && !groups.unavailable && !activities.unavailable
            && posts.items.isEmpty && users.items.isEmpty && topics.items.isEmpty
            && groups.items.isEmpty && activities.items.isEmpty
    }

    /// 回写帖子结果中某个作者的关注态（CR-034：搜索帖子卡片作者关注按钮，不整页重载）
    func applyingPostFollow(followed: Bool, userId: String) -> ExploreSearchDomainsViewState {
        guard !posts.unavailable else { return self }
        let updatedPosts = ExploreSearchPostsViewState(
            items: posts.items.map { $0.userId == userId ? $0.withFollowed(followed) : $0 },
            total: posts.total,
            page: posts.page,
            size: posts.size,
            hasMore: posts.hasMore,
            unavailable: posts.unavailable
        )
        return ExploreSearchDomainsViewState(posts: updatedPosts,
                                             users: users,
                                             topics: topics,
                                             groups: groups,
                                             activities: activities)
    }

    func totalItemCount() -> Int {
        posts.items.count + users.items.count + topics.items.count
            + groups.items.count + activities.items.count
    }
}

struct ExploreSearchViewState: Equatable {
    let keyword: String
    let domains: ExploreSearchDomainsViewState
}
