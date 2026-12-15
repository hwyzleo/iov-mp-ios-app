//
//  MyFollowingIntent.swift
//  iov
//
//  Created by CR IOS-APP-DSN-CR-034 on 2026/12/12.
//

import Foundation

/// 「我的关注」Intent（IOS-APP-DSN-CR-034）。
///
/// 纪律：
/// - 只消费 mkt-comm 既有契约 `GET /user/{userId}/following`、`POST|DELETE /follow`，不本地伪造用户；
/// - 分页以服务端 `total/page/size` 为准，加载更多按 `page + 1` 追加并按 `userId` 去重；
/// - 取关成功后该项从列表移除（不整页重载），回关成功后只更新该行；
/// - 代次 + 上下文（当前 userId）校验，丢弃账号变化 / 重载后迟到的响应；
/// - 401 / 701304 / 701403 走既有会话失效流程。
final class MyFollowingIntent: MviIntentProtocol, MyFollowingIntentProtocol {

    private weak var modelAction: MyFollowingModelActionProtocol?
    private weak var modelRouter: MyFollowingModelRouterProtocol?
    private let state: MyFollowingModelStateProtocol

    private let service: CommunityServiceProtocol
    private let userIdProvider: () -> String?
    private let sessionExpiryHandler: () -> Void

    /// 首屏是否已成功发起过（`viewOnAppear` 可能被重复触发）
    private var didLoad = false
    /// 首屏在途
    private var isLoadingFirstPage = false
    /// 请求代次：每次整页重载都会作废在途的首屏与分页响应
    private var generation = 0

    init(model: MyFollowingModel,
         service: CommunityServiceProtocol = RealCommunityService(),
         userIdProvider: @escaping () -> String? = { UserManager.getUser()?.userId },
         sessionExpiryHandler: @escaping () -> Void = { AuthEnvironment.shared.handleSessionExpired() }) {
        self.modelAction = model
        self.modelRouter = model
        self.state = model
        self.service = service
        self.userIdProvider = userIdProvider
        self.sessionExpiryHandler = sessionExpiryHandler
    }

    // MARK: - 生命周期

    func viewOnAppear() {
        guard !didLoad else { return }
        didLoad = true
        loadFirstPage(showLoading: true)
    }

    func retry() {
        loadFirstPage(showLoading: true)
    }

    func onLoadMore() {
        guard state.hasMore, !state.isLoadingMore else { return }
        guard let userId = currentUserId() else {
            handleMissingUser()
            return
        }
        let nextPage = state.currentPage + 1
        let requestGeneration = generation
        modelAction?.setLoadingMore(true)
        service.loadFollowing(userId: userId, page: nextPage, size: MyFollowingTypes.Paging.pageSize) { [weak self] result in
            guard let self = self,
                  requestGeneration == self.generation,
                  self.currentUserId() == userId else { return }
            self.modelAction?.setLoadingMore(false)
            switch result {
            case let .success(page):
                self.modelAction?.appendItems(page.items)
                self.modelAction?.setPaging(page: page.page, hasMore: page.hasMore)
            case let .failure(failure):
                if failure == .unauthorized {
                    self.sessionExpiryHandler()
                }
                self.modelAction?.setBannerError(failure)
            }
        }
    }

    func onTapUser(_ userId: String) {
        let trimmed = userId.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        modelRouter?.routeToUserProfile(userId: trimmed)
    }

    func onTapUnfollow(_ userId: String) {
        guard let target = normalized(userId), target != state.operatingUserId else { return }
        modelAction?.setOperatingUser(target)
        service.unfollow(targetUserId: target) { [weak self] result in
            guard let self = self else { return }
            self.modelAction?.setOperatingUser(nil)
            switch result {
            case .success:
                // 「我的关注」取关后不再属于本列表：直接移除该项
                self.modelAction?.removeItem(userId: target)
                self.modelAction?.clearBannerError()
            case let .failure(failure):
                if failure == .unauthorized {
                    self.sessionExpiryHandler()
                }
                self.modelAction?.setBannerError(failure)
            }
        }
    }

    func onTapFollow(_ userId: String) {
        guard let target = normalized(userId), target != state.operatingUserId else { return }
        modelAction?.setOperatingUser(target)
        service.follow(targetUserId: target) { [weak self] result in
            guard let self = self else { return }
            self.modelAction?.setOperatingUser(nil)
            switch result {
            case let .success(view):
                if let item = self.state.items.first(where: { $0.userId == target }) {
                    self.modelAction?.replaceItem(CommunityUserRefViewState(userId: item.userId,
                                                                           nickname: item.nickname,
                                                                           avatarURL: item.avatarURL,
                                                                           followed: view.followed))
                }
                self.modelAction?.clearBannerError()
            case let .failure(failure):
                if failure == .unauthorized {
                    self.sessionExpiryHandler()
                }
                self.modelAction?.setBannerError(failure)
            }
        }
    }

    func onDismissBanner() {
        modelAction?.clearBannerError()
    }

    // MARK: - 私有流程

    private func loadFirstPage(showLoading: Bool) {
        guard !isLoadingFirstPage else { return }
        guard let userId = currentUserId() else {
            handleMissingUser()
            return
        }
        isLoadingFirstPage = true
        // 整页重载作废在途响应（重试时旧分页不得再追加）
        generation += 1
        let requestGeneration = generation
        modelAction?.setLoadingMore(false)
        modelAction?.setOperatingUser(nil)
        if showLoading {
            modelAction?.displayLoading()
        } else {
            modelAction?.clearBannerError()
        }
        service.loadFollowing(userId: userId, page: 0, size: MyFollowingTypes.Paging.pageSize) { [weak self] result in
            guard let self = self,
                  requestGeneration == self.generation,
                  self.currentUserId() == userId else { return }
            self.isLoadingFirstPage = false
            switch result {
            case let .success(page):
                self.modelAction?.setItems(page.items)
                self.modelAction?.setPaging(page: page.page, hasMore: page.hasMore)
                self.modelAction?.clearBannerError()
                self.modelAction?.setContentState(.content)
            case let .failure(failure):
                if failure == .unauthorized {
                    self.sessionExpiryHandler()
                    self.modelAction?.setContentState(.error(failure))
                    return
                }
                if showLoading || self.state.items.isEmpty {
                    self.modelAction?.setContentState(.error(failure))
                } else {
                    self.modelAction?.setBannerError(failure)
                }
            }
        }
    }

    /// 当前登录用户标识（去空白；缺失表示会话 / 资料不可用）
    private func currentUserId() -> String? {
        guard let raw = userIdProvider() else { return nil }
        return normalized(raw)
    }

    private func normalized(_ value: String) -> String? {
        let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }

    /// 无 userId：本地拦截、零请求，按未登录处理（不伪造空列表）
    private func handleMissingUser() {
        modelAction?.setItems([])
        modelAction?.setPaging(page: 0, hasMore: false)
        modelAction?.setLoadingMore(false)
        modelAction?.setContentState(.error(.unauthorized))
        sessionExpiryHandler()
    }
}
