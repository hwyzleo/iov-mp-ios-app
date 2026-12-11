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
    private let resolver: ExploreTargetResolver
    private let historyStore: ExploreSearchHistoryStore

    /// 搜索代次：关键词变化即递增，旧关键词的响应（含分页）一律丢弃
    private var generation = 0
    private var currentKeyword: String?
    private var isLoadingMore = false

    init(model: CommunitySearchModelActionProtocol & CommunitySearchModelRouterProtocol & CommunitySearchModelStateProtocol,
         service: ExploreServiceProtocol = RealExploreService(),
         resolver: ExploreTargetResolver = ExploreTargetResolver(),
         historyStore: ExploreSearchHistoryStore = ExploreSearchHistoryStore()) {
        self.modelAction = model
        self.modelRouter = model
        self.modelState = model
        self.service = service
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
