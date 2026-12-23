//
//  MyOrderModelProtocol.swift
//  iov
//
//  Created by hwyz_leo on 2024/9/1.
//

import Foundation

// MARK: - View State

protocol MyOrderModelStateProtocol {
    var contentState: MyOrderTypes.Model.ContentState { get }
}

// MARK: - Intent Action

protocol MyOrderModelActionProtocol: MviModelActionProtocol {
}

// MARK: - Route

protocol MyOrderModelRouterProtocol: MviModelRouterProtocol {
    /// 进入购车订单列表
    func routeToVehicleOrderList()
}
