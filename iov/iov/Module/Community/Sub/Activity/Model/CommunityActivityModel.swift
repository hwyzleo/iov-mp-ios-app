//
//  CommunityActivityModel.swift
//  iov
//
//  Created by CR IOS-APP-DSN-CR-027 on 2026/12/09.
//

import SwiftUI

final class CommunityActivityModel: ObservableObject, CommunityActivityModelStateProtocol {
    @Published private(set) var contentState: CommunityActivityTypes.Model.ContentState = .loading
    @Published private(set) var detail: ExploreActivityDetailViewState?
    @Published private(set) var interaction: CommunityInteractionStatViewState?
    @Published private(set) var comments: [CommunityCommentViewState] = []
    @Published private(set) var commentsPage = 0
    @Published private(set) var commentsHasMore = false
    @Published private(set) var isLoadingComments = false
    @Published private(set) var commentsError: CommunityFailure?
    @Published private(set) var replyPages: [String: CommunityReplyPageViewState] = [:]
    @Published private(set) var expandedReplyRootIds: Set<String> = []
    @Published private(set) var loadingReplyRootIds: Set<String> = []
    @Published private(set) var replyErrors: [String: CommunityFailure] = [:]
    @Published private(set) var isSubmitting = false
    @Published private(set) var isLiking = false
    @Published private(set) var deletingCommentIds: Set<String> = []
    @Published private(set) var presentationError: CommunityFailure?

    let routerSubject = CommunityActivityRouter.Subjects()

    /// 点赞写入的服务端确认结果覆盖值（不在本地推算计数；下次互动计数刷新后清除）
    private var likedOverride: Bool?
    private var likeCountOverride: Int?

    // MARK: - 派生展示口径（§35.5）

    var displayedLikeCount: Int? {
        return likeCountOverride ?? interaction?.likeCount ?? detail?.likeCount
    }

    var displayedCommentCount: Int? {
        return interaction?.commentCount ?? detail?.commentCount
    }

    var displayedLiked: Bool {
        return likedOverride ?? interaction?.liked ?? false
    }

    var canLike: Bool {
        return interaction?.likeable ?? detail?.likeable ?? true
    }

    var canComment: Bool {
        return interaction?.commentable ?? detail?.commentable ?? true
    }
}

// MARK: - Action Protocol

extension CommunityActivityModel: CommunityActivityModelActionProtocol {

    func displayLoading() {
        if detail == nil {
            contentState = .loading
        }
    }

    func displayError(text: String) {
        displayDetailError(.unknown)
    }

    func updateDetail(_ detail: ExploreActivityDetailViewState) {
        self.detail = detail
        contentState = .content
        presentationError = nil
    }

    func displayDetailError(_ failure: CommunityFailure) {
        if detail == nil {
            contentState = .error(failure)
        } else {
            presentationError = failure
        }
    }

    // MARK: 互动计数

    func updateInteraction(_ stat: CommunityInteractionStatViewState) {
        interaction = stat
        // 服务端计数快照到达后，本地点赞覆盖值随之失效
        likedOverride = nil
        likeCountOverride = nil
    }

    func beginLike() {
        isLiking = true
        presentationError = nil
    }

    func endLike() {
        isLiking = false
    }

    func applyLikeResult(_ result: CommunityLikeResultViewState) {
        isLiking = false
        likedOverride = result.liked
        likeCountOverride = result.likeCount
    }

    // MARK: 一级评论

    func beginCommentsLoad(replacing: Bool) {
        isLoadingComments = true
        commentsError = nil
        if replacing {
            presentationError = nil
        }
    }

    func replaceComments(_ page: CommunityCommentPageViewState) {
        isLoadingComments = false
        comments = page.items
        commentsPage = page.page
        commentsHasMore = page.hasMore
        commentsError = nil
        // 详情 / 评论被整体替换后，丢弃不属于当前评论集合的回复缓存
        let validRootIds = Set(page.items.map(\.id))
        replyPages = replyPages.filter { validRootIds.contains($0.key) }
        expandedReplyRootIds = expandedReplyRootIds.intersection(validRootIds)
        loadingReplyRootIds = loadingReplyRootIds.intersection(validRootIds)
        replyErrors = replyErrors.filter { validRootIds.contains($0.key) }
    }

    func appendComments(_ page: CommunityCommentPageViewState) {
        isLoadingComments = false
        // 追加去重（按 commentId），保持服务端顺序
        var seen = Set(comments.map(\.id))
        var merged = comments
        for item in page.items where !seen.contains(item.id) {
            seen.insert(item.id)
            merged.append(item)
        }
        comments = merged
        commentsPage = page.page
        commentsHasMore = page.hasMore
        commentsError = nil
    }

    func failCommentsLoad(_ failure: CommunityFailure) {
        isLoadingComments = false
        commentsError = failure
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
            if !comments.contains(where: { $0.id == comment.id }) {
                comments.insert(comment, at: 0)
            }
        }
    }

    // MARK: 删除

    func beginDeleteComment(commentId: String) {
        deletingCommentIds.insert(commentId)
        presentationError = nil
    }

    func endDeleteComment(commentId: String, removed: Bool) {
        deletingCommentIds.remove(commentId)
        guard removed else { return }
        comments = comments.filter { $0.id != commentId }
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
    }

    func setPresentationError(_ failure: CommunityFailure?) {
        presentationError = failure
    }
}

// MARK: - Route

extension CommunityActivityModel: CommunityActivityModelRouterProtocol {
    func closeScreen() {}
}
