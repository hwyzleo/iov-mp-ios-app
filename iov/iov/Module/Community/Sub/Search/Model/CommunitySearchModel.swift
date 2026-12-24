//
//  CommunitySearchModel.swift
//  iov
//
//  Created by CR IOS-APP-DSN-CR-031 on 2026/12/11.
//

import SwiftUI

final class CommunitySearchModel: ObservableObject, CommunitySearchModelStateProtocol {
    @Published private(set) var query = ""
    @Published private(set) var submittedKeyword: String?
    @Published private(set) var selectedTab: ExploreSearchTab = .all
    @Published private(set) var contentState: CommunitySearchTypes.Model.ContentState = .idle
    @Published private(set) var domains: ExploreSearchDomainsViewState?
    @Published private(set) var history: [String] = []
    @Published private(set) var isKeywordInvalid = false
    @Published private(set) var loadingMoreTabs: Set<ExploreSearchTab> = []
    @Published private(set) var presentationError: ExploreFailure?
    @Published private(set) var followingUserIds: Set<String> = []
    @Published private(set) var followError: CommunityFailure?
}

// MARK: - Action Protocol

extension CommunitySearchModel: CommunitySearchModelActionProtocol {

    func displayLoading() {
        if domains == nil {
            contentState = .loading
        }
    }

    func displayError(text: String) {
        displaySearchError(.unknown)
    }

    func updateQuery(_ text: String) {
        query = text
        isKeywordInvalid = false
    }

    func displayKeywordInvalid() {
        isKeywordInvalid = true
    }

    /// 关键词变化即整页重载：清空旧结果与旧分页，避免旧关键词数据串入新结果
    func beginSearch(keyword: String) {
        query = keyword
        submittedKeyword = keyword
        isKeywordInvalid = false
        domains = nil
        contentState = .loading
        loadingMoreTabs.removeAll()
        presentationError = nil
    }

    func applySearch(_ search: ExploreSearchViewState) {
        domains = search.domains
        contentState = search.domains.showsEmptyContent ? .empty : .content
        loadingMoreTabs.removeAll()
        presentationError = nil
    }

    func displaySearchError(_ failure: ExploreFailure) {
        loadingMoreTabs.removeAll()
        if domains == nil {
            contentState = .error(failure)
        } else {
            presentationError = failure
        }
    }

    func selectTab(_ tab: ExploreSearchTab) {
        selectedTab = tab
    }

    func beginLoadMore(tab: ExploreSearchTab) {
        loadingMoreTabs.insert(tab)
        presentationError = nil
    }

    func beginFollow(userId: String) {
        followingUserIds.insert(userId)
    }

    func endFollow(userId: String) {
        followingUserIds.remove(userId)
    }

    func applyFollowResult(userId: String, followed: Bool) {
        guard let current = domains else { return }
        domains = current.applyingPostFollow(followed: followed, userId: userId)
    }

    func setFollowError(_ failure: CommunityFailure?) {
        followError = failure
    }

    func applyDomainPage(_ page: CommunitySearchDomainPage) {
        guard let current = domains else { return }
        loadingMoreTabs.remove(page.tab)
        switch page {
        case let .posts(next):
            domains = ExploreSearchDomainsViewState(
                posts: Self.merge(current.posts, next),
                users: current.users,
                topics: current.topics,
                groups: current.groups,
                activities: current.activities
            )
        case let .users(next):
            domains = ExploreSearchDomainsViewState(
                posts: current.posts,
                users: Self.merge(current.users, next),
                topics: current.topics,
                groups: current.groups,
                activities: current.activities
            )
        case let .topics(next):
            domains = ExploreSearchDomainsViewState(
                posts: current.posts,
                users: current.users,
                topics: Self.merge(current.topics, next),
                groups: current.groups,
                activities: current.activities
            )
        case let .groups(next):
            domains = ExploreSearchDomainsViewState(
                posts: current.posts,
                users: current.users,
                topics: current.topics,
                groups: Self.merge(current.groups, next),
                activities: current.activities
            )
        case let .activities(next):
            domains = ExploreSearchDomainsViewState(
                posts: current.posts,
                users: current.users,
                topics: current.topics,
                groups: current.groups,
                activities: Self.merge(current.activities, next)
            )
        }
        presentationError = nil
    }

    func failLoadMore(tab: ExploreSearchTab, failure: ExploreFailure) {
        loadingMoreTabs.remove(tab)
        presentationError = failure
    }

    func applyHistory(_ history: [String]) {
        self.history = history
    }

    func setPresentationError(_ failure: ExploreFailure?) {
        presentationError = failure
    }

    /// 分域追加：按条目 id 去重，保持服务端顺序，分页元信息以新页为准
    private static func merge<Item: Identifiable & Equatable>(
        _ current: ExploreSearchDomainViewState<Item>,
        _ next: ExploreSearchDomainViewState<Item>
    ) -> ExploreSearchDomainViewState<Item> {
        var seen = Set(current.items.map(\.id))
        var merged = current.items
        for item in next.items where !seen.contains(item.id) {
            seen.insert(item.id)
            merged.append(item)
        }
        return ExploreSearchDomainViewState(items: merged,
                                            total: next.total,
                                            page: next.page,
                                            size: next.size,
                                            hasMore: next.hasMore,
                                            unavailable: next.unavailable)
    }
}

// MARK: - Route

extension CommunitySearchModel: CommunitySearchModelRouterProtocol {
    func closeScreen() {}

    func routeToCommunityPost(postId: String) {
        AppRouter.shared.push(.community(.communityPost(postId: postId)))
    }

    func routeToCommunityGroup(groupId: String) {
        AppRouter.shared.push(.community(.communityGroup(groupId: groupId)))
    }

    func routeToUserProfile(userId: String) {
        let trimmed = userId.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        AppRouter.shared.push(.community(.userProfile(userId: trimmed)))
    }

    func routeToActivity(activityId: String) {
        AppRouter.shared.push(.community(.activity(activityId: activityId)))
    }

    func routeToCommunityTopic(topicId: String, name: String?) {
        let trimmed = topicId.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        let trimmedName = (name ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        AppRouter.shared.push(.community(.communityTopic(topicId: trimmed,
                                                         name: trimmedName.isEmpty ? nil : trimmedName)))
    }
}
