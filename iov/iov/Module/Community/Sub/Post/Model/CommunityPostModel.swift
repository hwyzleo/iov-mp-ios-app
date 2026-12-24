//
//  CommunityPostModel.swift
//  iov
//
//  Created by CR IOS-APP-DSN-CR-026 on 2026/12/08.
//

import SwiftUI

final class CommunityPostModel: ObservableObject, CommunityPostModelStateProtocol {
    @Published private(set) var contentState: CommunityPostTypes.Model.ContentState = .loading
    @Published private(set) var detail: CommunityPostDetailViewState?
    @Published private(set) var replyPages: [String: CommunityReplyPageViewState] = [:]
    @Published private(set) var expandedReplyRootIds: Set<String> = []
    @Published private(set) var loadingReplyRootIds: Set<String> = []
    @Published private(set) var replyErrors: [String: CommunityFailure] = [:]
    @Published private(set) var isSubmitting = false
    @Published private(set) var deletingCommentIds: Set<String> = []
    @Published private(set) var presentationError: CommunityFailure?
    /// 帖子删除进行中（CR-032）
    @Published private(set) var isDeletingPost = false
    /// 帖子已删除：视图提示后关闭详情页
    @Published private(set) var didDeletePost = false
    /// 从编辑 / 转发页返回后需重载详情一次
    @Published private(set) var needsRefreshAfterCompose = false
    /// 关注 / 取关在途（CR-034）
    @Published private(set) var followingUserIds: Set<String> = []

    /// 本次会话内服务端已确认的评论写入增量（创建 +1、删除 -1）。
    /// 不重拉详情，避免服务端对非本人访问累加浏览量（§34.11 R-026-2）。
    private var commentCountDelta = 0

    var displayedCommentCount: Int {
        let base = detail?.post.commentCount ?? 0
        return max(base + commentCountDelta, 0)
    }
}

// MARK: - Action Protocol

extension CommunityPostModel: CommunityPostModelActionProtocol {

    func displayLoading() {
        if detail == nil {
            contentState = .loading
        }
    }

    func displayError(text: String) {
        displayDetailError(.unknown)
    }

    func updateDetail(_ detail: CommunityPostDetailViewState) {
        self.detail = detail
        contentState = .content
        presentationError = nil
        // 新详情视为服务端最新事实，重置会话内增量
        commentCountDelta = 0
        // 丢弃不属于当前帖子的回复缓存
        let validRootIds = Set(detail.comments.map(\.id))
        replyPages = replyPages.filter { validRootIds.contains($0.key) }
        expandedReplyRootIds = expandedReplyRootIds.intersection(validRootIds)
        loadingReplyRootIds = loadingReplyRootIds.intersection(validRootIds)
        replyErrors = replyErrors.filter { validRootIds.contains($0.key) }
    }

    func displayDetailError(_ failure: CommunityFailure) {
        if detail == nil {
            contentState = .error(failure)
        } else {
            presentationError = failure
        }
    }

    // MARK: 回复

    func toggleReplies(rootId: String) {
        if expandedReplyRootIds.contains(rootId) {
            expandedReplyRootIds.remove(rootId)
        } else {
            expandedReplyRootIds.insert(rootId)
        }
    }

    func beginRepliesLoad(rootId: String) {
        loadingReplyRootIds.insert(rootId)
        replyErrors.removeValue(forKey: rootId)
    }

    func applyReplyPage(_ page: CommunityReplyPageViewState) {
        loadingReplyRootIds.remove(page.rootId)
        guard let existing = replyPages[page.rootId] else {
            replyPages[page.rootId] = page
            return
        }
        // 追加去重（按 commentId），保持服务端顺序
        var seen = Set(existing.items.map(\.id))
        var merged = existing.items
        for item in page.items where !seen.contains(item.id) {
            seen.insert(item.id)
            merged.append(item)
        }
        replyPages[page.rootId] = CommunityReplyPageViewState(rootId: page.rootId,
                                                               items: merged,
                                                               total: page.total,
                                                               page: page.page,
                                                               size: page.size,
                                                               hasMore: page.hasMore)
    }

    func failRepliesLoad(rootId: String, failure: CommunityFailure) {
        loadingReplyRootIds.remove(rootId)
        replyErrors[rootId] = failure
        presentationError = failure
    }

    func endRepliesLoad(rootId: String) {
        loadingReplyRootIds.remove(rootId)
    }

    // MARK: 发表

    func beginSubmit() {
        isSubmitting = true
        presentationError = nil
    }

    func endSubmit() {
        isSubmitting = false
    }

