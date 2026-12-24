//
//  CommunitySearchIntent.swift
//  iov
//
//  Created by CR IOS-APP-DSN-CR-031 on 2026/12/11.
//

import Foundation

final class CommunitySearchIntent: MviIntentProtocol {
    private weak var modelAction: CommunitySearchModelActionProtocol?
    private weak var modelRouter: CommunitySearchModelRouterProtocol?
    private weak var modelState: CommunitySearchModelStateProtocol?

    private let service: ExploreServiceProtocol
    /// 社区服务（关注 / 取关 + 作者关注态兜底解析，CR-034）
    private let communityService: CommunityServiceProtocol
    /// 当前登录用户（匿名 nil）
    private let viewerProvider: () -> String?
    /// 会话内作者关注态缓存（CMS 搜索结果不含关注态时的兜底）
    private let followStateCache: CommunityFollowStateCache
    private let resolver: ExploreTargetResolver
    private let historyStore: ExploreSearchHistoryStore

    /// 搜索代次：关键词变化即递增，旧关键词的响应（含分页）一律丢弃
    private var generation = 0
    private var currentKeyword: String?
    private var isLoadingMore = false
    /// 作者关注态兜底解析在途 / 匿名已回写（CR-034）
    private var resolvingFollowAuthors: Set<String> = []
    private var anonymousResolvedAuthors: Set<String> = []

    init(model: CommunitySearchModelActionProtocol & CommunitySearchModelRouterProtocol & CommunitySearchModelStateProtocol,
         service: ExploreServiceProtocol = RealExploreService(),
         communityService: CommunityServiceProtocol = RealCommunityService(),
         viewerProvider: @escaping () -> String? = {
             guard AppGlobalState.shared.isLogin else { return nil }
             guard let raw = UserManager.getUser()?.userId else { return nil }
             let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
             return trimmed.isEmpty ? nil : trimmed
         },
         followStateCache: CommunityFollowStateCache = .shared,
         resolver: ExploreTargetResolver = ExploreTargetResolver(),
         historyStore: ExploreSearchHistoryStore = ExploreSearchHistoryStore()) {
        self.modelAction = model
        self.modelRouter = model
        self.modelState = model
        self.service = service
        self.communityService = communityService
        self.viewerProvider = viewerProvider
        self.followStateCache = followStateCache
        self.resolver = resolver
        self.historyStore = historyStore
    }

    func viewOnAppear() {
        modelAction?.applyHistory(historyStore.load())
    }
}

extension CommunitySearchIntent: CommunitySearchIntentProtocol {

    func updateQuery(_ text: String) {
        modelAction?.updateQuery(text)
    }

    func clearQuery() {
        modelAction?.updateQuery("")
    }

    func submit(keyword: String) {
        let value = keyword.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !value.isEmpty,
              value.count <= RealExploreService.searchKeywordMaxLength else {
            modelAction?.displayKeywordInvalid()
            return
        }

        generation += 1
        let currentGeneration = generation
        currentKeyword = value
        isLoadingMore = false
        modelAction?.beginSearch(keyword: value)
        // 提交即记录历史（无论请求成败，用户确实搜过）
        modelAction?.applyHistory(historyStore.record(value))

        let pages = Self.firstPages()
        let sizes = Self.defaultSizes()
        service.search(keyword: value, pages: pages, sizes: sizes) { [weak self] result in
            guard let self = self else { return }
            self.onMain {
                guard currentGeneration == self.generation,
                      self.currentKeyword == value else {
                    return
                }
                switch result {
                case let .success(search):
                    // 不校验服务端回显 keyword：
                    // 上下文已由代次 + currentKeyword 保证新鲜度；回显可能被网关二次编码或做规范化，
                    // 以回显差异判失败会把可用结果误判为整页错误（CR-031 缺陷修复，见设计 §39.11）。
                    self.modelAction?.applySearch(search)
                    self.resolvePostFollowStatesIfNeeded()
                case let .failure(failure):
                    self.modelAction?.displaySearchError(failure)
                }
            }
        }
    }

    func selectTab(_ tab: ExploreSearchTab) {
        modelAction?.selectTab(tab)
    }

