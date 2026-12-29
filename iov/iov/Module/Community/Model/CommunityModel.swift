//
//  CommunityModel.swift
//  iov
//
//  Created by hwyz_leo on 2024/9/1.
//

import SwiftUI

final class CommunityModel: ObservableObject, CommunityModelStateProtocol {
    @Published private(set) var channels: [ExploreChannelViewState] = []
    @Published private(set) var selectedChannelCode: String?
    @Published private(set) var contentState: ExploreContentState = .loading
    @Published private(set) var isRefreshing = false
    @Published private(set) var page: ExplorePageViewState?
    /// 最近一次刷新成功完成的时间
    /// 头部时间戳由模型驱动：视图侧不再依赖 `isRefreshing` 的 onChange（快速响应/滚动追踪下 true→false 会被合并，导致时间戳不更新）。
    @Published private(set) var lastRefreshedAt: Date?
    @Published private(set) var presentationError: ExplorePresentationError?
    @Published private(set) var followingUserIds: Set<String> = []
    @Published private(set) var followError: CommunityFailure?
    @Published private(set) var loadingMoreComponentIds: Set<String> = []
}

// MARK: - Action Protocol

extension CommunityModel: CommunityModelActionProtocol {

    func displayLoading() {
        if page == nil {
            contentState = .loading
        }
    }

    func displayError(text: String) {
        contentState = .error(.unknown)
    }

    func beginInitialLoad() {
        presentationError = nil
        isRefreshing = false
        if page == nil {
            contentState = .loading
        }
    }

    func beginRefresh() {
        presentationError = nil
        isRefreshing = true
        loadingMoreComponentIds.removeAll()
        if page == nil {
            contentState = .loading
        }
    }

    func beginChannelChange(code: String) {
        selectedChannelCode = code
        page = nil
        contentState = .loading
        isRefreshing = false
        presentationError = nil
        loadingMoreComponentIds.removeAll()
    }

    func updateChannels(_ channels: [ExploreChannelViewState], selectedChannelCode: String?) {
        self.channels = channels
        guard !channels.isEmpty else {
            self.selectedChannelCode = nil
            self.page = nil
            self.contentState = .empty
            self.isRefreshing = false
            return
        }
        if let selectedChannelCode = selectedChannelCode,
           channels.contains(where: { $0.code == selectedChannelCode }) {
            self.selectedChannelCode = selectedChannelCode
        } else {
            self.selectedChannelCode = channels.first?.code
        }
    }

    func applyPage(_ page: ExplorePageViewState) {
        // 排查辅助：刷新后确认服务端发布版本已应用到模型（不含任何业务敏感信息）
        SafeLog.log("explore page applied:", page.releaseId, "components:", page.components.count)
        self.page = page
        selectedChannelCode = page.channelCode
        contentState = page.hasRenderableComponent ? .content : .empty
        lastRefreshedAt = Date()
        isRefreshing = false
        presentationError = nil
        loadingMoreComponentIds.removeAll()
    }

    func applyNotModified() {
        SafeLog.log("explore page not modified: 304, keep release:", page?.releaseId ?? "-")
        lastRefreshedAt = Date()
        isRefreshing = false
        if page == nil {
            contentState = .empty
        }
    }

    func applyNoContent() {
        page = nil
        contentState = .empty
        isRefreshing = false
        presentationError = nil
        loadingMoreComponentIds.removeAll()
    }

    func applyPageFailure(_ failure: ExploreFailure) {
        isRefreshing = false
        loadingMoreComponentIds.removeAll()
        if page != nil {
            presentationError = .refresh(failure)
        } else {
            contentState = .error(failure)
        }
    }

