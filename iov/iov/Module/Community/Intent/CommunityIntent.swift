//
//  CommunityIntent.swift
//  iov
//
//  Created by hwyz_leo on 2024/9/1.
//

import Foundation

class CommunityIntent: MviIntentProtocol {
    private weak var modelAction: CommunityModelActionProtocol?
    private weak var modelRouter: CommunityModelRouterProtocol?
    private weak var modelState: CommunityModelStateProtocol?

    private let service: ExploreServiceProtocol
    /// 社区服务（关注 / 取关 + 作者主页关注态解析，CR-034）
    private let communityService: CommunityServiceProtocol
    /// 当前登录用户（匿名 nil）：用于作者关注态兜底解析与账号隔离
    private let viewerProvider: () -> String?
    /// 会话内作者关注态缓存（CMS 信息流不含关注态时的兜底）
    private let followStateCache: CommunityFollowStateCache
    private let resolver: ExploreTargetResolver
    private let pageSize: Int

    /// 作者关注态兜底解析在途（防重复请求同一作者）
    private var resolvingFollowAuthors: Set<String> = []
    /// 匿名场景已按「未关注」回写的作者（避免重复改写页面）
    private var anonymousResolvedAuthors: Set<String> = []

    /// 页面代次：频道切换 / 刷新 / 发布版本变化时递增，旧响应不得覆盖新状态
    private var pageGeneration = 0
    private var channelsRequestInFlight = false
    private var pageRequestInFlight = false
    private var currentChannelCode: String?
    private var currentETag: String?
    private var loadingMoreComponentIds: Set<String> = []

    init(model: CommunityModelActionProtocol & CommunityModelRouterProtocol & CommunityModelStateProtocol,
         service: ExploreServiceProtocol = RealExploreService(),
         communityService: CommunityServiceProtocol = RealCommunityService(),
         viewerProvider: @escaping () -> String? = {
             guard AppGlobalState.shared.isLogin else { return nil }
             guard let raw = UserManager.getUser()?.userId else { return nil }
             let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
             return trimmed.isEmpty ? nil : trimmed
         },
         followStateCache: CommunityFollowStateCache = .shared,
         resolver: ExploreTargetResolver = ExploreTargetResolver()) {
        self.modelAction = model
        self.modelRouter = model
        self.modelState = model
        self.service = service
        self.communityService = communityService
        self.viewerProvider = viewerProvider
        self.followStateCache = followStateCache
        self.resolver = resolver
        self.pageSize = RealExploreService.defaultPageSize
    }

    /// 页面出现：已有内容时不重复请求
    func viewOnAppear() {
        guard modelState?.page == nil else { return }
        guard modelState?.channels.isEmpty ?? true else { return }
        startChannelLoad(isRefresh: false)
    }
}

extension CommunityIntent: CommunityIntentProtocol {

    func refresh() {
        guard !pageRequestInFlight else { return }
        startChannelLoad(isRefresh: true)
    }

    func retry() {
        if let code = modelState?.selectedChannelCode,
           !(modelState?.channels.isEmpty ?? true) {
            pageGeneration += 1
            pageRequestInFlight = false
            currentChannelCode = code
            currentETag = nil
            loadingMoreComponentIds.removeAll()
            modelAction?.beginInitialLoad()
            loadPage(channelCode: code, etag: nil, generation: pageGeneration)
        } else {
            startChannelLoad(isRefresh: false)
        }
    }

    func selectChannel(code: String) {
        guard code != modelState?.selectedChannelCode else { return }
        pageGeneration += 1
        pageRequestInFlight = false
        currentChannelCode = code
        currentETag = nil
        loadingMoreComponentIds.removeAll()
        modelAction?.beginChannelChange(code: code)
        loadPage(channelCode: code, etag: nil, generation: pageGeneration)
    }

    func loadMore(componentId: String) {
        guard !pageRequestInFlight, !(modelState?.isRefreshing ?? false) else { return }
        guard let page = modelState?.page,
              let component = page.components.first(where: { $0.id == componentId }) else {
            return
        }
        guard currentChannelCode == page.channelCode else { return }
        guard !loadingMoreComponentIds.contains(componentId),
              !(modelState?.loadingMoreComponentIds.contains(componentId) ?? false) else {
            return
        }

        switch component.content {
        case let .articleFeed(feed):
            loadMoreArticleFeed(componentId: componentId, page: page, feed: feed)
        case let .communityFeed(feed):
            loadMoreCommunityFeed(componentId: componentId, page: page, feed: feed)
        case let .communityGroup(group):
            loadMoreCommunityGroup(componentId: componentId, page: page, group: group)
        case let .activityFeed(feed):
            loadMoreActivityFeed(componentId: componentId, page: page, feed: feed)
        case .cardGrid, .unknown:
            return
        }
    }

