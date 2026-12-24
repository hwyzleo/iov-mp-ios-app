//
//  CommunityModelProtocol.swift
//  iov
//
//  Created by hwyz_leo on 2024/8/31.
//

import SwiftUI

// MARK: - View State

protocol CommunityModelStateProtocol: AnyObject {
    var channels: [ExploreChannelViewState] { get }
    var selectedChannelCode: String? { get }
    var contentState: ExploreContentState { get }
    var isRefreshing: Bool { get }
    var page: ExplorePageViewState? { get }
    /// 最近一次刷新成功完成的时间（下拉头部时间戳由模型驱动，避免视图 onChange 丢失）
    var lastRefreshedAt: Date? { get }
    var presentationError: ExplorePresentationError? { get }
    /// 关注 / 取关在途的作者（该卡片按钮置灰，其余卡片不受影响；CR-034）
    var followingUserIds: Set<String> { get }
    /// 关注 / 取关失败提示（非阻塞，CR-034）
    var followError: CommunityFailure? { get }
    var loadingMoreComponentIds: Set<String> { get }
}

// MARK: - Intent Action

protocol CommunityModelActionProtocol: MviModelActionProtocol {
    func beginInitialLoad()
    func beginRefresh()
    func beginChannelChange(code: String)
    func updateChannels(_ channels: [ExploreChannelViewState], selectedChannelCode: String?)
    func applyPage(_ page: ExplorePageViewState)
    func applyNotModified()
    func applyNoContent()
    func applyPageFailure(_ failure: ExploreFailure)
    func discardFeedPagination()

    func beginFeedLoad(componentId: String)
    func applyFeedPage(_ page: ExploreFeedPageViewState)
    func failFeedLoad(componentId: String, failure: ExploreFailure)
    func endFeedLoad(componentId: String)

    // 社区流 / 社群宫格分页（CR-026）
    func applyCommunityFeedPage(_ page: ExploreCommunityFeedPageViewState)
    func applyCommunityGroupPage(_ page: ExploreCommunityGroupPageViewState)

    /// 活动列表分页（CR-030，页码物理分页）
    func applyActivityFeedPage(_ page: ExploreActivityFeedPageViewState)

    func setPresentationError(_ error: ExplorePresentationError?)

    // 信息流卡片关注（CR-034）
    func beginFollow(userId: String)
    func endFollow(userId: String)
    /// 关注 / 取关成功：局部回写社区流内该作者的卡片关注态（不整页重载）
    func applyFollowResult(userId: String, followed: Bool)
    func setFollowError(_ failure: CommunityFailure?)
}

// MARK: - Route

protocol CommunityModelRouterProtocol: MviModelRouterProtocol {
    func routeToArticle(ref: ArticleRevisionRef)
    func routeToCard(ref: CardRevisionRef)
    func routeToWeb(url: URL)
    func routeToNative(_ destination: ExploreNativeDestination)
    /// 社区帖子详情（CR-026）
    func routeToCommunityPost(postId: String)
    /// 社群详情（CR-026）
    func routeToCommunityGroup(groupId: String)
    /// 活动详情（CR-027）
    func routeToActivity(activityId: String)
    /// 聚合搜索页（CR-031）
    func routeToSearch()
    /// 发帖页（CR-032）
    func routeToCompose()
    /// 他人主页（CR-034）
    func routeToUserProfile(userId: String)
    /// 话题帖子列表（CR-041）
    func routeToCommunityTopic(topicId: String, name: String?)
}
