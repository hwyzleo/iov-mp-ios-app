//
//  VehicleOrderListIntentProtocol.swift
//  iov
//
//  Created by CR IOS-APP-DSN-CR-038 on 2026/12/23.
//

protocol VehicleOrderListIntentProtocol: MviIntentProtocol {
    /// 首屏失败重试
    func onRetry()
    /// 点击订单行进入订单详情续办
    func onTapOrder(_ item: VehicleOrderListItemViewState)
}