    func discardFeedPagination() {
        guard let current = page else { return }
        let components = current.components.map { component -> ExploreComponentViewState in
            switch component.content {
            case let .articleFeed(feed):
                let reset = ExploreArticleFeedComponentViewState(items: feed.items,
                                                                 hasMore: false,
                                                                 nextCursor: nil)
                return ExploreComponentViewState(id: component.id,
                                                 sortNo: component.sortNo,
                                                 title: component.title,
                                                 content: .articleFeed(reset))
            case let .communityFeed(feed):
                // 发布版本变化：游标已失效，禁止用旧游标继续翻页
                let reset = ExploreCommunityFeedComponentViewState(sort: feed.sort,
                                                                    items: feed.items,
                                                                    hasMore: false,
                                                                    nextCursor: nil)
                return ExploreComponentViewState(id: component.id,
                                                 sortNo: component.sortNo,
                                                 title: component.title,
                                                 content: .communityFeed(reset))
            case let .communityGroup(group):
                let reset = ExploreCommunityGroupComponentViewState(groupType: group.groupType,
                                                                     columns: group.columns,
                                                                     items: group.items,
                                                                     total: group.total,
                                                                     page: group.page,
                                                                     size: group.size,
                                                                     hasMore: false)
                return ExploreComponentViewState(id: component.id,
                                                 sortNo: component.sortNo,
                                                 title: component.title,
                                                 content: .communityGroup(reset))
            case let .activityFeed(feed):
                // 页码物理分页：发布版本变化后旧页码已失效，保留已加载条目但停止继续翻页
                let reset = ExploreActivityFeedComponentViewState(style: feed.style,
                                                                   columns: feed.columns,
                                                                   items: feed.items,
                                                                   total: feed.total,
                                                                   page: feed.page,
                                                                   size: feed.size,
                                                                   hasMore: false)
                return ExploreComponentViewState(id: component.id,
                                                 sortNo: component.sortNo,
                                                 title: component.title,
                                                 content: .activityFeed(reset))
            default:
                return component
            }
        }
        page = ExplorePageViewState(schemaVersion: current.schemaVersion,
                                    channelCode: current.channelCode,
                                    channelName: current.channelName,
                                    releaseId: current.releaseId,
                                    publishedAt: current.publishedAt,
                                    components: components)
        loadingMoreComponentIds.removeAll()
    }

    func beginFeedLoad(componentId: String) {
        loadingMoreComponentIds.insert(componentId)
    }

    func applyFeedPage(_ page: ExploreFeedPageViewState) {
        loadingMoreComponentIds.remove(page.componentId)
        guard let current = self.page, current.releaseId == page.releaseId else { return }
        guard let index = current.components.firstIndex(where: { $0.id == page.componentId }),
              case let .articleFeed(feed) = current.components[index].content else {
            return
        }

        var seen = Set(feed.items.map(\.id))
        var merged = feed.items
        for item in page.items where !seen.contains(item.id) {
            seen.insert(item.id)
            merged.append(item)
        }

        var components = current.components
        components[index] = ExploreComponentViewState(
            id: components[index].id,
            sortNo: components[index].sortNo,
            title: components[index].title,
            content: .articleFeed(ExploreArticleFeedComponentViewState(
                items: merged,
                hasMore: page.hasMore,
                nextCursor: page.nextCursor
            ))
        )
        self.page = ExplorePageViewState(schemaVersion: current.schemaVersion,
                                         channelCode: current.channelCode,
                                         channelName: current.channelName,
                                         releaseId: current.releaseId,
                                         publishedAt: current.publishedAt,
                                         components: components)
    }

    func failFeedLoad(componentId: String, failure: ExploreFailure) {
        loadingMoreComponentIds.remove(componentId)
        presentationError = .feed(componentId: componentId, failure: failure)
    }

    /// 社区流追加一页（游标）：按 postId 去重，保持服务端顺序
    func applyCommunityFeedPage(_ page: ExploreCommunityFeedPageViewState) {
        loadingMoreComponentIds.remove(page.componentId)
        guard let current = self.page, current.releaseId == page.releaseId else { return }
        guard let index = current.components.firstIndex(where: { $0.id == page.componentId }),
              case let .communityFeed(feed) = current.components[index].content else {
            return
        }

        var seen = Set(feed.items.map(\.id))
        var merged = feed.items
        for item in page.items where !seen.contains(item.id) {
            seen.insert(item.id)
            merged.append(item)
        }

        var components = current.components
        components[index] = ExploreComponentViewState(
            id: components[index].id,
            sortNo: components[index].sortNo,
            title: components[index].title,
            content: .communityFeed(ExploreCommunityFeedComponentViewState(
                sort: feed.sort ?? page.sort,
                items: merged,
                hasMore: page.hasMore,
                nextCursor: page.nextCursor
            ))
        )
        self.page = ExplorePageViewState(schemaVersion: current.schemaVersion,
                                         channelCode: current.channelCode,
                                         channelName: current.channelName,
                                         releaseId: current.releaseId,
                                         publishedAt: current.publishedAt,
                                         components: components)
    }

