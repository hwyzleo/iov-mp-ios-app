//
//  VehicleIndexIntent.swift
//  iov
//
//  Created by hwyz_leo on 2024/10/6.
//

import Foundation

protocol MarketingIndexIntentProtocol : MviIntentProtocol {
    /// 点击车型配置
    func onTapModelConfig()
    /// 点击订购按钮（心愿单 → 下单页；其他 → 购车页面）
    func onTapOrder()
    /// 点击「订购新车」（回到购车页面：车型展示 + 立即订购）
    func onTapBuyNewVehicle()
    /// 点击心愿单详情
    func onTapWishlistDetail()
    /// 点击订单详情
    func onTapOrderDetail(orderState: OrderState)
    /// 点击订单支付
    func onTapPayOrder(orderPaymentPhase: Int, paymentAmount: Decimal, paymentChannel: String)
    /// 点击重新发起支付（订单已失效，OTD-VSO-DSN-CR-005）
    func onTapReopenPayment()
    /// 点击取消订单
    func onTapCancelOrder()
    /// 点击意向金转定金
    func onTapEarnestMoneyToDownPayment()
    /// 点击锁定订单
    func onTapLockOrder()
    /// 点击选择车型
    func onTapSelectSaleModel(index: Int)
}
