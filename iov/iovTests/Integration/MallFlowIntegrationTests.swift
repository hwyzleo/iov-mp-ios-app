//
//  MallFlowIntegrationTests.swift
//  iovTests
//
//  Created by CR IOS-APP-DSN-CR-018 on 2026/12/03.
//

import XCTest
import Alamofire
@testable import iov

/// TC-018-12（集成）：真实服务实现 + 网络层 + 解码 + 状态映射的端到端链路。
/// 使用 `StubURLProtocol` 模拟 `/api/mobile/mall/v1` 契约，不依赖真实 SGW。
final class MallFlowIntegrationTests: XCTestCase {

    private var service: RealMallService!

    override func setUp() {
        super.setUp()
        AuthEnvironment.shared.sessionRepository.clearSession()
        StubURLProtocol.reset()
        TspManager.networkManagerProvider = { makeStubbedNetworkManager() }
        service = RealMallService()
        StubURLProtocol.handler = { request in
            Self.route(request)
        }
    }

    override func tearDown() {
        TspManager.networkManagerProvider = { NetworkManager.shared }
        StubURLProtocol.reset()
        service = nil
        super.tearDown()
    }

    func testBrowseToPaidOrderFlow() {
        // 1. 频道 → 推荐位
        let channels = waitResult { service.channels(completion: $0) }
        XCTAssertEqual(channels?.map(\.channelCode), ["RECOMMEND", "CATEGORY"])

        let recommend = waitResult { service.recommendProducts(page: 0, size: 10, completion: $0) }
        XCTAssertEqual(recommend?.items?.first?.product?.productId, "p-1")

        // 2. 分类 → 商品列表 → 商品详情
        let categories = waitResult { service.categories(completion: $0) }
        XCTAssertEqual(categories?.first?.children?.first?.categoryCode, "c-1-1")

        let products = waitResult {
            service.products(categoryCode: "c-1", keyword: nil, sort: .priceAsc, page: 0, size: 10, completion: $0)
        }
        let productStates = MallViewStateMapper.products(products?.items ?? [])
        XCTAssertEqual(productStates.map(\.id), ["p-1", "p-2"])
        XCTAssertEqual(productStates.first?.priceText, "¥123.45")

        let detail = waitResult { service.productDetail(productId: "p-1", completion: $0) }
        let detailState = MallViewStateMapper.productDetail(detail!)
        XCTAssertEqual(detailState?.imageURLs.count, 1)
        XCTAssertTrue(detailState?.hasBody == true)

        // 3. 地址列表（默认在前）
        let addresses = waitResult { service.addresses(completion: $0) }
        let addressStates = MallViewStateMapper.addresses(addresses ?? [])
        XCTAssertEqual(addressStates.first?.addressId, "a-1")
        XCTAssertTrue(addressStates.first?.isDefault == true)

        // 4. 加购 → 购物车
        let cart = waitResult { service.addToCart(productId: "p-1", quantity: 2, completion: $0) }
        let cartState = MallViewStateMapper.cart(cart!)
        XCTAssertEqual(cartState.items.first?.itemId, "i-1")
        XCTAssertEqual(cartState.totalAmountText, "¥246.90")

        // 5. 下单 → 模拟支付 → 订单详情
        let order = waitResult { service.createOrder(itemIds: ["i-1"], addressId: "a-1", completion: $0) }
        let created = MallViewStateMapper.order(order!)
        XCTAssertEqual(created?.status, .pendingPayment)

        let paid = waitResult { service.payOrder(orderId: "o-1", completion: $0) }
        XCTAssertEqual(MallViewStateMapper.order(paid!)?.status, .paid)

        let fetched = waitResult { service.orderDetail(orderId: "o-1", completion: $0) }
        let finalOrder = MallViewStateMapper.order(fetched!)
        XCTAssertEqual(finalOrder?.status, .paid)
        XCTAssertTrue(finalOrder?.hasAddressSnapshot == true)
        XCTAssertEqual(finalOrder?.items.first?.quantity, 2)
        XCTAssertEqual(finalOrder?.totalAmountText, "¥246.90")
    }

