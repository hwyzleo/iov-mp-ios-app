//
//  MyMessageIntent.swift
//  iov
//
//  Created by hwyz_leo on 2024/9/1.
//  Updated by CR IOS-APP-DSN-CR-022 on 2026/12/05.
//

import SwiftUI
import UIKit

/// 消息中心 Intent（IOS-APP-DSN-CR-022 §30.4）。
///
/// 纪律：
/// - 未登录零请求，直接登录引导；
/// - 列表顺序、未读数、已读态全部以服务端为准，不本地伪造 / 不本地扣减；
/// - 分类切换重置游标；加载更多只按 `nextCursor` 追加并去重；
/// - 失败统一经 `MessageError` 分类，页面不比较错误码字符串。
final class MyMessageIntent: MviIntentProtocol, MyMessageIntentProtocol {

    private weak var modelAction: MyMessageModelActionProtocol?
    private weak var modelRouter: MyMessageModelRouterProtocol?
    private let state: MyMessageModelStateProtocol

    private let service: MessageServiceProtocol
    private let loginGate: LoginGateProviding
    /// deepLink 实际跳转入口（测试注入，避免依赖真实 UIApplication）
    private let openURL: (URL) -> Void
    /// 消息动作成功后同步刷新「我的」页摘要（生产走共享加载器，测试可注入空实现）
    private let refreshMessageSummary: () -> Void

    /// 已成功完成首屏加载（登录后才置位；登录取消后再次进入仍会加载）
    private var didLoad = false
    /// 首屏加载在途（防止重复点重试造成并发首屏）
    private var isLoadingInitial = false
    /// 分页请求代次：分类切换 / 重载会作废在途响应
    private var pageGeneration = 0
    /// 已发起登录门禁（避免取消登录返回后 onAppear 反复弹登录 / 并发 401 重复压栈）
    private var didRouteToLogin = false

    init(model: MyMessageModel,
         service: MessageServiceProtocol = RealMessageService(),
         loginGate: LoginGateProviding = MessageLoginGate.provider,
         openURL: @escaping (URL) -> Void = { UIApplication.shared.open($0) },
         refreshMessageSummary: @escaping () -> Void = { _ = MessageSummaryLoader.shared.refresh() }) {
        self.modelAction = model
        self.modelRouter = model
        self.state = model
        self.service = service
        self.loginGate = loginGate
        self.openURL = openURL
        self.refreshMessageSummary = refreshMessageSummary
    }

    // MARK: - 生命周期

    func viewOnAppear() {
        guard loginGate.isLoggedIn else {
            // 未登录：零请求，首次自动进登录门禁；取消返回后展示登录引导，不重复弹登录
            if !didLoad {
                modelAction?.displayLoading()
            }
            modelAction?.setContentState(.loginRequired)
            routeToLoginOnce()
            return
        }
        didRouteToLogin = false
        guard !didLoad else { return }
        didLoad = true
        loadInitial()
    }

    func onRequireLogin() {
        guard !loginGate.isLoggedIn else {
            didRouteToLogin = false
            didLoad = false
            viewOnAppear()
            return
        }
        // 用户主动点击：允许再次进入登录页
        modelRouter?.routeToLogin()
    }

    /// 离开消息中心（返回「我的」页）：补拉一次摘要，覆盖其它端已读/删除/新消息等变化
    func viewOnDisappear() {
        guard loginGate.isLoggedIn else { return }
        refreshMessageSummary()
    }

    func onRetry() {
        guard loginGate.isLoggedIn else {
            modelAction?.setContentState(.loginRequired)
            routeToLoginOnce()
            return
        }
        loadInitial()
    }

    func onRefresh() {
        guard loginGate.isLoggedIn else {
            modelAction?.setContentState(.loginRequired)
            return
        }
        loadCategories()
        loadUnread()
        loadFirstPage(showLoading: false)
    }

    // MARK: - 分类 / 列表