    func loadMore() {
        guard let tab = modelState?.selectedTab,
              let domain = tab.domain,
              let keyword = modelState?.submittedKeyword,
              !keyword.isEmpty,
              let domains = modelState?.domains,
              !isLoadingMore,
              !(modelState?.loadingMoreTabs.contains(tab) ?? false) else {
            return
        }

        let nextPage: Int
        let size: Int
        switch tab {
        case .posts:
            guard domains.posts.hasMore, !domains.posts.unavailable else { return }
            nextPage = domains.posts.page + 1
            size = Self.effectiveSize(domains.posts.size)
        case .users:
            guard domains.users.hasMore, !domains.users.unavailable else { return }
            nextPage = domains.users.page + 1
            size = Self.effectiveSize(domains.users.size)
        case .topics:
            guard domains.topics.hasMore, !domains.topics.unavailable else { return }
            nextPage = domains.topics.page + 1
            size = Self.effectiveSize(domains.topics.size)
        case .groups:
            guard domains.groups.hasMore, !domains.groups.unavailable else { return }
            nextPage = domains.groups.page + 1
            size = Self.effectiveSize(domains.groups.size)
        case .activities:
            guard domains.activities.hasMore, !domains.activities.unavailable else { return }
            nextPage = domains.activities.page + 1
            size = Self.effectiveSize(domains.activities.size)
        case .all:
            return
        }

        isLoadingMore = true
        let currentGeneration = generation
        modelAction?.beginLoadMore(tab: tab)

        service.search(keyword: keyword,
                       pages: [domain: nextPage],
                       sizes: [domain: size]) { [weak self] result in
            guard let self = self else { return }
            self.onMain {
                guard currentGeneration == self.generation,
                      self.currentKeyword == keyword,
                      self.modelState?.submittedKeyword == keyword else {
                    self.isLoadingMore = false
                    return
                }
                self.isLoadingMore = false
                switch result {
                case let .success(search):
                    self.modelAction?.applyDomainPage(Self.page(tab: tab, search: search))
                    self.resolvePostFollowStatesIfNeeded()
                case let .failure(failure):
                    self.modelAction?.failLoadMore(tab: tab, failure: failure)
                }
            }
        }
    }

    func retry() {
        guard let keyword = modelState?.submittedKeyword, !keyword.isEmpty else { return }
        submit(keyword: keyword)
    }

    func clearHistory() {
        modelAction?.applyHistory(historyStore.clear())
    }

    func onTapResult(target: ExploreTargetViewState) {
        let resolution = resolver.resolve(target)
        if case .success = resolution {
            modelAction?.setPresentationError(nil)
        }
        switch resolution {
        case let .success(.communityPost(postId)):
            modelRouter?.routeToCommunityPost(postId: postId)
        case let .success(.communityGroup(groupId)):
            modelRouter?.routeToCommunityGroup(groupId: groupId)
        case let .success(.activity(activityId)):
            modelRouter?.routeToActivity(activityId: activityId)
        case .success:
            // 搜索结果只提供帖子 / 群组 / 活动跳转；其余目标超出本期范围，不跳转
            break
        case .failure:
            modelAction?.setPresentationError(.invalidTarget)
        }
    }

    func onTapUser(_ userId: String) {
        let trimmed = userId.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        modelRouter?.routeToUserProfile(userId: trimmed)
    }

    /// 帖子结果卡片话题 chip（CR-041）：进入该话题帖子列表
    func onTapTopic(topicId: String, name: String?) {
        let trimmed = topicId.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        modelRouter?.routeToCommunityTopic(topicId: trimmed, name: name)
    }

    /// 帖子结果卡片作者关注 / 取关：状态以服务端返回为准，只回写该卡片
    func onTapFollow(userId: String) {
        let trimmed = userId.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        guard modelState?.followingUserIds.contains(trimmed) != true else { return }
        let isFollowed = currentPostFollowed(userId: trimmed) ?? false
        modelAction?.beginFollow(userId: trimmed)
        let finish: (Result<CommunityFollowResultViewState, CommunityFailure>) -> Void = { [weak self] result in
            guard let self = self else { return }
            self.modelAction?.endFollow(userId: trimmed)
            switch result {
            case let .success(view):
                if let viewerId = self.viewerProvider() {
                    self.followStateCache.store(userId: trimmed, followed: view.followed, viewerId: viewerId)
                }
                self.modelAction?.applyFollowResult(userId: trimmed, followed: view.followed)
                self.modelAction?.setFollowError(nil)
            case let .failure(failure):
                if failure == .unauthorized {
                    AuthEnvironment.shared.handleSessionExpired()
                }
                self.modelAction?.setFollowError(failure)
            }
        }
        if isFollowed {
            communityService.unfollow(targetUserId: trimmed, completion: finish)
        } else {
            communityService.follow(targetUserId: trimmed, completion: finish)
        }
    }

