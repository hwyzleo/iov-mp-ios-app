//
//  MyOrderIntentProtocol.swift
//  iov
//
//  Created by hwyz_leo on 2024/9/1.
//

protocol MyOrderIntentProtocol : MviIntentProtocol {
    /// 点击「购车订单」进入购车订单列表
    func onTapVehicleOrder()
}
