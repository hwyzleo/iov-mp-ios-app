//
//  CommunityRoute.swift
//  iov
//
//  Created by iov on 2026/12/16.
//

import Foundation

/// 探索 / 社区域路由枚举（统一路由，承接旧 `CommunityRouter.ScreenType`）。
/// 跨模块跳转（购车订单详情 / 购车首页）直接走 `AppRoute.marketing(...)`，不再在本域定义。
enum CommunityRoute: Hashable {
    case article(articleId: String, revisionId: String)
    case card(cardId: String, revisionId: String)
    case communityPost(postId: String)
    case communityGroup(groupId: String)
    /// 话题下帖子列表（IOS-APP-DSN-CR-041）；`name` 为话题名（页面标题直接展示话题名）
    case communityTopic(topicId: String, name: String?)
    case activity(activityId: String)
    case search
    case compose
    case composeEdit(postId: String)
    case composeRepost(postId: String)
    case userProfile(userId: String)
    case web(URL)
}
