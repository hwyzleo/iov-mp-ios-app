//
//  CommunitySearchModelProtocol.swift
//  iov
//
//  Created by CR IOS-APP-DSN-CR-031 on 2026/12/11.
//

import SwiftUI

// MARK: - View State

protocol CommunitySearchModelStateProtocol: AnyObject {
    /// 输入框文本（模型驱动，历史词点击可直接回填）
    var query: String { get }
    /// 最近一次已提交的关键词（分页 / 重试的上下文）
    var submittedKeyword: String? { get }
    var selectedTab: ExploreSearchTab { get }
    var contentState: CommunitySearchTypes.Model.ContentState { get }
    /// 五域聚合结果；首次搜索成功前为 nil
    var domains: ExploreSearchDomainsViewState? { get }
    /// 本地搜索历史（最近优先）
    var history: [String] { get }
    /// 关键词本地校验失败（空 / 超过 64 字符）
    var isKeywordInvalid: Bool { get }
    /// 正在加载更多的分域 Tab
    var loadingMoreTabs: Set<ExploreSearchTab> { get }
    var presentationError: ExploreFailure? { get }
    /// 关注 / 取关在途的作者（CR-034）
    var followingUserIds: Set<String> { get }
    /// 关注 / 取关失败提示（非阻塞，CR-034）
    var followError: CommunityFailure? { get }
}

// MARK: - Intent Action

protocol CommunitySearchModelActionProtocol: MviModelActionProtocol {
    func updateQuery(_ text: String)
    func displayKeywordInvalid()
    func beginSearch(keyword: String)
    func applySearch(_ search: ExploreSearchViewState)
    func displaySearchError(_ failure: ExploreFailure)
    func selectTab(_ tab: ExploreSearchTab)
    func beginLoadMore(tab: ExploreSearchTab)
    func applyDomainPage(_ page: CommunitySearchDomainPage)
    func failLoadMore(tab: ExploreSearchTab, failure: ExploreFailure)
    func applyHistory(_ history: [String])
    func setPresentationError(_ failure: ExploreFailure?)
    /// 关注 / 取关在途标记（CR-034）
    func beginFollow(userId: String)
    func endFollow(userId: String)
    /// 关注 / 取关成功：局部回写帖子结果内该作者的关注态（不整页重载）
    func applyFollowResult(userId: String, followed: Bool)
    func setFollowError(_ failure: CommunityFailure?)
}

// MARK: - Route

protocol CommunitySearchModelRouterProtocol: MviModelRouterProtocol {
    /// 帖子详情（复用社区帖子路由）
    func routeToCommunityPost(postId: String)
    /// 群详情（复用社群路由）
    func routeToCommunityGroup(groupId: String)
    /// 活动详情（复用活动路由）
    func routeToActivity(activityId: String)
    /// 用户主页（CR-034）
    func routeToUserProfile(userId: String)
    /// 话题帖子列表（CR-041）
    func routeToCommunityTopic(topicId: String, name: String?)
}
