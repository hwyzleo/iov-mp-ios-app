//
//  CommunityActivityIntent.swift
//  iov
//
//  Created by CR IOS-APP-DSN-CR-027 on 2026/12/09.
//

import Foundation

final class CommunityActivityIntent: MviIntentProtocol {
    private weak var modelAction: CommunityActivityModelActionProtocol?
    private weak var modelRouter: CommunityActivityModelRouterProtocol?
    private weak var modelState: CommunityActivityModelStateProtocol?

    private let activityId: String
    private let exploreService: ExploreServiceProtocol
    private let communityService: CommunityServiceProtocol

    /// 页面代次：仅用于丢弃详情加载的迟到响应
    private var generation = 0
    private var isDetailLoading = false
    private var isLoadingMoreComments = false
    /// 评论分页代次：整体替换（重试）时作废旧的在途响应
    private var commentsGeneration = 0
    /// 在途的回复分页（rootId → page）
    private var inFlightReplyPages: [String: Int] = [:]

    init(model: CommunityActivityModelActionProtocol & CommunityActivityModelRouterProtocol & CommunityActivityModelStateProtocol,
         activityId: String,
         exploreService: ExploreServiceProtocol = RealExploreService(),
         communityService: CommunityServiceProtocol = RealCommunityService()) {
        self.modelAction = model
        self.modelRouter = model
        self.modelState = model
        self.activityId = activityId.trimmingCharacters(in: .whitespacesAndNewlines)
        self.exploreService = exploreService
        self.communityService = communityService
    }

    func viewOnAppear() {
        guard modelState?.detail == nil, !isDetailLoading else { return }
        loadDetail()
    }
}

extension CommunityActivityIntent: CommunityActivityIntentProtocol {

    func retry() {
        guard !isDetailLoading else { return }
        loadDetail()
    }

    func loadMoreComments() {
        guard let state = modelState, !isLoadingMoreComments, state.commentsHasMore else { return }
        loadComments(page: state.commentsPage + 1, replace: false)
    }

