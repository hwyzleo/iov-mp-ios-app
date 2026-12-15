//
//  CommunityUserProfileIntent.swift
//  iov
//
//  Created by CR IOS-APP-DSN-CR-034 on 2026/12/12.
//

import Foundation

/// 他人主页 Intent（IOS-APP-DSN-CR-034 §42.5）。
///
/// 纪律：
/// - 只消费 mkt-comm 既有契约（profile / user posts / follow / unfollow），不本地伪造资料或计数；
/// - 关注 / 取关的 `followed` 与 `followerCount` 一律以服务端返回为准，不推算；
/// - 主页不可见（104002 / 104018）是业务事实，展示「不可见」态而非页面级错误；
/// - 代次 + userId 上下文校验，丢弃整页重载后迟到的响应；
/// - 401 / 701304 / 701403 走既有会话失效流程。
final class CommunityUserProfileIntent: MviIntentProtocol, CommunityUserProfileIntentProtocol {

    private weak var modelAction: CommunityUserProfileModelActionProtocol?
    private weak var modelRouter: CommunityUserProfileModelRouterProtocol?
    private let state: CommunityUserProfileModelStateProtocol

    private let service: CommunityServiceProtocol
    private let sessionExpiryHandler: () -> Void
    /// 目标用户标识（路由入参，去空白后固定；空表示非法入口）
    private let userId: String

    /// 首屏是否已成功发起过（`viewOnAppear` 可能被重复触发）
    private var didLoad = false
    /// 首屏 / 重试在途
    private var isLoadingFirstPage = false
    /// 请求代次：整页重载会作废在途的首屏与分页响应
    private var generation = 0
    /// 关注 / 取关在途（防重复触发）
    private var isUpdatingFollow = false

    init(model: CommunityUserProfileModel,
         userId: String,
         service: CommunityServiceProtocol = RealCommunityService(),
         sessionExpiryHandler: @escaping () -> Void = { AuthEnvironment.shared.handleSessionExpired() }) {
        self.modelAction = model
        self.modelRouter = model
        self.state = model
        self.userId = userId.trimmingCharacters(in: .whitespacesAndNewlines)
        self.service = service
        self.sessionExpiryHandler = sessionExpiryHandler
    }

    // MARK: - 生命周期

    func viewOnAppear() {
        guard !didLoad else { return }
        didLoad = true
        loadFirstScreen()
    }

    func retry() {
        loadFirstScreen()
    }

    func onLoadMore() {
        guard state.hasMorePosts, !state.isLoadingMore else { return }
        let nextPage = state.currentPage + 1
        let requestGeneration = generation
        modelAction?.setLoadingMore(true)
        service.loadUserPosts(userId: userId, page: nextPage, size: CommunityUserProfileTypes.Paging.pageSize) { [weak self] result in
            guard let self = self, requestGeneration == self.generation else { return }
            self.modelAction?.setLoadingMore(false)
            switch result {
            case let .success(page):
                self.modelAction?.appendItems(page.items)
                self.modelAction?.setPaging(page: page.page, hasMore: page.hasMore)
            case let .failure(failure):
                if failure == .unauthorized {
                    self.sessionExpiryHandler()
                }
                // 已有内容：非阻塞提示，保留列表
                self.modelAction?.setBannerError(failure)
            }
        }
    }

    func onTapPost(_ postId: String) {
        let trimmed = postId.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        modelRouter?.routeToPost(postId: trimmed)
    }

    func onDismissBanner() {
        modelAction?.clearBannerError()
    }

    // MARK: - 关注 / 取关

    func follow() {
        updateFollow(follow: true)
    }

    func unfollow() {
        updateFollow(follow: false)
    }

