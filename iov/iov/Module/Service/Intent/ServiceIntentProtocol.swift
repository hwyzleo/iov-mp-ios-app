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
    /// 能源组件手动刷新 / 重试（重读 TSP 状态快照与 nearby；STALE 按车辆最后位置查询）
    func onEnergyRefresh(componentId: String)
    /// 能源组件「去绑车」动作（401202 / 未绑定引导）
    func onEnergyBindVehicle()
    /// 能源组件地图点击（执行插件配置的 mapTarget）
    func onEnergyMapTap(componentId: String)
    /// 能源组件最近站点卡片点击（执行 stationTarget 并注入 stationId）
    func onEnergyStationTap(componentId: String)
    /// 能源组件「更多站点」点击（执行 moreTarget）
    func onEnergyMoreTap(componentId: String)
    /// 车辆关系 / 定位授权上下文变化：清空能源展示并重新判定
    func onEnergyContextChanged()
}
