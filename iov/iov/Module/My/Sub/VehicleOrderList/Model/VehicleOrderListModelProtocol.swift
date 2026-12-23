//
//  VehicleOrderListModelProtocol.swift
//  iov
//
//  Created by CR IOS-APP-DSN-CR-038 on 2026/12/23.
//

import Foundation

// MARK: - View State

protocol VehicleOrderListModelStateProtocol {
    var contentState: VehicleOrderListTypes.Model.ContentState { get }
    var items: [VehicleOrderListItemViewState] { get }
    var isLoading: Bool { get }
}

// MARK: - Intent Action

protocol VehicleOrderListModelActionProtocol: MviModelActionProtocol {
    func setItems(_ items: [VehicleOrderListItemViewState])
    func setContentState(_ state: VehicleOrderListTypes.Model.ContentState)
    func setLoading(_ loading: Bool)
}

// MARK: - Route

protocol VehicleOrderListModelRouterProtocol: MviModelRouterProtocol {
    func routeToOrderDetail(orderNo: String, initialView: VehicleOrderDetailInitialView)
}