    func onTapItem(target: ExploreTargetViewState) {
        let resolution = resolver.resolve(target)
        if case .success = resolution {
            modelAction?.setPresentationError(nil)
        }
        switch resolution {
        case let .success(.article(ref)):
            modelRouter?.routeToArticle(ref: ref)
        case let .success(.card(ref)):
            modelRouter?.routeToCard(ref: ref)
        case let .success(.web(url)):
            modelRouter?.routeToWeb(url: url)
        case let .success(.native(destination)):
            modelRouter?.routeToNative(destination)
        case let .success(.communityPost(postId)):
            modelRouter?.routeToCommunityPost(postId: postId)
        case let .success(.communityGroup(groupId)):
            modelRouter?.routeToCommunityGroup(groupId: groupId)
        case let .success(.activity(activityId)):
            modelRouter?.routeToActivity(activityId: activityId)
        case .failure:
            modelAction?.setPresentationError(.target(.invalidTarget))
        }
    }

    func onTapUser(_ userId: String) {
        let trimmed = userId.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        modelRouter?.routeToUserProfile(userId: trimmed)
    }

    /// 信息流卡片话题 chip（CR-041）：进入该话题帖子列表
    func onTapTopic(topicId: String, name: String?) {
        let trimmed = topicId.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        modelRouter?.routeToCommunityTopic(topicId: trimmed, name: name)
    }

    /// 信息流卡片作者关注 / 取关：状态以服务端返回为准，只回写该卡片
    func onTapFollow(userId: String) {
        let trimmed = userId.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        guard modelState?.followingUserIds.contains(trimmed) != true else { return }
        let isFollowed = currentFeedFollowed(userId: trimmed) ?? false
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

    /// 补齐社区流卡片的作者关注态（CR-034）。
    ///
    /// - CMS 探索页信息流条目不含个性化关注态（`followed == nil`），卡片不渲染关注按钮；
    /// - 匿名：未关注是确定事实 → 直接按 `false` 回写，卡片展示「关注」（点击进入登录门禁）；
    /// - 已登录：同一作者会话内只解析一次（缓存 + 去重），经 `GET /user/{userId}/profile` 取
    ///   `followed` 回写；解析失败或主页不可见时保持未知（不渲染按钮，不猜测）。
    private func resolveFeedFollowStatesIfNeeded() {
        guard let page = modelState?.page else { return }
        var authorIds: [String] = []
        var seen = Set<String>()
        for component in page.components {
            guard case let .communityFeed(feed) = component.content else { continue }
            for item in feed.items {
                guard let raw = item.userId?.trimmingCharacters(in: .whitespacesAndNewlines),
                      !raw.isEmpty, !seen.contains(raw) else { continue }
                seen.insert(raw)
                authorIds.append(raw)
            }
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
                self.onMain {
                    self.resolvingFollowAuthors.remove(id)
                    guard case let .success(profile) = result, profile.profileVisible else { return }
                    self.followStateCache.store(userId: id, followed: profile.followed, viewerId: viewerId)
                    self.modelAction?.applyFollowResult(userId: id, followed: profile.followed)
                }
            }
        }
    }

    /// 当前社区流内该作者卡片的关注态（用于决定关注 / 取关动作）
    private func currentFeedFollowed(userId: String) -> Bool? {
        guard let page = modelState?.page else { return nil }
        for component in page.components {
            if case let .communityFeed(feed) = component.content,
               let item = feed.items.first(where: { $0.userId == userId }) {
                return item.followed
            }
        }
        return nil
    }

    func retryPresentationError() {
        guard let error = modelState?.presentationError else { return }
        switch error {
        case .refresh:
            refresh()
        case let .feed(componentId, _):
            modelAction?.setPresentationError(nil)
            loadMore(componentId: componentId)
        case .target:
            modelAction?.setPresentationError(nil)
        }
    }

    func dismissPresentationError() {
        modelAction?.setPresentationError(nil)
    }

    /// 点击顶部搜索框：进入聚合搜索页（CR-031）
    func onTapSearch() {
        modelRouter?.routeToSearch()
    }