    func dismissFollowError() {
        modelAction?.setFollowError(nil)
    }

    private func currentPostFollowed(userId: String) -> Bool? {
        modelState?.domains?.posts.items.first { $0.userId == userId }?.followed
    }

    /// 补齐帖子结果卡片的作者关注态（同社区流口径：匿名按 false；已登录按作者解析一次并缓存）
    private func resolvePostFollowStatesIfNeeded() {
        guard let posts = modelState?.domains?.posts, !posts.unavailable else { return }
        var authorIds: [String] = []
        var seen = Set<String>()
        for item in posts.items {
            guard let raw = item.userId?.trimmingCharacters(in: .whitespacesAndNewlines),
                  !raw.isEmpty, !seen.contains(raw) else { continue }
            seen.insert(raw)
            authorIds.append(raw)
        }
        guard !authorIds.isEmpty else { return }

        guard let viewerId = viewerProvider() else {
            for id in authorIds where !anonymousResolvedAuthors.contains(id) {
                anonymousResolvedAuthors.insert(id)
                modelAction?.applyFollowResult(userId: id, followed: false)
            }
            return
        }
        anonymousResolvedAuthors.removeAll()

        for id in authorIds {
            if let cached = followStateCache.followed(userId: id, viewerId: viewerId) {
                modelAction?.applyFollowResult(userId: id, followed: cached)
                continue
            }
            guard !resolvingFollowAuthors.contains(id) else { continue }
            resolvingFollowAuthors.insert(id)
            communityService.profile(userId: id) { [weak self] result in
                guard let self = self else { return }
                let apply: () -> Void = {
                    self.resolvingFollowAuthors.remove(id)
                    guard case let .success(profile) = result, profile.profileVisible else { return }
                    self.followStateCache.store(userId: id, followed: profile.followed, viewerId: viewerId)
                    self.modelAction?.applyFollowResult(userId: id, followed: profile.followed)
                }
                if Thread.isMainThread { apply() } else { DispatchQueue.main.async(execute: apply) }
            }
        }
    }

    func dismissPresentationError() {
        modelAction?.setPresentationError(nil)
    }
}

// MARK: - Private

private extension CommunitySearchIntent {

    /// 首屏：五域 page 0
    static func firstPages() -> [ExploreSearchDomain: Int] {
        var pages: [ExploreSearchDomain: Int] = [:]
        for domain in ExploreSearchDomain.allCases {
            pages[domain] = 0
        }
        return pages
    }

    /// 首屏：五域缺省页大小（服务端缺省 10、上限 50）
    static func defaultSizes() -> [ExploreSearchDomain: Int] {
        var sizes: [ExploreSearchDomain: Int] = [:]
        for domain in ExploreSearchDomain.allCases {
            sizes[domain] = RealExploreService.searchPageSize
        }
        return sizes
    }

    /// 翻页沿用该域上一次的页大小；缺失时回退缺省值，避免页码边界错位
    static func effectiveSize(_ size: Int) -> Int {
        guard size > 0 else { return RealExploreService.searchPageSize }
        return min(size, RealExploreService.searchPageSizeMax)
    }

    /// 只回写本次请求的那一域
    static func page(tab: ExploreSearchTab, search: ExploreSearchViewState) -> CommunitySearchDomainPage {
        switch tab {
        case .posts: return .posts(search.domains.posts)
        case .users: return .users(search.domains.users)
        case .topics: return .topics(search.domains.topics)
        case .groups: return .groups(search.domains.groups)
        case .activities: return .activities(search.domains.activities)
        case .all: return .posts(search.domains.posts)
        }
    }

    func onMain(_ action: @escaping () -> Void) {
        if Thread.isMainThread {
            action()
        } else {
            DispatchQueue.main.async(execute: action)
        }
    }
}
