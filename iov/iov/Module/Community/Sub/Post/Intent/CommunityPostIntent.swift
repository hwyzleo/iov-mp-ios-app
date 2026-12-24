//
//  CommunityPostIntent.swift
//  iov
//
//  Created by CR IOS-APP-DSN-CR-026 on 2026/12/08.
//

import Foundation

final class CommunityPostIntent: MviIntentProtocol {
    private weak var modelAction: CommunityPostModelActionProtocol?
    private weak var modelRouter: CommunityPostModelRouterProtocol?
    private weak var modelState: CommunityPostModelStateProtocol?

    private let postId: String
    private let service: CommunityServiceProtocol

    /// 页面代次：仅用于丢弃首次加载的迟到响应（详情只请求一次）
    private var generation = 0
    private var isDetailLoading = false
    /// 在途的回复分页（rootId → page）
    private var inFlightReplyPages: [String: Int] = [:]

    init(model: CommunityPostModelActionProtocol & CommunityPostModelRouterProtocol & CommunityPostModelStateProtocol,
         postId: String,
         service: CommunityServiceProtocol = RealCommunityService()) {
        self.modelAction = model
        self.modelRouter = model
        self.modelState = model
        self.postId = postId.trimmingCharacters(in: .whitespacesAndNewlines)
        self.service = service
    }

    func viewOnAppear() {
        // 从编辑 / 转发页返回：强制重载一次详情（帖子重新进入待审核，服务端状态已变）
        if modelState?.needsRefreshAfterCompose ?? false {
            modelAction?.clearNeedsRefreshAfterCompose()
            loadDetail()
            return
        }
        guard modelState?.detail == nil, !isDetailLoading else { return }
        loadDetail()
    }
}

extension CommunityPostIntent: CommunityPostIntentProtocol {

    func retry() {
        guard !isDetailLoading else { return }
        loadDetail()
    }

    func toggleReplies(rootId: String) {
        guard !rootId.isEmpty else { return }
        let expanded = modelState?.expandedReplyRootIds.contains(rootId) ?? false
        modelAction?.toggleReplies(rootId: rootId)
        guard !expanded else { return }
        // 首次展开：拉第 0 页
        if modelState?.replyPages[rootId] == nil {
            loadReplies(rootId: rootId, page: 0)
        }
    }

    func loadMoreReplies(rootId: String) {
        guard let page = modelState?.replyPages[rootId], page.hasMore else { return }
        loadReplies(rootId: rootId, page: page.page + 1)
    }

    func submitComment(content: String, parentId: String?) {
        let trimmed = content.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            modelAction?.setPresentationError(.invalidArgument)
            return
        }
        guard trimmed.count <= CommunityPostConstants.maxCommentLength else {
            modelAction?.setPresentationError(.invalidArgument)
            return
        }
        guard !(modelState?.isSubmitting ?? false) else { return }
        guard !postId.isEmpty else {
            modelAction?.setPresentationError(.invalidArgument)
            return
        }

