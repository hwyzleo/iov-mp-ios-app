//
//  CommunityViewState.swift
//  iov
//
//  Created by CR IOS-APP-DSN-CR-026 on 2026/12/08.
//

import Foundation

/// 社区域分页常量（IOS-APP-SPEC设计 §34.5）
enum CommunityPaging {
    /// 评论回复 / 群帖子物理分页页大小（page 从 0 起）
    static let pageSize = 20
}

// MARK: - 评论

/// 评论（根评论 / 楼中楼回复）视图状态。
///
/// 纪律：作者字段可空（缺失不渲染昵称头像，不回退 userId）；
/// `replyCount` 只用于「展开 N 条回复」，不参与分页判定。
struct CommunityCommentViewState: Identifiable, Equatable {
    let id: String
    let postId: String?
    let userId: String?
    let authorName: String?
    let authorAvatarURL: URL?
    let content: String?
    let rootId: String?
    let parentId: String?
    let replyToUserId: String?
    let likeCount: Int?
    let replyCount: Int
    /// 审核状态（VISIBLE / PENDING / HIDDEN / DELETED）；活动评论先审后发，PENDING 为本人待审
    let status: String?
    let createdAt: Date?

    /// 待审标记：服务端只对本人下发 PENDING，展示层仍需校验归属（不向他人暴露审核态）
    func showsPendingBadge(currentUserId: String?) -> Bool {
        guard let status = status?.trimmingCharacters(in: .whitespacesAndNewlines).uppercased(),
              status == "PENDING" else {
            return false
        }
        return canDelete(currentUserId: currentUserId)
    }

    /// 删除入口：仅本人评论（未登录 / 作者缺失一律不展示）
    func canDelete(currentUserId: String?) -> Bool {
        guard let currentUserId = currentUserId?.trimmingCharacters(in: .whitespacesAndNewlines),
              !currentUserId.isEmpty,
              let userId = userId?.trimmingCharacters(in: .whitespacesAndNewlines),
              !userId.isEmpty else {
            return false
        }
        return currentUserId == userId
    }
}

// MARK: - 帖子详情

/// 帖子详情：`post` 复用社区信息流卡片状态（作者行 / 图片 / 话题 / 只读计数 / 时间）。
struct CommunityPostDetailViewState: Equatable {
    let post: ExplorePostItemViewState
    /// 根评论一页（服务端默认页大小，客户端不支持根评论翻页）
    let comments: [CommunityCommentViewState]
    let commentTotal: Int
    let commentPage: Int
    let commentSize: Int
}

/// 楼中楼回复分页
struct CommunityReplyPageViewState: Equatable {
    let rootId: String
    let items: [CommunityCommentViewState]
    let total: Int
    let page: Int
    let size: Int
    let hasMore: Bool
}

// MARK: - 互动目标分页与计数（活动评论 / 点赞，CR-027）

/// 按互动目标（`bizType + bizId`）取一级评论的物理分页
struct CommunityCommentPageViewState: Equatable {
    let bizType: String
    let bizId: String
    let items: [CommunityCommentViewState]
    let total: Int
    let page: Int
    let size: Int
    let hasMore: Bool
}

/// 互动目标计数与点赞状态（`GET /interaction/stat`）
///
/// `commentable / likeable` 对活动为目标侧缓存快照，可能为 nil（未知）；
/// 为 nil 时由页面回退 CMS 详情开关，不猜测。
struct CommunityInteractionStatViewState: Equatable {
    let bizType: String
    let bizId: String
    let likeCount: Int
    let commentCount: Int
    let liked: Bool
    let commentable: Bool?
    let likeable: Bool?
}

/// 点赞 / 取消点赞的服务端确认结果
struct CommunityLikeResultViewState: Equatable {
    let liked: Bool
    let likeCount: Int
}

// MARK: - 社群

/// 社群详情（公开只读）
struct CommunityGroupViewState: Equatable {
    let groupId: String
    let name: String?
    let groupType: String?
    let vehicleSeriesName: String?
    let description: String?
    let avatarURL: URL?
    let memberCount: Int
    let joinMode: String?
    /// 当前用户与群关系（NONE / PENDING / MEMBER / ADMIN / OWNER），未登录为 nil
    let relation: String?
}

/// 群内帖子分页（公开只读）
struct CommunityGroupPostsViewState: Equatable {
    let groupId: String
    let items: [ExplorePostItemViewState]
    let total: Int
    let page: Int
    let size: Int
    let hasMore: Bool
}

// MARK: - 用户帖子分页（IOS-APP-DSN-CR-033 §41）

/// 用户发布的帖子分页（「我发布的帖子」列表）
struct CommunityUserPostsViewState: Equatable {
    let userId: String
    let items: [ExplorePostItemViewState]
    let total: Int
    let page: Int
    let size: Int
    let hasMore: Bool
}

// MARK: - 分页判定

enum CommunityPagingRule {
    /// 物理分页是否还有下一页：`page * size + 当前条数 < total`
    static func hasMore(total: Int, page: Int, size: Int, current: Int) -> Bool {
        guard size > 0 else { return false }
        return page * size + current < total
    }
}
