//
//  VehicleOrderListTypes.swift
//  iov
//
//  Created by CR IOS-APP-DSN-CR-038 on 2026/12/23.
//

import Foundation

enum VehicleOrderListTypes {
    enum Intent {}

    enum Model {
        enum ContentState: Equatable {
            case loading
            case content
            case error
        }
    }
}

/// 购车订单列表条目视图态（只读，数据只来自 VSO `getValidVehicleSaleOrderList`）
struct VehicleOrderListItemViewState: Identifiable, Equatable {
    let orderNo: String
    let orderState: OrderState
    let displayName: String
    var id: String { orderNo }

    /// `VehicleSaleOrder` → 视图态（未知状态按终态 `EXPIRED` 处理，不展示支付动作）
    static func map(_ order: VehicleSaleOrder) -> VehicleOrderListItemViewState {
        let name = [order.modelName, order.variantName, order.saleModelDesc]
            .compactMap { $0?.trimmingCharacters(in: .whitespacesAndNewlines) }
            .first { !$0.isEmpty } ?? ""
        return VehicleOrderListItemViewState(
            orderNo: order.orderNo,
            orderState: OrderState(rawValue: order.orderState) ?? .EXPIRED,
            displayName: name
        )
    }
}