        modelAction?.beginSubmit()
        service.createComment(postId: postId, content: trimmed, parentId: parentId) { [weak self] result in
            guard let self = self else { return }
            self.onMain {
                switch result {
                case let .success(comment):
                    self.modelAction?.applyCreatedComment(comment, parentId: parentId)
                case let .failure(failure):
                    self.modelAction?.endSubmit()
                    self.handleFailure(failure)
                }
            }
        }
    }

    func deleteComment(commentId: String) {
        guard !commentId.isEmpty else { return }
        guard !(modelState?.deletingCommentIds.contains(commentId) ?? false) else { return }

        modelAction?.beginDeleteComment(commentId: commentId)
        service.deleteComment(commentId: commentId) { [weak self] result in
            guard let self = self else { return }
            self.onMain {
                switch result {
                case .success:
                    self.modelAction?.endDeleteComment(commentId: commentId, removed: true)
                case let .failure(failure):
                    self.modelAction?.endDeleteComment(commentId: commentId, removed: false)
                    self.handleFailure(failure)
                }
            }
        }
    }

    func dismissPresentationError() {
        modelAction?.setPresentationError(nil)
    }

    func onTapGroup(groupId: String) {
        modelRouter?.routeToGroup(groupId: groupId)
    }

    func onTapUser(_ userId: String) {
        let trimmed = userId.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        modelRouter?.routeToUserProfile(userId: trimmed)
    }

    /// 详情话题 chip（CR-041）：进入该话题帖子列表
    func onTapTopic(topicId: String, name: String?) {
        let trimmed = topicId.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        modelRouter?.routeToCommunityTopic(topicId: trimmed, name: name)
    }

    /// 详情作者关注 / 取关（CR-034）：状态以服务端返回为准，只回写详情头部（不重拉详情）
    func onTapFollow(userId: String) {
        let trimmed = userId.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        guard modelState?.followingUserIds.contains(trimmed) != true else { return }
        let isFollowed = modelState?.detail?.post.followed ?? false
        modelAction?.beginFollow(userId: trimmed)
        let finish: (Result<CommunityFollowResultViewState, CommunityFailure>) -> Void = { [weak self] result in
            guard let self = self else { return }
            self.modelAction?.endFollow(userId: trimmed)
            switch result {
            case let .success(view):
                self.modelAction?.applyFollowResult(userId: trimmed, followed: view.followed)
                self.modelAction?.setPresentationError(nil)
            case let .failure(failure):
                if failure == .unauthorized {
                    AuthEnvironment.shared.handleSessionExpired()
                }
                self.modelAction?.setPresentationError(failure)
            }
        }
        if isFollowed {
            service.unfollow(targetUserId: trimmed, completion: finish)
        } else {
            service.follow(targetUserId: trimmed, completion: finish)
        }
    }

    // MARK: 作者本人操作（CR-032）

    func onTapEdit() {
        guard let post = modelState?.detail?.post else { return }
        modelAction?.markNeedsRefreshAfterCompose()
        modelRouter?.routeToEdit(postId: post.postId)
    }

    func onTapRepost() {
        guard let post = modelState?.detail?.post else { return }
        modelAction?.markNeedsRefreshAfterCompose()
        modelRouter?.routeToRepost(postId: post.postId)
    }

    func deletePost() {
        guard let post = modelState?.detail?.post else { return }
        guard !(modelState?.isDeletingPost ?? false) else { return }
        modelAction?.beginDeletePost()
        service.deletePost(postId: post.postId) { [weak self] result in
            guard let self = self else { return }
            self.onMain {
                switch result {
                case .success:
                    self.modelAction?.endDeletePost(removed: true)
                case let .failure(failure):
                    self.modelAction?.endDeletePost(removed: false)
                    self.handleFailure(failure)
                }
            }
        }
    }
}

// MARK: - Private

private extension CommunityPostIntent {

    func loadDetail() {
        guard !postId.isEmpty else {
            modelAction?.displayDetailError(.invalidArgument)
            return
        }
        isDetailLoading = true
        generation += 1
        let currentGeneration = generation
        modelAction?.displayLoading()

        service.loadPostDetail(postId: postId) { [weak self] result in
            guard let self = self else { return }
            self.onMain {
                guard currentGeneration == self.generation else { return }
                self.isDetailLoading = false
                switch result {
                case let .success(detail):
                    self.modelAction?.updateDetail(detail)
                case let .failure(failure):
                    self.modelAction?.displayDetailError(failure)
                }
            }
        }
    }

    func loadReplies(rootId: String, page: Int) {
        guard inFlightReplyPages[rootId] == nil else { return }
        inFlightReplyPages[rootId] = page
        modelAction?.beginRepliesLoad(rootId: rootId)

        service.loadReplies(rootId: rootId,
                            page: page,
                            size: CommunityPostConstants.replyPageSize) { [weak self] result in
            guard let self = self else { return }
            self.onMain {
                self.inFlightReplyPages.removeValue(forKey: rootId)
                // 详情被替换（重试）后，旧回复响应不得写回
                guard self.modelState?.detail?.post.postId == self.postId else {
                    self.modelAction?.endRepliesLoad(rootId: rootId)
                    return
                }
                switch result {
                case let .success(replyPage):
                    self.modelAction?.applyReplyPage(replyPage)
                case let .failure(failure):
                    self.modelAction?.failRepliesLoad(rootId: rootId, failure: failure)
                }
            }
        }
    }

    /// 写操作失败：认证失效走既有会话失效流程，其余作为非阻塞错误提示
    func handleFailure(_ failure: CommunityFailure) {
        if failure == .unauthorized {
            AuthEnvironment.shared.handleSessionExpired()
        }
        modelAction?.setPresentationError(failure)
    }

    func onMain(_ action: @escaping () -> Void) {
        if Thread.isMainThread {
            action()
        } else {
            DispatchQueue.main.async(execute: action)
        }
    }
}
