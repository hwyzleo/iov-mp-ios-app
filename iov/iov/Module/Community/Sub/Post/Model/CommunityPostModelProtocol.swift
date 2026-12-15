//
//  CommunityPostModelProtocol.swift
//  iov
//
//  Created by CR IOS-APP-DSN-CR-026 on 2026/12/08.
//

import SwiftUI

// MARK: - View State

protocol CommunityPostModelStateProtocol: AnyObject {
    var contentState: CommunityPostTypes.Model.ContentState { get }
    var detail: CommunityPostDetailViewState? { get }
    /// 展示用评论数（服务端值 + 本次会话内服务端已确认的写入增量）
    var displayedCommentCount: Int { get }
    var replyPages: [String: CommunityReplyPageViewState] { get }
    var expandedReplyRootIds: Set<String> { get }
    var loadingReplyRootIds: Set<String> { get }
    var replyErrors: [String: CommunityFailure] { get }
    var isSubmitting: Bool { get }
    var deletingCommentIds: Set<String> { get }
    var presentationError: CommunityFailure? { get }
    /// 帖子删除进行中（CR-032）
    var isDeletingPost: Bool { get }
    /// 当前帖子已被作者删除（视图提示后关闭详情页）
    var didDeletePost: Bool { get }
    /// 来自编辑 / 转发页返回：需强制重载详情（重新进入待审核）
    var needsRefreshAfterCompose: Bool { get }
    /// 关注 / 取关在途（按钮 loading 且禁用，CR-034）
    var followingUserIds: Set<String> { get }
    var routerSubject: CommunityPostRouter.Subjects { get }
}

// MARK: - Intent Action

protocol CommunityPostModelActionProtocol: MviModelActionProtocol {
    func displayLoading()
    func updateDetail(_ detail: CommunityPostDetailViewState)
    func displayDetailError(_ failure: CommunityFailure)

    func toggleReplies(rootId: String)
    func beginRepliesLoad(rootId: String)
    func applyReplyPage(_ page: CommunityReplyPageViewState)
    func failRepliesLoad(rootId: String, failure: CommunityFailure)
    func endRepliesLoad(rootId: String)

    func beginSubmit()
    func endSubmit()
    func applyCreatedComment(_ comment: CommunityCommentViewState, parentId: String?)

    func beginDeleteComment(commentId: String)
    func endDeleteComment(commentId: String, removed: Bool)

    // MARK: 作者本人操作（CR-032）

    func beginDeletePost()
    /// 帖子删除结束（`removed == true` 时置删除成功标记）
    func endDeletePost(removed: Bool)
    /// 编辑 / 转发跳转前打标：返回详情页时强制重载一次
    func markNeedsRefreshAfterCompose()
    func clearNeedsRefreshAfterCompose()

    // MARK: 作者关注（CR-034）

    func beginFollow(userId: String)
    func endFollow(userId: String)
    /// 关注 / 取关成功：按服务端返回回写详情作者关注态（不重拉详情，避免浏览量累加）
    func applyFollowResult(userId: String, followed: Bool)

    func setPresentationError(_ failure: CommunityFailure?)
}