    func testBusinessErrorStopsFlow() {
        StubURLProtocol.handler = { _ in
            .json(mallEnvelope(data: nil, code: "106005"))
        }
        let result = waitResult { service.createOrder(itemIds: ["i-1"], addressId: nil, completion: $0) }
        XCTAssertNil(result)
    }

    // MARK: - 路由替身

    private static func route(_ request: URLRequest) -> StubURLProtocol.StubResponse {
        let path = request.url?.path ?? ""
        let method = request.httpMethod ?? "GET"
        switch (method, path) {
        case ("GET", "/api/mobile/mall/v1/channels"):
            return .json(mallEnvelope(data: [mallChannelJSON("RECOMMEND", "推荐"), mallChannelJSON("CATEGORY", "分类", sortNo: 20)]))
        case ("GET", "/api/mobile/mall/v1/recommend/products"):
            return .json(mallEnvelope(data: mallPageJSON(items: [[
                "slotId": "s-1", "productId": "p-1",
                "product": mallProductSummaryJSON("p-1", "露营帐篷", price: 12_345)
            ]], total: 1)))
        case ("GET", "/api/mobile/mall/v1/categories"):
            return .json(mallEnvelope(data: [
                mallCategoryJSON("c-1", "户外", children: [mallCategoryJSON("c-1-1", "帐篷")])
            ]))
        case ("GET", "/api/mobile/mall/v1/products"):
            return .json(mallEnvelope(data: mallPageJSON(items: [
                mallProductSummaryJSON("p-1", "露营帐篷", price: 12_345, originalPrice: 20_000),
                mallProductSummaryJSON("p-2", "户外电源", price: 29_900)
            ], total: 2)))
        case ("GET", "/api/mobile/mall/v1/products/p-1"):
            return .json(mallEnvelope(data: mallProductDetailJSON("p-1", title: "露营帐篷", price: 12_345,
                                                                  images: ["https://cdn.example/tent.webp"])))
        case ("GET", "/api/mobile/mall/v1/addresses"):
            return .json(mallEnvelope(data: [
                mallAddressJSON("a-1", isDefault: true),
                mallAddressJSON("a-2", isDefault: false)
            ]))
        case ("POST", "/api/mobile/mall/v1/cart/items"):
            return .json(mallEnvelope(data: mallCartJSON(items: [
                mallCartItemJSON("i-1", productId: "p-1", title: "露营帐篷", price: 12_345, quantity: 2, amount: 24_690)
            ], totalQuantity: 2, totalAmount: 24_690)))
        case ("POST", "/api/mobile/mall/v1/orders"):
            return .json(mallEnvelope(data: mallOrderJSON("o-1", status: "PENDING_PAYMENT",
                                                          totalAmount: 24_690,
                                                          receiverName: "张三",
                                                          receiverAddress: "北京市 北京市 朝阳区 某路 1 号",
                                                          items: [[
                                                            "productId": "p-1", "title": "露营帐篷",
                                                            "price": 12_345, "quantity": 2, "amount": 24_690
                                                          ]])))
        case ("POST", "/api/mobile/mall/v1/orders/o-1/action/pay"),
             ("GET", "/api/mobile/mall/v1/orders/o-1"):
            return .json(mallEnvelope(data: mallOrderJSON("o-1", status: "PAID",
                                                          totalAmount: 24_690,
                                                          receiverName: "张三",
                                                          receiverAddress: "北京市 北京市 朝阳区 某路 1 号",
                                                          items: [[
                                                            "productId": "p-1", "title": "露营帐篷",
                                                            "price": 12_345, "quantity": 2, "amount": 24_690
                                                          ]])))
        default:
            return .json(mallEnvelope(data: nil, code: "106002"))
        }
    }

    // MARK: - 等待

    private func waitResult<T>(_ action: (@escaping (Result<T, MallFailure>) -> Void) -> Void) -> T? {
        let expectation = expectation(description: "mall-flow")
        var output: Result<T, MallFailure>?
        let lock = NSLock()
        action { result in
            lock.lock()
            output = result
            lock.unlock()
            expectation.fulfill()
        }
        wait(for: [expectation], timeout: 3)
        if case let .success(value) = output { return value }
        return nil
    }
}
