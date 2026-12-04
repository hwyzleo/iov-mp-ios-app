//
//  MallCartOrderTests.swift
//  iovTests
//
//  Created by CR IOS-APP-DSN-CR-018 on 2026/12/03.
//

import XCTest
@testable import iov

/// TC-018-6 / TC-018-7 / TC-018-8 / TC-018-11：购物车、登录续跑、下单与支付、订单状态权威。
final class MallCartOrderTests: XCTestCase {

    private var service: FakeMallService!

    override func setUp() {
        super.setUp()
        service = FakeMallService()
    }

    override func tearDown() {
        service = nil
        super.tearDown()
    }

    // MARK: - 购物车

    func testCartDefaultsToSelectOnSaleItemsAndComputesTotal() {
        let model = CartPageModel()
        let cart = MallViewStateMapper.cart(decodeMall(MallCart.self, from: mallCartJSON(items: [
            mallCartItemJSON("i-1", price: 10_000, quantity: 2, amount: 20_000),
            mallCartItemJSON("i-2", price: 5_000, quantity: 1, amount: 5_000, productStatus: "OFF_SALE")
        ], totalQuantity: 3, totalAmount: 25_000)))

        model.updateCart(cart)

        XCTAssertEqual(model.contentState, .content)
        XCTAssertEqual(model.selectedItemIds, ["i-1"])
        XCTAssertEqual(model.selectedTotalFen, 20_000)
        XCTAssertFalse(model.isAllSelected)

        model.toggleSelection(itemId: "i-2")
        XCTAssertEqual(model.selectedTotalFen, 25_000)
        XCTAssertTrue(model.isAllSelected)
    }

    func testCartSelectionDropsRemovedItems() {
        let model = CartPageModel()
        model.updateCart(MallViewStateMapper.cart(decodeMall(MallCart.self, from: mallCartJSON(items: [
            mallCartItemJSON("i-1"), mallCartItemJSON("i-2")
        ], totalQuantity: 2, totalAmount: 20_000))))
        model.updateCart(MallViewStateMapper.cart(decodeMall(MallCart.self, from: mallCartJSON(items: [
            mallCartItemJSON("i-2")
        ], totalQuantity: 2, totalAmount: 20_000))))

        XCTAssertEqual(model.selectedItemIds, ["i-2"])
    }

    func testCartIntentRemoveCallsServiceAndRefreshesCart() {
        let model = CartPageModel()
        let intent = CartPageIntent(model: model, service: service)
        service.cartResults = [.success(decodeMall(MallCart.self, from: mallCartJSON(items: [
            mallCartItemJSON("i-1")
        ], totalQuantity: 2, totalAmount: 20_000)))]
        service.removeCartResults = [.success(decodeMall(MallCart.self, from: mallCartJSON(items: [],
                                                                                           totalQuantity: 0,
                                                                                           totalAmount: 0)))]

        intent.viewOnAppear()
        intent.onRemove(itemId: "i-1")

        XCTAssertEqual(service.removeCartCalls, ["i-1"])
        XCTAssertEqual(model.contentState, .empty)
    }

    func testCartIntentKeepsCartOnFailureAndShowsError() {
        let model = CartPageModel()
        let intent = CartPageIntent(model: model, service: service)
        service.cartResults = [.success(decodeMall(MallCart.self, from: mallCartJSON(items: [
            mallCartItemJSON("i-1")
        ], totalQuantity: 2, totalAmount: 20_000)))]
        service.removeCartResults = [.failure(.network)]

        intent.viewOnAppear()
        intent.onRemove(itemId: "i-1")

        XCTAssertEqual(model.presentationError, .network)
        XCTAssertEqual(model.cart.items.map(\.itemId), ["i-1"])
    }

    // MARK: - 登录门禁与续跑