    private func updateFollow(follow: Bool) {
        guard let profile = state.profile, profile.showsFollowButton else { return }
        guard !isUpdatingFollow else { return }
        // 与当前状态一致的重复动作直接忽略（幂等语义由服务端承担，客户端不发无意义请求）
        guard profile.followed != follow else { return }
        isUpdatingFollow = true
        let requestGeneration = generation
        modelAction?.beginFollowUpdate()
        let finish: (Result<CommunityFollowResultViewState, CommunityFailure>) -> Void = { [weak self] result in
            guard let self = self else { return }
            self.isUpdatingFollow = false
            guard requestGeneration == self.generation else { return }
            self.modelAction?.endFollowUpdate()
            switch result {
            case let .success(view):
                self.modelAction?.applyFollowResult(followed: view.followed,
                                                    followerCount: view.followerCount)
                self.modelAction?.clearBannerError()
            case let .failure(failure):
                if failure == .unauthorized {
                    self.sessionExpiryHandler()
                }
                self.modelAction?.setBannerError(failure)
            }
        }
        if follow {
            service.follow(targetUserId: profile.userId, completion: finish)
        } else {
            service.unfollow(targetUserId: profile.userId, completion: finish)
        }
    }

    // MARK: - 私有流程

    /// 首页：主页头部 + 帖子首页并发；两段都到齐后再落内容态
    private func loadFirstScreen() {
        guard !isLoadingFirstPage else { return }
        guard !userId.isEmpty else {
            // 非法入口：本地拦截、零请求
            modelAction?.displayError(.invalidArgument)
            return
        }
        isLoadingFirstPage = true
        generation += 1
        let requestGeneration = generation
        modelAction?.setLoadingMore(false)
        modelAction?.clearBannerError()
        modelAction?.displayLoading()

        var remaining = 2
        var profileResult: Result<CommunityUserProfileViewState, CommunityFailure>?
        var postsResult: Result<CommunityUserPostsViewState, CommunityFailure>?

        let finishOnce: () -> Void = { [weak self] in
            guard let self = self else { return }
            remaining -= 1
            guard remaining == 0 else { return }
            self.isLoadingFirstPage = false
            guard requestGeneration == self.generation else { return }
            self.apply(profile: profileResult, posts: postsResult)
        }

        service.profile(userId: userId) { result in
            profileResult = result
            finishOnce()
        }
        service.loadUserPosts(userId: userId,
                              page: 0,
                              size: CommunityUserProfileTypes.Paging.pageSize) { result in
            postsResult = result
            finishOnce()
        }
    }

    private func apply(profile profileResult: Result<CommunityUserProfileViewState, CommunityFailure>?,
                       posts postsResult: Result<CommunityUserPostsViewState, CommunityFailure>?) {
        guard let profileResult = profileResult else {
            modelAction?.displayError(.invalidResponse)
            return
        }
        switch profileResult {
        case let .failure(failure):
            if failure == .unauthorized {
                sessionExpiryHandler()
            }
            modelAction?.displayError(failure)
        case let .success(profile):
            guard profile.profileVisible else {
                // 后端拒绝可见：只展示「主页不可见」态，不渲染已返回的帖子（不伪造内容）
                modelAction?.displayInvisible()
                return
            }
            modelAction?.applyProfile(profile)
            switch postsResult {
            case let .success(page):
                modelAction?.setItems(page.items)
                modelAction?.setPaging(page: page.page, hasMore: page.hasMore)
                modelAction?.clearBannerError()
                modelAction?.setContentState(.content)
            case let .failure(failure):
                if failure == .unauthorized {
                    sessionExpiryHandler()
                }
                // 帖子失败不影响主页头部：内容态 + 非阻塞错误条
                modelAction?.setItems([])
                modelAction?.setPaging(page: 0, hasMore: false)
                modelAction?.setBannerError(failure)
                modelAction?.setContentState(.content)
            case .none:
                modelAction?.setItems([])
                modelAction?.setPaging(page: 0, hasMore: false)
                modelAction?.setContentState(.content)
            }
        }
    }
}
