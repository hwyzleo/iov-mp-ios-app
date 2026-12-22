//
//  MarketingRoute.swift
//  iov
//
//  Created by iov on 2026/6/3.
//

import SwiftUI

/// 订单详情初始视图（路由参数，替代 `parameters["orderDetailView"]` 无类型字符串）
///
/// 与 `MarketingTypes.Model.VehicleOrderDetailContentState` 的领域状态一一对应，
/// 但这是「路由入口」语义：不含 `.loading` / `.error`，只描述首次进入时展示哪个子视图。
enum VehicleOrderDetailInitialView: Hashable {
    case wishlist
    case order
    case earnestMoneyUnpaid
    case earnestMoneyPaid
    case downPaymentUnpaid
    case downPaymentPaid
    case arrangeProduction
    case allocationVehicle
    case prepareTransport
    case prepareDeliver
    case finalPaymentPaid
    case invoiced
    case delivered
    case invalid
}

extension VehicleOrderDetailInitialView {
    /// `OrderState` → 初始视图映射；`.WISHLIST` 返回 nil（心愿单走 `onTapWishlistDetail`，不经 `onTapOrderDetail`）。
    init?(orderState: OrderState) {
        switch orderState {
        case .WISHLIST:
            return nil
        case .EARNEST_MONEY_UNPAID:
            self = .earnestMoneyUnpaid
        case .EARNEST_MONEY_PAID:
            self = .earnestMoneyPaid
        case .DOWN_PAYMENT_UNPAID:
            self = .downPaymentUnpaid
        case .DOWN_PAYMENT_PAID:
            self = .downPaymentPaid
        case .ARRANGE_PRODUCTION:
            self = .arrangeProduction
        case .ALLOCATION_VEHICLE, .SHIPPING_APPLY:
            self = .allocationVehicle
        case .PREPARE_TRANSPORT, .TRANSPORTING:
            self = .prepareTransport
        case .PREPARE_DELIVER:
            self = .prepareDeliver
        case .FINAL_PAYMENT_PAID:
            self = .finalPaymentPaid
        case .INVOICED:
            self = .invoiced
        case .DELIVERED, .COMPLETED:
            self = .delivered
        case .CANCEL, .EXPIRED, .CLOSED:
            self = .invalid
        }
    }
}

/// 购车模块路由枚举
enum MarketingRoute: Hashable {
    case index
    case modelVariantSelection(saleModelCode: String)
    case modelConfig(saleModelCode: String)
    case orderDetail(orderNo: String, initialView: VehicleOrderDetailInitialView? = nil)
    case licenseArea
    case dealership
    case deliveryCenter
    case earnestMoneyPay
    case downPaymentPay
}
