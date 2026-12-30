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
    /// 能源组件状态（按 componentId 隔离；字典本身 @Published 触发刷新）
    var energyStates: [String: ServiceEnergyState] { get }
    func energyState(for componentId: String) -> ServiceEnergyState?
    /// 售后服务组件状态（按 componentId 隔离）
    var afterSalesStates: [String: ServiceAfterSalesState] { get }
    func afterSalesState(for componentId: String) -> ServiceAfterSalesState?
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
    /// 写入 / 移除单个能源组件状态（传 nil 移除）
    func setEnergyState(_ state: ServiceEnergyState?, for componentId: String)
    func clearEnergyStates()
    /// 保留当前页面仍存在的能源组件状态，移除已下线组件
    func retainEnergyStates(keeping ids: Set<String>)
    /// 写入 / 移除单个售后服务组件状态（传 nil 移除）
    func setAfterSalesState(_ state: ServiceAfterSalesState?, for componentId: String)
    func clearAfterSalesStates()
    /// 保留当前页面仍存在的售后服务组件状态，移除已下线组件
    func retainAfterSalesStates(keeping ids: Set<String>)
}

// MARK: - Route

protocol ServiceModelRouterProtocol: MviModelRouterProtocol {
    func routeToWeb(_ url: URL)
    func routeToNative(_ destination: ServiceNativeDestination)
    /// 401202 / 未绑定：引导至车辆页 / 绑车入口
    func routeToVehicleBinding()
}