    func testLoginCoordinatorRunsPendingActionOnceAfterLogin() {
        let gate = MallFakeLoginGate()
        let coordinator = MallLoginCoordinator(gate: gate)
        var runs = 0

        XCTAssertFalse(coordinator.requireLogin { runs += 1 })
        XCTAssertTrue(coordinator.showLogin)
        XCTAssertEqual(runs, 0)

        gate.send(true)
        XCTAssertEqual(runs, 1)
        XCTAssertFalse(coordinator.showLogin)

        gate.send(true)
        XCTAssertEqual(runs, 1)
    }

    func testLoginCoordinatorExecutesImmediatelyWhenLoggedIn() {
        let gate = MallFakeLoginGate()
        gate.isLoggedIn = true
        let coordinator = MallLoginCoordinator(gate: gate)
        var runs = 0

        XCTAssertTrue(coordinator.requireLogin { runs += 1 })
        XCTAssertEqual(runs, 1)
        XCTAssertFalse(coordinator.showLogin)
    }

    func testLoginCoordinatorDropsPendingActionWhenLoginDismissedWithoutSession() {
        let gate = MallFakeLoginGate()
        let coordinator = MallLoginCoordinator(gate: gate)
        var runs = 0

        _ = coordinator.requireLogin { runs += 1 }
        coordinator.handleLoginDismissed()
        gate.send(true)

        XCTAssertEqual(runs, 0)
    }

    // MARK: - 下单与支付

    func testCheckoutCreatesOrderThenPaysAndShowsServerStatus() {
        let model = CheckoutPageModel()
        let intent = CheckoutPageIntent(itemIds: ["i-1"], model: model, service: service)
        service.cartResults = [.success(decodeMall(MallCart.self, from: mallCartJSON(items: [
            mallCartItemJSON("i-1", price: 10_000, quantity: 2, amount: 20_000)
        ], totalQuantity: 2, totalAmount: 20_000)))]
        service.addressesResult = .success([decodeMall(MallAddress.self, from: mallAddressJSON("a-1", isDefault: true))])
        service.createOrderResult = .success(decodeMall(MallOrder.self, from: mallOrderJSON("o-1", status: "PENDING_PAYMENT")))
        service.payOrderResult = .success(decodeMall(MallOrder.self, from: mallOrderJSON("o-1", status: "PAID")))

        intent.viewOnAppear()
        XCTAssertEqual(model.items.map(\.itemId), ["i-1"])
        XCTAssertEqual(model.totalFen, 20_000)
        XCTAssertEqual(model.selectedAddressId, "a-1")

        intent.onSubmit()

        XCTAssertEqual(service.createOrderCalls.first?.itemIds, ["i-1"])
        XCTAssertEqual(service.createOrderCalls.first?.addressId, "a-1")
        XCTAssertEqual(service.payOrderCalls, ["o-1"])
        XCTAssertEqual(model.resultOrder?.status, .paid)
        XCTAssertFalse(model.submitting)
    }

    func testCheckoutPayFailureDoesNotForgePaidState() {
        let model = CheckoutPageModel()
        let intent = CheckoutPageIntent(itemIds: ["i-1"], model: model, service: service)
        service.cartResults = [.success(decodeMall(MallCart.self, from: mallCartJSON(items: [
            mallCartItemJSON("i-1")
        ], totalQuantity: 2, totalAmount: 20_000)))]
        service.addressesResult = .success([])
        service.createOrderResult = .success(decodeMall(MallOrder.self, from: mallOrderJSON("o-1", status: "PENDING_PAYMENT")))
        service.payOrderResult = .failure(.temporarilyUnavailable)

        intent.viewOnAppear()
        intent.onSubmit()

        XCTAssertEqual(model.resultOrder?.status, .pendingPayment)
        XCTAssertEqual(model.presentationError, .temporarilyUnavailable)
    }

    func testCheckoutWithoutItemsShowsInvalidArgument() {
        let model = CheckoutPageModel()
        let intent = CheckoutPageIntent(itemIds: [], model: model, service: service)
        service.cartResults = [.success(MallCart())]
        service.addressesResult = .success([])

        intent.viewOnAppear()
        intent.onSubmit()

        XCTAssertEqual(model.presentationError, .invalidArgument(nil))
        XCTAssertTrue(service.createOrderCalls.isEmpty)
    }