    /// 点击右上角「+」发布键：进入发帖页（CR-032；登录门禁由视图层承担）
    func onTapPublish() {
        modelRouter?.routeToCompose()
    }
}

// MARK: - Private

private extension CommunityIntent {

    // MARK: - 文章流

    func loadMoreArticleFeed(componentId: String,
                             page: ExplorePageViewState,
                             feed: ExploreArticleFeedComponentViewState) {
        guard feed.hasMore, let cursor = feed.nextCursor else { return }

        let generation = pageGeneration
        let releaseId = page.releaseId
        let channelCode = page.channelCode
        beginLoadMore(componentId: componentId)

        service.loadArticleFeed(channelCode: channelCode,
                                componentId: componentId,
                                releaseId: releaseId,
                                cursor: cursor,
                                pageSize: pageSize) { [weak self] result in
            guard let self = self else { return }
            self.onMain {
                self.finishLoadMore(componentId: componentId,
                                    generation: generation,
                                    channelCode: channelCode,
                                    releaseId: releaseId,
                                    result: result.map { .articleFeed($0) })
            }
        }
    }

    // MARK: - 社区流（游标分页）

    func loadMoreCommunityFeed(componentId: String,
                               page: ExplorePageViewState,
                               feed: ExploreCommunityFeedComponentViewState) {
        // hasMore 必须伴随 nextCursor；否则不得用空游标请求下一页
        guard feed.hasMore, let cursor = feed.nextCursor else { return }

        let generation = pageGeneration
        let releaseId = page.releaseId
        let channelCode = page.channelCode
        beginLoadMore(componentId: componentId)

        service.loadCommunityFeed(channelCode: channelCode,
                                  componentId: componentId,
                                  releaseId: releaseId,
                                  cursor: cursor,
                                  pageSize: pageSize) { [weak self] result in
            guard let self = self else { return }
            self.onMain {
                self.finishLoadMore(componentId: componentId,
                                    generation: generation,
                                    channelCode: channelCode,
                                    releaseId: releaseId,
                                    result: result.map { .communityFeed($0) })
            }
        }
    }

    // MARK: - 社群宫格（物理分页）

    func loadMoreCommunityGroup(componentId: String,
                                page: ExplorePageViewState,
                                group: ExploreCommunityGroupComponentViewState) {
        guard group.hasMore else { return }
        let nextPage = group.page + 1

        let generation = pageGeneration
        let releaseId = page.releaseId
        let channelCode = page.channelCode
        beginLoadMore(componentId: componentId)

        service.loadCommunityGroups(channelCode: channelCode,
                                    componentId: componentId,
                                    releaseId: releaseId,
                                    page: nextPage,
                                    size: pageSize) { [weak self] result in
            guard let self = self else { return }
            self.onMain {
                self.finishLoadMore(componentId: componentId,
                                    generation: generation,
                                    channelCode: channelCode,
                                    releaseId: releaseId,
                                    result: result.map { .communityGroup($0) })
            }
        }
    }

    // MARK: - 活动列表（页码物理分页，CR-030）

    func loadMoreActivityFeed(componentId: String,
                              page: ExplorePageViewState,
                              feed: ExploreActivityFeedComponentViewState) {
        guard feed.hasMore else { return }
        let nextPage = feed.page + 1
        // 页大小沿用组件首屏下发的 size（= maxItems），缺失时回退默认页大小，避免 page 边界错位
        let size = feed.size > 0 ? feed.size : pageSize

        let generation = pageGeneration
        let releaseId = page.releaseId
        let channelCode = page.channelCode
        beginLoadMore(componentId: componentId)

        service.loadActivityFeed(channelCode: channelCode,
                                 componentId: componentId,
                                 releaseId: releaseId,
                                 page: nextPage,
                                 size: size) { [weak self] result in
            guard let self = self else { return }
            self.onMain {
                self.finishLoadMore(componentId: componentId,
                                    generation: generation,
                                    channelCode: channelCode,
                                    releaseId: releaseId,
                                    result: result.map { .activityFeed($0) })
            }
        }
    }

    // MARK: - 分页公共流程

    /// 分页响应类型收敛：四类组件只共享“代次 + 上下文 + 错误降级”流程
    enum LoadMoreOutcome {
        case articleFeed(ExploreFeedPageViewState)
        case communityFeed(ExploreCommunityFeedPageViewState)
        case communityGroup(ExploreCommunityGroupPageViewState)
        case activityFeed(ExploreActivityFeedPageViewState)
    }

