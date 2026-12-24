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

    // MARK: - 用户帖子分页（IOS-APP-DSN-CR-033 §41）
    //
    // 只消费 mkt-comm 已实现契约 `GET /user/{userId}/posts`（仅已发布帖子、排除拉黑关系）。
    // 查看本人帖子需登录，登录门禁由「我的」页已登录场景承担；无 mock 成功实现。

    /// 用户发布的帖子分页（`page` 从 0 起）
    func loadUserPosts(userId: String,
                       page: Int,
                       size: Int,
                       completion: @escaping (Result<CommunityUserPostsViewState, CommunityFailure>) -> Void)

    // MARK: - 话题列表（IOS-APP-DSN-CR-040 §48.3）
    //
    // 只消费 mkt-comm 已实现契约 `GET /api/mobile/comm/v1/topic`（仅 NORMAL、置顶优先、物理分页）；
    // 选择器内失败非阻塞可重试；无 mock 成功实现（沿用既有纪律，源码扫描守护）。

    /// 话题列表分页（`page` 从 0 起）
    func loadTopics(page: Int,
                    size: Int,
                    completion: @escaping (Result<CommunityTopicPageViewState, CommunityFailure>) -> Void)

    // MARK: - 话题下帖子列表（IOS-APP-DSN-CR-041）
    //
    // 只消费 mkt-comm 已实现契约 `GET /api/mobile/comm/v1/topic/{topicId}/posts`
    //（匿名可读、仅已发布帖子、物理分页、page 0 基）；
    // 空 topicId 本地拦截零请求；无 mock 成功实现（沿用既有纪律，源码扫描守护）。

    /// 话题下帖子分页（`page` 从 0 起）
    func loadTopicPosts(topicId: String,
                        page: Int,
                        size: Int,
                        completion: @escaping (Result<CommunityTopicPostsViewState, CommunityFailure>) -> Void)

    // MARK: - 关注 / 粉丝 / 他人主页（IOS-APP-DSN-CR-034 §42.3）
    //
    // 只消费 mkt-comm 已实现契约：`POST|DELETE /follow`、`GET /user/{userId}/followers|following`、
    // 以及既有 `GET /user/{userId}/profile`（上游已补齐 nickname/avatarUrl）。
    // 关注 / 取关需登录（视图层 `CommunityLoginCoordinator` 承担）；主页与列表匿名可读。
    // 无 mock 成功实现（沿用既有纪律，源码扫描守护）。

    /// 关注（幂等，需登录）
    func follow(targetUserId: String,
                completion: @escaping (Result<CommunityFollowResultViewState, CommunityFailure>) -> Void)

    /// 取消关注（幂等，需登录）
    func unfollow(targetUserId: String,
                  completion: @escaping (Result<CommunityFollowResultViewState, CommunityFailure>) -> Void)

    /// 他人主页头部（`profileVisible == false` 表示后端拒绝可见，降级为不可见事实而非页面级错误）
    func profile(userId: String,
                 completion: @escaping (Result<CommunityUserProfileViewState, CommunityFailure>) -> Void)

    /// 粉丝列表分页（`page` 从 0 起）
    func loadFollowers(userId: String,
                       page: Int,
                       size: Int,
                       completion: @escaping (Result<CommunityFollowPageViewState, CommunityFailure>) -> Void)

    /// 关注列表分页（`page` 从 0 起）
    func loadFollowing(userId: String,
                       page: Int,
                       size: Int,
                       completion: @escaping (Result<CommunityFollowPageViewState, CommunityFailure>) -> Void)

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

    // MARK: - 发帖 / 编辑 / 删除 / 转发（IOS-APP-DSN-CR-032 §40.4）
    //
    // 发帖 / 编辑 / 删除 / 转发均需登录（登录门禁由视图层 `CommunityLoginCoordinator` 承担）；
    // 响应复用既有 `CommPostDTO`，经 `CommunityViewStateMapper` 映射为帖子卡片状态。

    /// 发帖（正文与图片不能同时为空；成功后进入待审核，不立即出现在信息流）
    /// `location` 可选（IOS-APP-DSN-CR-039）：nil / 全空视为未定位，不传 location 字段
    func createPost(content: String?,
                    images: [String],
                    location: CommunityPostLocation?,
                    completion: @escaping (Result<ExplorePostItemViewState, CommunityFailure>) -> Void)

    /// 编辑自己的帖子（重新进入待审核；`location` nil 表示清除位置）
    func updatePost(postId: String,
                    content: String?,
                    images: [String],
                    location: CommunityPostLocation?,
                    completion: @escaping (Result<ExplorePostItemViewState, CommunityFailure>) -> Void)

    /// 删除自己的帖子
    func deletePost(postId: String,
                    completion: @escaping (Result<Void, CommunityFailure>) -> Void)

    /// 转发帖子（附言可空、不传图片）
    func repostPost(postId: String,
                    content: String?,
                    completion: @escaping (Result<ExplorePostItemViewState, CommunityFailure>) -> Void)

    // MARK: - 图片上传（预签名直传，IOS-APP-DSN-CR-032 §40.4 / §40.8）

    /// 申请图片上传（返回预签名 PUT 凭证，响应严格校验方法 / 地址 / 过期时间）
    func requestImageUpload(filename: String,
                            contentType: String,
                            size: Int64,
                            completion: @escaping (Result<CommunityImageUploadTaskViewState, CommunityFailure>) -> Void)

    /// 预签名地址直传（不经 `TspManager`、不带业务凭证头）
    func uploadImageBinary(task: CommunityImageUploadTaskViewState,
                           data: Data,
                           completion: @escaping (Result<Void, CommunityFailure>) -> Void)

    /// 完成图片上传确认（返回可访问地址 `accessUrl`）
    func completeImageUpload(objectId: String,
                             completion: @escaping (Result<CommunityImageUploadResultViewState, CommunityFailure>) -> Void)
}
