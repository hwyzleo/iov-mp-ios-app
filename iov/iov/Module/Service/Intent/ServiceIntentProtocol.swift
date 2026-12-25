//
//  ServiceIntentProtocol.swift
//  iov
//
//  Created by hwyz_leo on 2024/9/1.
//

import Foundation

protocol ServiceIntentProtocol: MviIntentProtocol {
    /// 下拉刷新
    func onRefresh()
    /// 首屏错误 / 非阻塞错误重试
    func onRetry()
    /// 点击入口（登录门禁由视图层 `ServiceLoginCoordinator` 承担）
    func onTapItem(_ item: ServiceItemViewState)
    /// 关闭刷新失败非阻塞提示
    func onDismissPresentationError()
    /// 关闭占位 / 拒绝提示
    func onDismissToast()
    /// 登录态 / 账号等受控上下文变化：丢弃迟到响应并重新加载
    func onContextChanged()
}
