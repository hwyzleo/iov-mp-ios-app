//
//  ServiceModelProtocol.swift
//  iov
//
//  Created by hwyz_leo on 2024/9/1.
//

import SwiftUI

// MARK: - View State

protocol ServiceModelStateProtocol: AnyObject {
    var contentState: ServiceTypes.Model.ContentState { get }
    var page: ServicePageViewState? { get }
    var isRefreshing: Bool { get }
    var presentationError: ServiceFailure? { get }
    var toastMessageKey: String? { get }
    var lastUpdatedAt: Date? { get }
}

// MARK: - Intent Action

protocol ServiceModelActionProtocol: MviModelActionProtocol {
    /// 首屏加载中
    func displayLoading()
    /// 首屏错误（可重试）
    func displayBlockingError(_ failure: ServiceFailure)
    /// 应用页面内容（可携带兜底失败作为非阻塞提示）
    func applyPage(_ page: ServicePageViewState, failure: ServiceFailure?)
    /// HTTP 304 命中同版本缓存：保留当前内容
    func applyNotModified()
    /// 已有内容时刷新失败：保留内容 + 非阻塞提示
    func applyRefreshFailure(_ failure: ServiceFailure)
    /// 上下文切换（登录态 / 账号变化）：清空旧内容
    func clearContentForContextChange()
    func setRefreshing(_ refreshing: Bool)
    func clearPresentationError()
    func showToast(messageKey: String)
    func dismissToast()
}

// MARK: - Route

protocol ServiceModelRouterProtocol: MviModelRouterProtocol {
    func routeToWeb(_ url: URL)
    func routeToNative(_ destination: ServiceNativeDestination)
}
