//
//  MyMessageIntentProtocol.swift
//  iov
//
//  Created by hwyz_leo on 2024/9/1.
//  Updated by CR IOS-APP-DSN-CR-022 on 2026/12/05.
//

import Foundation

protocol MyMessageIntentProtocol: MviIntentProtocol {
    /// 首屏 / 重试
    func onRetry()
    /// 离开页面（返回「我的」页时刷新摘要）
    func viewOnDisappear()
    /// 未登录态下主动登录（登录门禁）
    func onRequireLogin()
    /// 下拉刷新（保留当前分类）
    func onRefresh()
    /// 分类切换（重置游标）
    func onSelectCategory(_ code: String?)
    /// 加载更多（按 nextCursor 追加）
    func onLoadMore()
    /// 打开详情（`GET /{id}`，默认不自动标记已读）
    func onOpenDetail(messageId: Int64)
    func onCloseDetail()
    func onRetryDetail()
    /// 单条已读（幂等）
    func onMarkRead(messageId: Int64)
    /// 全部已读（可带当前分类）
    func onMarkAllRead()
    /// 逻辑删除
    func onDelete(messageId: Int64)
    /// deepLink 白名单跳转
    func onOpenDeepLink(_ raw: String?)
    func onDismissToast()
    func onDismissBanner()
}
