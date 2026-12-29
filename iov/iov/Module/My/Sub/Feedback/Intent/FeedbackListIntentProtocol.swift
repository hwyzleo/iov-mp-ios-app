//
//  FeedbackListIntentProtocol.swift
//  iov
//
//  Created by CR IOS-APP-DSN-CR-046 on 2026/12/29.
//

import Foundation

protocol FeedbackListIntentProtocol: MviIntentProtocol {
    func close()
    func onRetry()
    func onRefresh()
    func onLoadMore()
    func onTapItem(_ feedbackNo: String)
    func onDismissBanner()
    /// 登录态 / 账号切换 / 会话失效：清空列表并丢弃旧上下文响应
    func onContextChanged()
}
