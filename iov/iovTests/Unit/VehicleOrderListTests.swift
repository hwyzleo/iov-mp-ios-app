//
//  VehicleOrderListTests.swift
//  iovTests
//
//  Created by CR IOS-APP-DSN-CR-038 on 2026/12/23.
//

import XCTest
@testable import iov

/// 购车订单列表（IOS-APP-DSN-CR-038）映射与路由回归。
///
/// 承接原购车首页订单卡片：进行中/终态订单从「我的 → 我的订单 → 购车订单列表」进入，
/// 点击条目复用既有订单详情续办。
final class VehicleOrderListTests: XCTestCase {

    // MARK: - 条目映射

    func testMapsVehicleSaleOrderToViewState() {
        let order = VehicleSaleOrder(orderNo: "VSO2611180001", orderState: 210, modelName: "寒01七座版", variantName: nil, saleModelDesc: nil, vin: nil)
        let item = VehicleOrderListItemViewState.map(order)
        XCTAssertEqual(item.orderNo, "VSO2611180001")
        XCTAssertEqual(item.orderState, .EARNEST_MONEY_PAID)
        XCTAssertEqual(item.displayName, "寒01七座版")
        XCTAssertEqual(item.id, "VSO2611180001")
    }

    func testUnknownOrderStateFallsBackToExpired() {
        let order = VehicleSaleOrder(orderNo: "VSO-1", orderState: 999, modelName: nil, variantName: nil, saleModelDesc: nil, vin: nil)
        let item = VehicleOrderListItemViewState.map(order)
        XCTAssertEqual(item.orderState, .EXPIRED, "未知状态必须按终态处理，不展示支付动作")
    }

    func testDisplayNameFallsBackThroughFields() {
        let order = VehicleSaleOrder(orderNo: "VSO-2", orderState: 400, modelName: nil, variantName: "寒03", saleModelDesc: nil, vin: nil)
        XCTAssertEqual(VehicleOrderListItemViewState.map(order).displayName, "寒03")
    }

    // MARK: - 真实 OrderVo 契约解码

    func testVehicleSaleOrderDecodesRealOrderVoShape() throws {
        let json = """
        {"orderNo":"VSO2611120001","orderState":960,"vin":null,
         "orderTime":"2026-11-12T13:52:17.000+00:00","customerType":"personal",
         "paymentMethod":null,"modelName":"寒川03","variantName":"",
         "saleModelDesc":"全尺寸备胎 星夜黑","totalPrice":235000.00,
         "saleModelImages":["https://example.com/1.png"]}
        """
        let order = try JSONDecoder().decode(VehicleSaleOrder.self, from: Data(json.utf8))
        XCTAssertEqual(order.orderNo, "VSO2611120001")
        XCTAssertEqual(order.orderState, 960)
        XCTAssertEqual(order.modelName, "寒川03")
        XCTAssertNil(order.vin)
    }

    // MARK: - 订单状态 → 详情初始视图（续办入口）

    func testOrderStateMapsToDetailInitialView() {
        XCTAssertEqual(VehicleOrderDetailInitialView(orderState: .EARNEST_MONEY_UNPAID), .earnestMoneyUnpaid)
        XCTAssertEqual(VehicleOrderDetailInitialView(orderState: .DOWN_PAYMENT_PAID), .downPaymentPaid)
        XCTAssertEqual(VehicleOrderDetailInitialView(orderState: .ARRANGE_PRODUCTION), .arrangeProduction)
        XCTAssertEqual(VehicleOrderDetailInitialView(orderState: .DELIVERED), .delivered)
        XCTAssertEqual(VehicleOrderDetailInitialView(orderState: .COMPLETED), .delivered)
        XCTAssertEqual(VehicleOrderDetailInitialView(orderState: .CANCEL), .invalid)
    }

    func testWishlistStateDoesNotMapToOrderDetailInitialView() {
        XCTAssertNil(VehicleOrderDetailInitialView(orderState: .WISHLIST), "心愿单不走订单态初始视图")
    }
}
