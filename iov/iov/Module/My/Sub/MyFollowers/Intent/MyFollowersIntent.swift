//
//  MyFollowersIntent.swift
//  iov
//
//  Created by CR IOS-APP-DSN-CR-034 on 2026/12/12.
//

import Foundation

/// 「我的粉丝」Intent（IOS-APP-DSN-CR-034）。
///
/// 纪律：
/// - 只消费 mkt-comm 既有契约 `GET /user/{userId}/followers`、`POST|DELETE /follow`，不本地伪造用户；
/// - 分页以服务端 `total/page/size` 为准，加载更多按 `page + 1` 追加并按 `userId` 去重；
/// - 回关 / 取关只局部更新该行（不从列表移除，粉丝关系未变）；
/// - 代次 + 上下文（当前 userId）校验，丢弃账号变化 / 重载后迟到的响应；
/// - 401 / 701304 / 701403 走既有会话失效流程。
final class MyFollowersIntent: MviIntentProtocol, MyFollowersIntentProtocol {

    private weak var modelAction: MyFollowersModelActionProtocol?
    private weak var modelRouter: MyFollowersModelRouterProtocol?
    private let state: MyFollowersModelStateProtocol

    private let service: CommunityServiceProtocol
    private let userIdProvider: () -> String?
    private let sessionExpiryHandler: () -> Void

    /// 首屏是否已成功发起过（`viewOnAppear` 可能被重复触发）
    private var didLoad = false
    /// 首屏在途
    private var isLoadingFirstPage = false
    /// 请求代次：每次整页重载都会作废在途的首屏与分页响应
    private var generation = 0

    init(model: MyFollowersModel,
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
        service.loadFollowers(userId: userId, page: nextPage, size: MyFollowersTypes.Paging.pageSize) { [weak self] result in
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

    func onTapFollow(_ userId: String) {
        updateFollow(userId, follow: true)
    }

    func onTapUnfollow(_ userId: String) {
        updateFollow(userId, follow: false)
    }

    func onDismissBanner() {
        modelAction?.clearBannerError()
    }

    // MARK: - 私有流程

    /// 回关 / 取关：成功后只回写该行 `followed`（粉丝关系本身不变，行保留）
    private func updateFollow(_ userId: String, follow: Bool) {
        guard let target = normalized(userId), target != state.operatingUserId else { return }
        modelAction?.setOperatingUser(target)
        let finish: (Result<CommunityFollowResultViewState, CommunityFailure>) -> Void = { [weak self] result in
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
        if follow {
            service.follow(targetUserId: target, completion: finish)
        } else {
            service.unfollow(targetUserId: target, completion: finish)
        }
    }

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
        service.loadFollowers(userId: userId, page: 0, size: MyFollowersTypes.Paging.pageSize) { [weak self] result in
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
