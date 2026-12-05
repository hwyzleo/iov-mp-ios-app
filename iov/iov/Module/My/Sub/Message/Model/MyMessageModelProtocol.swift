//
//  MyMessageModelProtocol.swift
//  iov
//
//  Created by hwyz_leo on 2024/9/1.
//  Updated by CR IOS-APP-DSN-CR-022 on 2026/12/05.
//

import Foundation

// MARK: - View State

protocol MyMessageModelStateProtocol {
    var contentState: MyMessageTypes.Model.ContentState { get }
    var chips: [MyMessageTypes.Model.CategoryChip] { get }
    var selectedCategoryCode: String? { get }
    var messages: [MessageItem] { get }
    var unreadTotal: Int64 { get }
    var hasMore: Bool { get }
    var nextCursor: String? { get }
    var isLoadingMore: Bool { get }
    var isMarkingAllRead: Bool { get }
    var bannerError: MessageError? { get }
    var toast: MyMessageTypes.Model.Toast? { get }
    var detailState: MyMessageTypes.Model.DetailState? { get }
    var detailMessageId: Int64? { get }
    var routerSubject: MyMessageRouter.Subjects { get }

    func isBusy(_ messageId: Int64) -> Bool
}

// MARK: - Intent Action

protocol MyMessageModelActionProtocol: MviModelActionProtocol {
    /// 分类列表（服务端顺序 + 分类自带未读数）
    func setCategories(_ categories: [MessageCategoryItem])
    /// 未读数（服务端唯一来源；不本地扣减）
    func setUnread(_ unread: MessageUnreadCount)
    /// 覆盖当前列表（重置游标）
    func setPage(_ page: MessagePage)
    /// 追加分页（按 messageId 去重）
    func appendPage(_ page: MessagePage)
    func setContentState(_ state: MyMessageTypes.Model.ContentState)
    func setLoadingMore(_ loading: Bool)
    func selectCategory(_ code: String?)
    func setBannerError(_ error: MessageError?)
    func clearBannerError()
    func showToast(_ toast: MyMessageTypes.Model.Toast?)
    func setBusy(_ busy: Bool, messageId: Int64)
    func setMarkingAllRead(_ busy: Bool)
    /// 打开详情（loading 占位并记录目标 messageId）
    func beginDetail(messageId: Int64)
    /// 应用详情结果（仅当目标一致时生效，丢弃迟到响应）
    func setDetail(_ state: MyMessageTypes.Model.DetailState, messageId: Int64)
    func closeDetail()
    /// 服务端已确认已读：更新列表/详情中的已读标记（未读数仍以服务端刷新为准）
    func applyRead(messageId: Int64)
    /// 删除成功后从列表移除
    func removeMessage(messageId: Int64)
}

// MARK: - Route

protocol MyMessageModelRouterProtocol: MviModelRouterProtocol {
    /// 未登录 / 会话失效：走登录引导
    func routeToLogin()
}
