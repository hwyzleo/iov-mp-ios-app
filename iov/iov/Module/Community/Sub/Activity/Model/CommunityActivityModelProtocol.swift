//
//  CommunityActivityModelProtocol.swift
//  iov
//
//  Created by CR IOS-APP-DSN-CR-027 on 2026/12/09.
//

import SwiftUI

// MARK: - View State

protocol CommunityActivityModelStateProtocol: AnyObject {
    var contentState: CommunityActivityTypes.Model.ContentState { get }
    var detail: ExploreActivityDetailViewState? { get }
    /// 互动计数与点赞状态（mkt-comm），失败时为 nil 并回退 CMS 详情口径
    var interaction: CommunityInteractionStatViewState? { get }
    var comments: [CommunityCommentViewState] { get }
    var commentsPage: Int { get }
    var commentsHasMore: Bool { get }
    var isLoadingComments: Bool { get }
    /// 评论区块失败（详情主体保留）
    var commentsError: CommunityFailure? { get }
    var replyPages: [String: CommunityReplyPageViewState] { get }
    var expandedReplyRootIds: Set<String> { get }
    var loadingReplyRootIds: Set<String> { get }
    var replyErrors: [String: CommunityFailure] { get }
    var isSubmitting: Bool { get }
    var isLiking: Bool { get }
    var deletingCommentIds: Set<String> { get }
    var presentationError: CommunityFailure? { get }
    var routerSubject: CommunityActivityRouter.Subjects { get }

    /// 展示用点赞数：互动 stat 优先，缺失回退 CMS 详情；两者皆缺 → nil（不渲染 0）
    var displayedLikeCount: Int? { get }
    /// 展示用评论数：口径同点赞数
    var displayedCommentCount: Int? { get }
    var displayedLiked: Bool { get }
    /// 可点赞：stat 开关优先，缺失回退 CMS 详情，皆缺失按允许尝试（服务端兜底）
    var canLike: Bool { get }
    /// 可评论：口径同可点赞
    var canComment: Bool { get }
}

// MARK: - Intent Action

protocol CommunityActivityModelActionProtocol: MviModelActionProtocol {
    func displayLoading()
    func updateDetail(_ detail: ExploreActivityDetailViewState)
    func displayDetailError(_ failure: CommunityFailure)

    func updateInteraction(_ stat: CommunityInteractionStatViewState)

    func beginLike()
    func endLike()
    func applyLikeResult(_ result: CommunityLikeResultViewState)

    func beginCommentsLoad(replacing: Bool)
    func replaceComments(_ page: CommunityCommentPageViewState)
    func appendComments(_ page: CommunityCommentPageViewState)
    func failCommentsLoad(_ failure: CommunityFailure)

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

    func setPresentationError(_ failure: CommunityFailure?)
}