    func beginLoadMore(componentId: String) {
        loadingMoreComponentIds.insert(componentId)
        modelAction?.beginFeedLoad(componentId: componentId)
    }

    func finishLoadMore(componentId: String,
                        generation: Int,
                        channelCode: String,
                        releaseId: String,
                        result: Result<LoadMoreOutcome, ExploreFailure>) {
        loadingMoreComponentIds.remove(componentId)
        guard generation == pageGeneration,
              currentChannelCode == channelCode else {
            modelAction?.endFeedLoad(componentId: componentId)
            return
        }
        guard let currentPage = modelState?.page,
              currentPage.releaseId == releaseId else {
            modelAction?.endFeedLoad(componentId: componentId)
            return
        }

        switch result {
        case let .success(outcome):
            switch outcome {
            case let .articleFeed(feed):
                modelAction?.applyFeedPage(feed)
            case let .communityFeed(feed):
                modelAction?.applyCommunityFeedPage(feed)
                resolveFeedFollowStatesIfNeeded()
            case let .communityGroup(group):
                modelAction?.applyCommunityGroupPage(group)
            case let .activityFeed(feed):
                modelAction?.applyActivityFeedPage(feed)
            }
        case let .failure(failure):
            if failure == .releaseChanged {
                modelAction?.endFeedLoad(componentId: componentId)
                reloadForReleaseChange()
            } else {
                modelAction?.failFeedLoad(componentId: componentId, failure: failure)
            }
        }
    }

    func startChannelLoad(isRefresh: Bool) {
        guard !channelsRequestInFlight else { return }
        channelsRequestInFlight = true
        pageGeneration += 1
        let generation = pageGeneration
        pageRequestInFlight = false
        loadingMoreComponentIds.removeAll()
        let priorSelected = modelState?.selectedChannelCode ?? currentChannelCode

        if isRefresh {
            modelAction?.beginRefresh()
        } else {
            modelAction?.beginInitialLoad()
        }

        service.loadChannels { [weak self] result in
            guard let self = self else { return }
            self.onMain {
                self.channelsRequestInFlight = false
                guard generation == self.pageGeneration else { return }
                switch result {
                case let .failure(failure):
                    self.modelAction?.applyPageFailure(failure)
                case let .success(channels):
                    let selected = channels.contains(where: { $0.code == priorSelected })
                        ? priorSelected
                        : channels.first?.code
                    self.modelAction?.updateChannels(channels, selectedChannelCode: selected)
                    guard let channelCode = selected, !channels.isEmpty else {
                        self.modelAction?.applyNoContent()
                        return
                    }
                    self.currentChannelCode = channelCode
                    let etag = (isRefresh && channelCode == priorSelected) ? self.currentETag : nil
                    self.loadPage(channelCode: channelCode, etag: etag, generation: generation)
                }
            }
        }
    }

    func loadPage(channelCode: String, etag: String?, generation: Int) {
        pageRequestInFlight = true
        service.loadCurrentPage(channelCode: channelCode,
                                pageSize: pageSize,
                                ifNoneMatch: etag) { [weak self] result in
            guard let self = self else { return }
            self.onMain {
                guard generation == self.pageGeneration else { return }
                self.pageRequestInFlight = false
                guard self.currentChannelCode == channelCode,
                      self.modelState?.selectedChannelCode == channelCode else {
                    return
                }

                switch result {
                case let .success(.loaded(page, newETag)):
                    self.currentETag = newETag
                    self.modelAction?.applyPage(page)
                    self.resolveFeedFollowStatesIfNeeded()
                case .success(.notModified):
                    self.modelAction?.applyNotModified()
                case let .failure(failure):
                    if failure == .noContent {
                        self.currentETag = nil
                        self.modelAction?.applyNoContent()
                    } else {
                        self.modelAction?.applyPageFailure(failure)
                    }
                }
            }
        }
    }

    func reloadForReleaseChange() {
        guard let channelCode = currentChannelCode ?? modelState?.selectedChannelCode else {
            return
        }
        pageGeneration += 1
        pageRequestInFlight = false
        currentChannelCode = channelCode
        currentETag = nil
        loadingMoreComponentIds.removeAll()
        modelAction?.discardFeedPagination()
        modelAction?.beginRefresh()
        loadPage(channelCode: channelCode, etag: nil, generation: pageGeneration)
    }

    func onMain(_ action: @escaping () -> Void) {
        if Thread.isMainThread {
            action()
        } else {
            DispatchQueue.main.async(execute: action)
        }
    }
}