    func onSelectCategory(_ code: String?) {
        let trimmed = code?.trimmingCharacters(in: .whitespacesAndNewlines)
        let target = (trimmed?.isEmpty ?? true) ? nil : trimmed
        guard state.selectedCategoryCode != target else { return }

        // 作废在途分页 / 首屏响应，避免旧分类数据串入新分类
        pageGeneration += 1
        modelAction?.selectCategory(target)
        modelAction?.setPage(MessagePage(items: [], nextCursor: nil))
        modelAction?.setLoadingMore(false)
        modelAction?.clearBannerError()
        loadFirstPage(showLoading: true)
    }

    func onLoadMore() {
        guard state.hasMore, !state.isLoadingMore, let cursor = state.nextCursor else { return }
        let generation = pageGeneration
        let category = state.selectedCategoryCode
        modelAction?.setLoadingMore(true)
        service.page(cursor: cursor,
                     pageSize: MessagePaging.defaultPageSize,
                     categoryCode: category) { [weak self] result in
            guard let self = self, generation == self.pageGeneration else { return }
            self.modelAction?.setLoadingMore(false)
            switch result {
            case let .success(page):
                self.modelAction?.appendPage(page)
            case let .failure(failure):
                if failure.requiresLogin {
                    self.handleUnauthorized()
                    return
                }
                self.modelAction?.setBannerError(failure)
                if failure.isInvalidCursor {
                    // 游标已失效：丢弃游标，从第一页重载一次（不本地猜测顺序）
                    self.loadFirstPage(showLoading: false)
                }
            }
        }
    }

    // MARK: - 详情

    func onOpenDetail(messageId: Int64) {
        guard messageId > 0 else { return }
        modelAction?.beginDetail(messageId: messageId)
        loadDetail(messageId: messageId)
    }

    func onCloseDetail() {
        modelAction?.closeDetail()
    }

    func onRetryDetail() {
        guard let messageId = state.detailMessageId else { return }
        modelAction?.setDetail(.loading, messageId: messageId)
        loadDetail(messageId: messageId)
    }

    // MARK: - 已读 / 删除

    func onMarkRead(messageId: Int64) {
        guard messageId > 0, !state.isBusy(messageId) else { return }
        modelAction?.setBusy(true, messageId: messageId)
        service.markRead(messageId: messageId) { [weak self] result in
            guard let self = self else { return }
            self.modelAction?.setBusy(false, messageId: messageId)
            switch result {
            case .success:
                self.modelAction?.applyRead(messageId: messageId)
                self.modelAction?.showToast(.read)
                // 未读数以服务端刷新为准（不本地扣减）
                self.loadUnread()
                self.refreshMessageSummary()
            case let .failure(failure):
                self.handleActionFailure(failure)
            }
        }
    }

    func onMarkAllRead() {
        guard !state.isMarkingAllRead else { return }
        let category = state.selectedCategoryCode
        modelAction?.setMarkingAllRead(true)
        service.markAllRead(categoryCode: category) { [weak self] result in
            guard let self = self else { return }
            self.modelAction?.setMarkingAllRead(false)
            switch result {
            case let .success(count):
                self.modelAction?.showToast(.readAll(count))
                // 已读态与未读数都回到服务端事实
                self.loadFirstPage(showLoading: false)
                self.loadUnread()
                self.refreshMessageSummary()
            case let .failure(failure):
                self.handleActionFailure(failure)
            }
        }
    }

    func onDelete(messageId: Int64) {
        guard messageId > 0, !state.isBusy(messageId) else { return }
        modelAction?.setBusy(true, messageId: messageId)
        service.delete(messageId: messageId) { [weak self] result in
            guard let self = self else { return }
            self.modelAction?.setBusy(false, messageId: messageId)
            switch result {
            case .success:
                self.modelAction?.removeMessage(messageId: messageId)
                self.modelAction?.showToast(.deleted)
                self.loadUnread()
                self.refreshMessageSummary()
            case let .failure(failure):
                self.handleActionFailure(failure)
            }
        }
    }

    // MARK: - deepLink / 提示