    /// 社群宫格追加一页（物理分页）：按 groupId 去重，并同步 total/page/size
    func applyCommunityGroupPage(_ page: ExploreCommunityGroupPageViewState) {
        loadingMoreComponentIds.remove(page.componentId)
        guard let current = self.page, current.releaseId == page.releaseId else { return }
        guard let index = current.components.firstIndex(where: { $0.id == page.componentId }),
              case let .communityGroup(group) = current.components[index].content else {
            return
        }

        var seen = Set(group.items.map(\.id))
        var merged = group.items
        for item in page.items where !seen.contains(item.id) {
            seen.insert(item.id)
            merged.append(item)
        }

        var components = current.components
        components[index] = ExploreComponentViewState(
            id: components[index].id,
            sortNo: components[index].sortNo,
            title: components[index].title,
            content: .communityGroup(ExploreCommunityGroupComponentViewState(
                groupType: group.groupType,
                columns: group.columns,
                items: merged,
                total: page.total,
                page: page.page,
                size: page.size,
                hasMore: page.hasMore
            ))
        )
        self.page = ExplorePageViewState(schemaVersion: current.schemaVersion,
                                         channelCode: current.channelCode,
                                         channelName: current.channelName,
                                         releaseId: current.releaseId,
                                         publishedAt: current.publishedAt,
                                         components: components)
    }

    /// 活动列表追加一页（页码物理分页）：按 activityId 去重，并同步 total/page/size/hasMore
    func applyActivityFeedPage(_ page: ExploreActivityFeedPageViewState) {
        loadingMoreComponentIds.remove(page.componentId)
        guard let current = self.page, current.releaseId == page.releaseId else { return }
        guard let index = current.components.firstIndex(where: { $0.id == page.componentId }),
              case let .activityFeed(feed) = current.components[index].content else {
            return
        }

        var seen = Set(feed.items.map(\.id))
        var merged = feed.items
        for item in page.items where !seen.contains(item.id) {
            seen.insert(item.id)
            merged.append(item)
        }

        var components = current.components
        components[index] = ExploreComponentViewState(
            id: components[index].id,
            sortNo: components[index].sortNo,
            title: components[index].title,
            content: .activityFeed(ExploreActivityFeedComponentViewState(
                style: feed.style,
                columns: feed.columns,
                items: merged,
                total: page.total,
                page: page.page,
                size: page.size,
                hasMore: page.hasMore
            ))
        )
        self.page = ExplorePageViewState(schemaVersion: current.schemaVersion,
                                         channelCode: current.channelCode,
                                         channelName: current.channelName,
                                         releaseId: current.releaseId,
                                         publishedAt: current.publishedAt,
                                         components: components)
    }

    func endFeedLoad(componentId: String) {
        loadingMoreComponentIds.remove(componentId)
    }

    func setPresentationError(_ error: ExplorePresentationError?) {
        presentationError = error
    }

    func beginFollow(userId: String) {
        followingUserIds.insert(userId)
    }

    func endFollow(userId: String) {
        followingUserIds.remove(userId)
    }

    func applyFollowResult(userId: String, followed: Bool) {
        guard let page = page else { return }
        self.page = page.applyingAuthorFollow(followed: followed, userId: userId)
    }

    func setFollowError(_ failure: CommunityFailure?) {
        followError = failure
    }
}

// MARK: - Route

extension CommunityModel: CommunityModelRouterProtocol {
    func closeScreen() {}

    func routeToArticle(ref: ArticleRevisionRef) {
        AppRouter.shared.push(.community(.article(articleId: ref.articleId, revisionId: ref.revisionId)))
    }

    func routeToCard(ref: CardRevisionRef) {
        AppRouter.shared.push(.community(.card(cardId: ref.cardId, revisionId: ref.revisionId)))
    }

    func routeToWeb(url: URL) {
        AppRouter.shared.push(.community(.web(url)))
    }

    func routeToNative(_ destination: ExploreNativeDestination) {
        switch destination {
        case let .orderDetail(orderNo):
            AppRouter.shared.push(.marketing(.orderDetail(orderNo: orderNo)))
        case .marketingIndex:
            AppRouter.shared.push(.marketing(.index))
        case .testDriveAppointmentCreate:
            AppRouter.shared.push(.my(.testDriveAppointmentCreate))
        }
    }

    func routeToCommunityPost(postId: String) {
        AppRouter.shared.push(.community(.communityPost(postId: postId)))
    }

    func routeToCommunityGroup(groupId: String) {
        AppRouter.shared.push(.community(.communityGroup(groupId: groupId)))
    }

    func routeToActivity(activityId: String) {
        AppRouter.shared.push(.community(.activity(activityId: activityId)))
    }

    func routeToSearch() {
        AppRouter.shared.push(.community(.search))
    }

    func routeToUserProfile(userId: String) {
        let trimmed = userId.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        AppRouter.shared.push(.community(.userProfile(userId: trimmed)))
    }

    func routeToCommunityTopic(topicId: String, name: String?) {
        let trimmed = topicId.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        let trimmedName = (name ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        AppRouter.shared.push(.community(.communityTopic(topicId: trimmed,
                                                         name: trimmedName.isEmpty ? nil : trimmedName)))
    }

    func routeToCompose() {
        AppRouter.shared.push(.community(.compose))
    }
}