    func applyCreatedComment(_ comment: CommunityCommentViewState, parentId: String?) {
        isSubmitting = false
        presentationError = nil
        guard let detail = detail else { return }
        if let parentId = parentId, !parentId.isEmpty {
            // 回复：插入对应根评论的回复列表末尾（服务端按时间升序返回）
            let rootId = replyPages[parentId]?.rootId ?? parentId
            if let page = replyPages[rootId] {
                var items = page.items
                if !items.contains(where: { $0.id == comment.id }) {
                    items.append(comment)
                }
                replyPages[rootId] = CommunityReplyPageViewState(rootId: rootId,
                                                                  items: items,
                                                                  total: max(page.total, items.count),
                                                                  page: page.page,
                                                                  size: page.size,
                                                                  hasMore: page.hasMore)
            }
            expandedReplyRootIds.insert(rootId)
        } else {
            var comments = detail.comments
            if !comments.contains(where: { $0.id == comment.id }) {
                comments.insert(comment, at: 0)
            }
            self.detail = CommunityPostDetailViewState(post: detail.post,
                                                       comments: comments,
                                                       commentTotal: detail.commentTotal + 1,
                                                       commentPage: detail.commentPage,
                                                       commentSize: detail.commentSize)
        }
        commentCountDelta += 1
    }

    // MARK: 删除

    func beginDeleteComment(commentId: String) {
        deletingCommentIds.insert(commentId)
        presentationError = nil
    }

    func endDeleteComment(commentId: String, removed: Bool) {
        deletingCommentIds.remove(commentId)
        guard removed else { return }
        if var detail = detail {
            let comments = detail.comments.filter { $0.id != commentId }
            let removedRoot = comments.count != detail.comments.count
            detail = CommunityPostDetailViewState(post: detail.post,
                                                  comments: comments,
                                                  commentTotal: max(detail.commentTotal - (removedRoot ? 1 : 0), 0),
                                                  commentPage: detail.commentPage,
                                                  commentSize: detail.commentSize)
            self.detail = detail
        }
        for (rootId, page) in replyPages {
            let items = page.items.filter { $0.id != commentId }
            guard items.count != page.items.count else { continue }
            replyPages[rootId] = CommunityReplyPageViewState(rootId: page.rootId,
                                                              items: items,
                                                              total: max(page.total - 1, 0),
                                                              page: page.page,
                                                              size: page.size,
                                                              hasMore: page.hasMore)
        }
        commentCountDelta -= 1
    }

    func beginFollow(userId: String) {
        followingUserIds.insert(userId)
    }

    func endFollow(userId: String) {
        followingUserIds.remove(userId)
    }

    func applyFollowResult(userId: String, followed: Bool) {
        guard let current = detail, current.post.userId == userId else { return }
        detail = CommunityPostDetailViewState(post: current.post.withFollowed(followed),
                                              comments: current.comments,
                                              commentTotal: current.commentTotal,
                                              commentPage: current.commentPage,
                                              commentSize: current.commentSize)
    }

    func setPresentationError(_ failure: CommunityFailure?) {
        presentationError = failure
    }

    // MARK: 作者本人操作（CR-032）

    func beginDeletePost() {
        isDeletingPost = true
        presentationError = nil
    }

    func endDeletePost(removed: Bool) {
        isDeletingPost = false
        if removed {
            didDeletePost = true
            presentationError = nil
        }
    }

    func markNeedsRefreshAfterCompose() {
        needsRefreshAfterCompose = true
    }

    func clearNeedsRefreshAfterCompose() {
        needsRefreshAfterCompose = false
    }
}

// MARK: - Route

extension CommunityPostModel: CommunityPostModelRouterProtocol {
    func closeScreen() {}

    func routeToGroup(groupId: String) {
        guard !groupId.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return }
        AppRouter.shared.push(.community(.communityGroup(groupId: groupId)))
    }

    func routeToUserProfile(userId: String) {
        guard !userId.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return }
        AppRouter.shared.push(.community(.userProfile(userId: userId)))
    }

    func routeToEdit(postId: String) {
        guard !postId.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return }
        AppRouter.shared.push(.community(.composeEdit(postId: postId)))
    }

    func routeToRepost(postId: String) {
        guard !postId.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return }
        AppRouter.shared.push(.community(.composeRepost(postId: postId)))
    }

    func routeToCommunityTopic(topicId: String, name: String?) {
        let trimmed = topicId.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        let trimmedName = (name ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        AppRouter.shared.push(.community(.communityTopic(topicId: trimmed,
                                                         name: trimmedName.isEmpty ? nil : trimmedName)))
    }
}