    func retryComments() {
        guard !isLoadingMoreComments else { return }
        loadComments(page: 0, replace: true)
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
        guard !trimmed.isEmpty, trimmed.count <= CommunityActivityConstants.maxCommentLength else {
            modelAction?.setPresentationError(.invalidArgument)
            return
        }
        guard !(modelState?.isSubmitting ?? false) else { return }
        guard !activityId.isEmpty else {
            modelAction?.setPresentationError(.invalidArgument)
            return
        }

        modelAction?.beginSubmit()
        communityService.createComment(bizType: CommunityActivityConstants.bizType,
                                       bizId: activityId,
                                       content: trimmed,
                                       parentId: parentId) { [weak self] result in
            guard let self = self else { return }
            self.onMain {
                switch result {
                case let .success(comment):
                    self.modelAction?.applyCreatedComment(comment, parentId: parentId)
                    // 活动评论先审后发：服务端只对 VISIBLE 计数，重拉计数而不是本地 +1
                    self.loadInteractionStat()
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
        communityService.deleteComment(commentId: commentId) { [weak self] result in
            guard let self = self else { return }
            self.onMain {
                switch result {
                case .success:
                    self.modelAction?.endDeleteComment(commentId: commentId, removed: true)
                    self.loadInteractionStat()
                case let .failure(failure):
                    self.modelAction?.endDeleteComment(commentId: commentId, removed: false)
                    self.handleFailure(failure)
                }
            }
        }
    }

    func toggleLike() {
        guard !activityId.isEmpty else {
            modelAction?.setPresentationError(.invalidArgument)
            return
        }
        guard !(modelState?.isLiking ?? false) else { return }
        guard modelState?.canLike ?? true else {
            modelAction?.setPresentationError(.forbidden)
            return
        }
        let liked = modelState?.displayedLiked ?? false
        modelAction?.beginLike()

        let completion: (Result<CommunityLikeResultViewState, CommunityFailure>) -> Void = { [weak self] result in
            guard let self = self else { return }
            self.onMain {
                self.modelAction?.endLike()
                switch result {
                case let .success(likeResult):
                    self.modelAction?.applyLikeResult(likeResult)
                case let .failure(failure):
                    self.handleFailure(failure)
                }
            }
        }

        if liked {
            communityService.unlike(targetType: CommunityActivityConstants.likeTargetType,
                                    targetId: activityId,
                                    completion: completion)
        } else {
            communityService.like(targetType: CommunityActivityConstants.likeTargetType,
                                  targetId: activityId,
                                  completion: completion)
        }
    }

    func dismissPresentationError() {
        modelAction?.setPresentationError(nil)
    }
}

// MARK: - Private

private extension CommunityActivityIntent {

    func loadDetail() {
        guard !activityId.isEmpty else {
            modelAction?.displayDetailError(.invalidArgument)
            return
        }
        isDetailLoading = true
        generation += 1
        let currentGeneration = generation
        modelAction?.displayLoading()

        exploreService.loadActivityDetail(activityId: activityId) { [weak self] result in
            guard let self = self else { return }
            self.onMain {
                guard currentGeneration == self.generation else { return }
                self.isDetailLoading = false
                switch result {
                case let .success(detail):
                    self.modelAction?.updateDetail(detail)
                    // 实时计数与点赞状态以 mkt-comm 为准；失败保留 CMS 详情口径
                    self.loadInteractionStat()
                    self.loadComments(page: 0, replace: true)
                case let .failure(failure):
                    self.modelAction?.displayDetailError(self.communityFailure(failure))
                }
            }
        }
    }

    /// 互动计数：失败静默保留 CMS 详情口径（不阻断页面、不伪造 0）
    func loadInteractionStat() {
        guard !activityId.isEmpty else { return }
        communityService.loadInteractionStat(bizType: CommunityActivityConstants.bizType,
                                             bizId: activityId) { [weak self] result in
            guard let self = self else { return }
            self.onMain {
                guard case let .success(stat) = result else { return }
                self.modelAction?.updateInteraction(stat)
            }
        }
    }

    func loadComments(page: Int, replace: Bool) {
        guard !activityId.isEmpty else { return }
        // 加载更多只允许一个在途请求；整体替换（首屏 / 重试）新请求优先，旧响应按代次丢弃
        if !replace && isLoadingMoreComments { return }
        isLoadingMoreComments = true
        commentsGeneration += 1
        let currentGeneration = commentsGeneration
        modelAction?.beginCommentsLoad(replacing: replace)

        communityService.loadComments(bizType: CommunityActivityConstants.bizType,
                                      bizId: activityId,
                                      page: page,
                                      size: CommunityActivityConstants.commentPageSize) { [weak self] result in
            guard let self = self else { return }
            self.onMain {
                guard currentGeneration == self.commentsGeneration else { return }
                self.isLoadingMoreComments = false
                switch result {
                case let .success(commentPage):
                    if replace {
                        self.modelAction?.replaceComments(commentPage)
                    } else {
                        self.modelAction?.appendComments(commentPage)
                    }
                case let .failure(failure):
                    self.modelAction?.failCommentsLoad(failure)
                }
            }
        }
    }

    func loadReplies(rootId: String, page: Int) {
        guard inFlightReplyPages[rootId] == nil else { return }
        inFlightReplyPages[rootId] = page
        modelAction?.beginRepliesLoad(rootId: rootId)

        communityService.loadReplies(rootId: rootId,
                                     page: page,
                                     size: CommunityActivityConstants.replyPageSize) { [weak self] result in
            guard let self = self else { return }
            self.onMain {
                self.inFlightReplyPages.removeValue(forKey: rootId)
                // 详情被替换（重试）后，旧回复响应不得写回
                guard self.modelState?.detail?.activityId == self.activityId else {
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

    /// 探索页失败语义 → 社区域失败语义（只做展示口径映射，不比较业务码）
    func communityFailure(_ failure: ExploreFailure) -> CommunityFailure {
        switch failure {
        case .network:
            return .network
        case .serviceUnavailable:
            return .serviceUnavailable
        case .contentUnavailable, .noContent:
            return .notFound
        case .unauthorized:
            return .unauthorized
        case .invalidResponse:
            return .invalidResponse
        case .invalidArgument:
            return .invalidArgument
        case .releaseChanged, .unsupportedSchemaVersion, .invalidTarget, .unknown:
            return .unknown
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