    func onOpenDeepLink(_ raw: String?) {
        // 白名单外 / 空值静默不跳转，不崩溃
        guard let url = MessageDeepLinkResolver.resolve(raw) else { return }
        if url.scheme?.lowercased() == AppDeepLinkRouter.scheme {
            // iovapp:// 走统一深链路由（未登记 routeCode 静默忽略）
            if case let .success(route) = AppDeepLinkRouter.production.resolve(url) {
                AppRouter.shared.push(route)
            }
            return
        }
        // https:// 交系统打开
        openURL(url)
    }

    func onDismissToast() {
        modelAction?.showToast(nil)
    }

    func onDismissBanner() {
        modelAction?.clearBannerError()
    }

    // MARK: - 私有流程

    private func loadInitial() {
        guard !isLoadingInitial else { return }
        isLoadingInitial = true
        modelAction?.clearBannerError()
        modelAction?.setContentState(.loading)
        loadCategories()
        loadUnread()
        loadFirstPage(showLoading: true)
    }

    private func loadCategories() {
        service.categories { [weak self] result in
            guard let self = self else { return }
            switch result {
            case let .success(list):
                self.modelAction?.setCategories(list)
            case let .failure(failure):
                if failure.requiresLogin {
                    self.handleUnauthorized()
                    return
                }
                // 分类失败不阻塞列表：保留已有分类，非阻塞提示
                self.modelAction?.setBannerError(failure)
            }
        }
    }

    private func loadUnread() {
        service.unreadCount { [weak self] result in
            guard let self = self else { return }
            switch result {
            case let .success(unread):
                self.modelAction?.setUnread(unread)
            case let .failure(failure):
                if failure.requiresLogin {
                    self.handleUnauthorized()
                    return
                }
                self.modelAction?.setBannerError(failure)
            }
        }
    }

    private func loadFirstPage(showLoading: Bool) {
        // 每次重载都推进代次：只允许最新一次请求写回（分类切换会作废旧响应）
        pageGeneration += 1
        let generation = pageGeneration
        if showLoading {
            modelAction?.setContentState(.loading)
        }
        service.page(cursor: nil,
                     pageSize: MessagePaging.defaultPageSize,
                     categoryCode: state.selectedCategoryCode) { [weak self] result in
            guard let self = self else { return }
            self.isLoadingInitial = false
            guard generation == self.pageGeneration else { return }
            switch result {
            case let .success(page):
                self.modelAction?.setPage(page)
                self.modelAction?.setContentState(.content)
            case let .failure(failure):
                if failure.requiresLogin {
                    self.handleUnauthorized()
                    return
                }
                if self.state.messages.isEmpty {
                    self.modelAction?.setContentState(.error(failure))
                } else {
                    self.modelAction?.setBannerError(failure)
                }
            }
        }
    }

    private func loadDetail(messageId: Int64) {
        service.detail(messageId: messageId) { [weak self] result in
            guard let self = self else { return }
            switch result {
            case let .success(item):
                self.modelAction?.setDetail(.content(item), messageId: messageId)
            case let .failure(failure):
                if failure.requiresLogin {
                    self.handleUnauthorized()
                    return
                }
                self.modelAction?.setDetail(.error(failure), messageId: messageId)
            }
        }
    }

    /// 401 / 会话失效：走既有登录引导；已有内容时不清空列表
    private func handleUnauthorized() {
        if state.messages.isEmpty {
            modelAction?.setContentState(.loginRequired)
        }
        modelAction?.setLoadingMore(false)
        routeToLoginOnce()
    }

    /// 登录门禁只压栈一次（并发 401 或多个请求同时失败时不得重复弹登录）
    private func routeToLoginOnce() {
        guard !didRouteToLogin else { return }
        didRouteToLogin = true
        modelRouter?.routeToLogin()
    }

    /// 已读 / 全部已读 / 删除的失败面
    private func handleActionFailure(_ failure: MessageError) {
        if failure.requiresLogin {
            handleUnauthorized()
            return
        }
        modelAction?.setBannerError(failure)
        // 记录已不存在（被其它端删除）：刷新列表与未读数，避免停在旧状态
        if case .notFound = failure {
            loadFirstPage(showLoading: false)
            loadUnread()
        }
    }
}
