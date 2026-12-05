//
//  MyMessageModel.swift
//  iov
//
//  Created by hwyz_leo on 2024/9/1.
//  Updated by CR IOS-APP-DSN-CR-022 on 2026/12/05.
//

import SwiftUI

final class MyMessageModel: ObservableObject, MyMessageModelStateProtocol {
    @Published private(set) var contentState: MyMessageTypes.Model.ContentState = .loading

    // MARK: 服务端事实
    @Published private(set) var categories: [MessageCategoryItem] = []
    @Published private(set) var messages: [MessageItem] = []
    @Published private(set) var unreadTotal: Int64 = 0
    /// 各分类未读数（服务端 `/unread-count`；分类接口自带的未读数只作首屏兜底）
    @Published private(set) var unreadByCategory: [String: Int64] = [:]

    // MARK: 分页
    @Published private(set) var selectedCategoryCode: String?
    @Published private(set) var hasMore: Bool = false
    private(set) var nextCursor: String?

    // MARK: 交互态
    @Published private(set) var isLoadingMore: Bool = false
    @Published private(set) var isMarkingAllRead: Bool = false
    @Published private(set) var busyMessageIds: Set<Int64> = []
    @Published private(set) var bannerError: MessageError?
    @Published private(set) var toast: MyMessageTypes.Model.Toast?

    // MARK: 详情
    @Published private(set) var detailState: MyMessageTypes.Model.DetailState?
    @Published private(set) var detailMessageId: Int64?

    let routerSubject = MyMessageRouter.Subjects()

    /// 分类导航：客户端「全部」入口 + 服务端分类（保持接口返回顺序，不本地重排）
    var chips: [MyMessageTypes.Model.CategoryChip] {
        let all = MyMessageTypes.Model.CategoryChip(code: nil, title: "", unreadCount: unreadTotal)
        let items = categories.map { category in
            MyMessageTypes.Model.CategoryChip(code: category.code,
                                              title: category.name,
                                              unreadCount: unreadByCategory[category.code] ?? category.unreadCount)
        }
        return [all] + items
    }

    func isBusy(_ messageId: Int64) -> Bool {
        busyMessageIds.contains(messageId)
    }
}

// MARK: - Action Protocol

extension MyMessageModel: MyMessageModelActionProtocol {

    func displayLoading() {
        contentState = .loading
    }

    func displayError(text: String) {
        contentState = .error(.other(code: "", message: text))
    }

    func setCategories(_ categories: [MessageCategoryItem]) {
        self.categories = categories.filter { $0.isValid }
        // 分类接口自带未读数：仅作 `/unread-count` 到达前的首屏兜底，
        // 一旦拿到服务端未读数快照就不再被分类响应覆盖。
        guard unreadByCategory.isEmpty else { return }
        var counts: [String: Int64] = [:]
        for category in self.categories {
            counts[category.code] = category.unreadCount
        }
        unreadByCategory = counts
        unreadTotal = counts.values.reduce(0, +)
    }

    func setUnread(_ unread: MessageUnreadCount) {
        unreadTotal = max(unread.total, 0)
        var counts: [String: Int64] = [:]
        for item in unread.categories where !item.code.isEmpty {
            counts[item.code] = max(item.count, 0)
        }
        unreadByCategory = counts
    }

    func setPage(_ page: MessagePage) {
        messages = page.items
        nextCursor = page.nextCursor
        hasMore = page.nextCursor != nil
    }

    func appendPage(_ page: MessagePage) {
        messages = MessagePresenter.merge(existing: messages, incoming: page.items)
        nextCursor = page.nextCursor
        hasMore = page.nextCursor != nil
    }

    func setContentState(_ state: MyMessageTypes.Model.ContentState) {
        contentState = state
    }

    func setLoadingMore(_ loading: Bool) {
        isLoadingMore = loading
    }

    func selectCategory(_ code: String?) {
        selectedCategoryCode = code
    }

    func setBannerError(_ error: MessageError?) {
        bannerError = error
    }

    func clearBannerError() {
        bannerError = nil
    }

    func showToast(_ toast: MyMessageTypes.Model.Toast?) {
        self.toast = toast
    }

    func setBusy(_ busy: Bool, messageId: Int64) {
        if busy {
            busyMessageIds.insert(messageId)
        } else {
            busyMessageIds.remove(messageId)
        }
    }

    func setMarkingAllRead(_ busy: Bool) {
        isMarkingAllRead = busy
    }

    func beginDetail(messageId: Int64) {
        detailMessageId = messageId
        detailState = .loading
    }

    func setDetail(_ state: MyMessageTypes.Model.DetailState, messageId: Int64) {
        guard detailMessageId == messageId else { return }
        detailState = state
        if case let .content(item) = state {
            // 详情返回服务端权威字段（含已读态）；同步回列表，避免两处口径不一致
            messages = messages.map { $0.messageId == item.messageId ? item : $0 }
        }
    }

    func closeDetail() {
        detailState = nil
        detailMessageId = nil
    }

    func applyRead(messageId: Int64) {
        messages = messages.map { item in
            item.messageId == messageId && !item.read ? item.withRead(true) : item
        }
        if case let .content(item)? = detailState, item.messageId == messageId, !item.read {
            detailState = .content(item.withRead(true))
        }
    }

    func removeMessage(messageId: Int64) {
        messages.removeAll { $0.messageId == messageId }
        if detailMessageId == messageId {
            closeDetail()
        }
    }
}

// MARK: - Route

extension MyMessageModel: MyMessageModelRouterProtocol {
    func closeScreen() {
        routerSubject.close.send()
    }

    func routeToLogin() {
        routerSubject.screen.send(.login)
    }
}
