//
//  CommunityActivityIntentProtocol.swift
//  iov
//
//  Created by CR IOS-APP-DSN-CR-027 on 2026/12/09.
//

import Foundation

/// 活动详情意图（IOS-APP-SPEC设计 §35.4 / §35.6）。
///
/// 浏览（详情 / 评论列表 / 计数）匿名可用；发表 / 回复 / 删除评论与点赞需登录，
/// 登录门禁由视图层 `CommunityLoginCoordinator` 承担，Intent 只做业务编排。
protocol CommunityActivityIntentProtocol: MviIntentProtocol {
    /// 首屏加载（详情 + 互动计数 + 一级评论首页）
    func viewOnAppear()
    /// 首屏失败重试
    func retry()
    /// 加载更多一级评论（page 递增）
    func loadMoreComments()
    /// 评论区块单独重试（保留详情主体）
    func retryComments()
    /// 展开 / 收起某条根评论的回复
    func toggleReplies(rootId: String)
    /// 加载更多回复（page 递增）
    func loadMoreReplies(rootId: String)
    /// 发表一级评论（`parentId == nil`）或回复某条根评论
    func submitComment(content: String, parentId: String?)
    /// 删除自己的评论
    func deleteComment(commentId: String)
    /// 点赞 / 取消点赞（按当前 `liked` 取反）
    func toggleLike()
    /// 关闭非阻塞错误
    func dismissPresentationError()
}
