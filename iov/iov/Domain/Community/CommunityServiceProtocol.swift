//
//  CommunityServiceProtocol.swift
//  iov
//
//  Created by CR IOS-APP-DSN-CR-026 on 2026/12/08.
//

import Foundation

/// 社区域只读 + 评论写服务（mkt-comm `/api/mobile/comm/v1`，IOS-APP-SPEC设计 §34.4）。
///
/// 只保留 Protocol + Real：**不提供 mock 成功实现**，避免“假社区数据”回流。
/// 浏览匿名可用；发表 / 回复 / 删除评论需登录，登录门禁由视图层 `CommunityLoginCoordinator` 承担。
protocol CommunityServiceProtocol {

    /// 帖子详情（post + 根评论一页）
    func loadPostDetail(postId: String,
                        completion: @escaping (Result<CommunityPostDetailViewState, CommunityFailure>) -> Void)

    /// 楼中楼回复分页（`page` 从 0 起）
    func loadReplies(rootId: String,
                     page: Int,
                     size: Int,
                     completion: @escaping (Result<CommunityReplyPageViewState, CommunityFailure>) -> Void)

    /// 发表评论 / 回复（`parentId` 为空表示一级评论）
    func createComment(postId: String,
                       content: String,
                       parentId: String?,
                       completion: @escaping (Result<CommunityCommentViewState, CommunityFailure>) -> Void)

    /// 删除自己的评论
    func deleteComment(commentId: String,
                       completion: @escaping (Result<Void, CommunityFailure>) -> Void)

    /// 社群详情（公开只读）
    func loadGroup(groupId: String,
                   completion: @escaping (Result<CommunityGroupViewState, CommunityFailure>) -> Void)

    /// 群内帖子分页（公开只读，`page` 从 0 起）
    func loadGroupPosts(groupId: String,
                        page: Int,
                        size: Int,
                        completion: @escaping (Result<CommunityGroupPostsViewState, CommunityFailure>) -> Void)

    // MARK: - 通用互动（`bizType + bizId`，IOS-APP-DSN-CR-027 §35.5）

    /// 按互动目标取一级评论物理分页（`page` 从 0 起，匿名可读；本人待审可见）
    func loadComments(bizType: String,
                      bizId: String,
                      page: Int,
                      size: Int,
                      completion: @escaping (Result<CommunityCommentPageViewState, CommunityFailure>) -> Void)

    /// 按互动目标发表评论 / 回复（需登录；`parentId` 为空表示一级评论）
    func createComment(bizType: String,
                       bizId: String,
                       content: String,
                       parentId: String?,
                       completion: @escaping (Result<CommunityCommentViewState, CommunityFailure>) -> Void)

    /// 互动计数与点赞状态（匿名可读；`commentable / likeable` 可能为 nil）
    func loadInteractionStat(bizType: String,
                             bizId: String,
                             completion: @escaping (Result<CommunityInteractionStatViewState, CommunityFailure>) -> Void)

    /// 点赞（需登录，幂等）
    func like(targetType: String,
              targetId: String,
              completion: @escaping (Result<CommunityLikeResultViewState, CommunityFailure>) -> Void)

    /// 取消点赞（需登录，幂等，服务端不校验目标快照）
    func unlike(targetType: String,
                targetId: String,
                completion: @escaping (Result<CommunityLikeResultViewState, CommunityFailure>) -> Void)
}
