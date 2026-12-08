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

    func setPresentationError(_ failure: CommunityFailure?)
}