    func testCheckoutBlocksDuplicateSubmissions() {
        let model = CheckoutPageModel()
        let intent = CheckoutPageIntent(itemIds: ["i-1"], model: model, service: service)
        service.cartResults = [.success(MallCart())]
        service.addressesResult = .success([])
        service.createOrderResult = .success(decodeMall(MallOrder.self, from: mallOrderJSON("o-1")))
        service.payOrderResult = .success(decodeMall(MallOrder.self, from: mallOrderJSON("o-1", status: "PAID")))
        service.holdCreateOrder = true

        intent.viewOnAppear()
        intent.onSubmit()
        intent.onSubmit()

        XCTAssertEqual(service.createOrderCalls.count, 1)
        service.releaseCreateOrder()
        XCTAssertEqual(model.resultOrder?.status, .paid)
    }

    // MARK: - 订单

    func testOrderListLoadsPagesAndDetailScopedToOrder() {
        let model = OrderPageModel()
        let intent = OrderPageIntent(model: model, service: service)
        service.ordersResults = [.success(decodeMall(MallPageResult<MallOrder>.self,
                                                     from: mallPageJSON(items: [mallOrderJSON("o-1"), mallOrderJSON("o-2", status: "PAID")],
                                                                        total: 2)))]
        service.orderDetailResult = .success(decodeMall(MallOrder.self, from: mallOrderJSON("o-2", status: "PAID")))

        intent.viewOnAppear()
        XCTAssertEqual(model.orders.map(\.orderId), ["o-1", "o-2"])
        XCTAssertFalse(model.hasMore)

        intent.onTapOrder(orderId: "o-2")
        XCTAssertEqual(service.orderDetailCalls, ["o-2"])
        XCTAssertEqual(model.detail?.status, .paid)
    }

    func testOrderPayUsesServerResultAndRefreshesList() {
        let model = OrderPageModel()
        let intent = OrderPageIntent(model: model, service: service)
        service.ordersResults = [
            .success(decodeMall(MallPageResult<MallOrder>.self,
                                from: mallPageJSON(items: [mallOrderJSON("o-1")], total: 1))),
            .success(decodeMall(MallPageResult<MallOrder>.self,
                                from: mallPageJSON(items: [mallOrderJSON("o-1", status: "PAID")], total: 1)))
        ]
        service.payOrderResult = .success(decodeMall(MallOrder.self, from: mallOrderJSON("o-1", status: "PAID")))

        intent.viewOnAppear()
        intent.onPay(orderId: "o-1")

        XCTAssertEqual(service.payOrderCalls, ["o-1"])
        XCTAssertEqual(service.orderCalls.count, 2)
        XCTAssertEqual(model.orders.first?.status, .paid)
        XCTAssertEqual(model.detail?.status, .paid)
    }

    func testOrderCancelOnlyForPendingPayment() {
        let pending = MallViewStateMapper.order(decodeMall(MallOrder.self, from: mallOrderJSON("o-1")))
        let paid = MallViewStateMapper.order(decodeMall(MallOrder.self, from: mallOrderJSON("o-1", status: "PAID")))
        XCTAssertTrue(pending?.status.canCancel == true)
        XCTAssertFalse(paid?.status.canCancel == true)
        XCTAssertFalse(paid?.status.canPay == true)
    }

    func testOrderDetailSyncsListStatus() {
        let model = OrderPageModel()
        model.updateOrders(MallViewStateMapper.orders([
            decodeMall(MallOrder.self, from: mallOrderJSON("o-1", status: "PENDING_PAYMENT"))
        ]), hasMore: false, append: false)

        model.updateDetail(MallViewStateMapper.order(decodeMall(MallOrder.self, from: mallOrderJSON("o-1", status: "PAID"))))

        XCTAssertEqual(model.orders.first?.status, .paid)
    }
}
