//
//  MallContractTests.swift
//  iovTests
//
//  Created by CR IOS-APP-DSN-CR-018 on 2026/12/03.
//

import XCTest
import Alamofire
@testable import iov

/// TC-018-2 / TC-018-7 / TC-018-9：请求路径、方法、查询参数与请求体。
final class MallContractTests: XCTestCase {

    private var service: RealMallService!

    override func setUp() {
        super.setUp()
        AuthEnvironment.shared.sessionRepository.clearSession()
        StubURLProtocol.reset()
        TspManager.networkManagerProvider = { makeStubbedNetworkManager() }
        service = RealMallService()
    }

    override func tearDown() {
        TspManager.networkManagerProvider = { NetworkManager.shared }
        StubURLProtocol.reset()
        service = nil
        super.tearDown()
    }

    // MARK: - 基础路径

    func testBasePathMatchesMobileContract() {
        XCTAssertEqual(TspApi.mallBasePath, "/api/mobile/mall/v1")
    }

    // MARK: - 浏览

    func testChannelsRequest() {
        StubURLProtocol.handler = { _ in .json(mallEnvelope(data: [mallChannelJSON("RECOMMEND", "推荐")])) }

        let result = perform { service.channels(completion: $0) }

        XCTAssertEqual(try? result.get().first?.channelCode, "RECOMMEND")
        let request = StubURLProtocol.requests.first
        XCTAssertEqual(request?.httpMethod, "GET")
        XCTAssertEqual(request?.url?.path, "/api/mobile/mall/v1/channels")
        XCTAssertEqual(request?.value(forHTTPHeaderField: "X-Client-Type"), "MOBILE")
    }

    func testProductsQueryCarriesPagingSortFilterAndKeyword() {
        StubURLProtocol.handler = { _ in .json(mallEnvelope(data: mallPageJSON(items: [], total: 0))) }

        _ = perform {
            service.products(categoryCode: "c-1", keyword: "帐篷", sort: .priceAsc, page: 2, size: 10, completion: $0)
        }

        let request = StubURLProtocol.requests.first
        XCTAssertEqual(request?.url?.path, "/api/mobile/mall/v1/products")
        let query = queryItems(request?.url)
        XCTAssertEqual(query["categoryCode"], "c-1")
        XCTAssertEqual(query["keyword"], "帐篷")
        XCTAssertEqual(query["sort"], "price_asc")
        XCTAssertEqual(query["page"], "2")
        XCTAssertEqual(query["size"], "10")
    }

    func testProductsOmitsEmptyFiltersAndDefaultsSort() {
        StubURLProtocol.handler = { _ in .json(mallEnvelope(data: mallPageJSON(items: [], total: 0))) }

        _ = perform {
            service.products(categoryCode: nil, keyword: "  ", sort: .default, page: 0, size: 10, completion: $0)
        }

        let query = queryItems(StubURLProtocol.requests.first?.url)
        XCTAssertNil(query["categoryCode"])
        XCTAssertNil(query["keyword"])
        XCTAssertEqual(query["sort"], "sort_no")
        XCTAssertEqual(query["page"], "0")
    }

    func testRecommendProductsPaging() {
        StubURLProtocol.handler = { _ in .json(mallEnvelope(data: mallPageJSON(items: [], total: 0))) }
        _ = perform { service.recommendProducts(page: 1, size: 10, completion: $0) }

        let request = StubURLProtocol.requests.first
        XCTAssertEqual(request?.url?.path, "/api/mobile/mall/v1/recommend/products")
        XCTAssertEqual(queryItems(request?.url)["page"], "1")
    }

    func testProductDetailPathIsPercentEncoded() {
        StubURLProtocol.handler = { _ in .json(mallEnvelope(data: mallProductDetailJSON("p 1"))) }
        _ = perform { service.productDetail(productId: "p 1", completion: $0) }

        let url = StubURLProtocol.requests.first?.url
        XCTAssertEqual(url?.path, "/api/mobile/mall/v1/products/p 1")
        XCTAssertTrue(url?.absoluteString.contains("p%201") == true)
    }

    // MARK: - 购物车

    func testAddToCartUsesPostBody() {
        StubURLProtocol.handler = { _ in .json(mallEnvelope(data: mallCartJSON(items: [], totalQuantity: 0, totalAmount: 0))) }
        _ = perform { service.addToCart(productId: "p-1", quantity: 3, completion: $0) }

        let request = StubURLProtocol.requests.first
        XCTAssertEqual(request?.httpMethod, "POST")
        XCTAssertEqual(request?.url?.path, "/api/mobile/mall/v1/cart/items")
        let body = request?.avatarTestJSONBody()
        XCTAssertEqual(body?["productId"] as? String, "p-1")
        XCTAssertEqual(body?["quantity"] as? Int, 3)
    }

    func testUpdateCartQuantityUsesPutAndAbsoluteQuantity() {
        StubURLProtocol.handler = { _ in .json(mallEnvelope(data: mallCartJSON(items: [], totalQuantity: 0, totalAmount: 0))) }
        _ = perform { service.updateCartQuantity(itemId: "i-1", quantity: 5, completion: $0) }

        let request = StubURLProtocol.requests.first
        XCTAssertEqual(request?.httpMethod, "PUT")
        XCTAssertEqual(request?.url?.path, "/api/mobile/mall/v1/cart/items/i-1")
        XCTAssertEqual(request?.avatarTestJSONBody()?["quantity"] as? Int, 5)
    }

    func testRemoveCartItemUsesDelete() {
        StubURLProtocol.handler = { _ in .json(mallEnvelope(data: mallCartJSON(items: [], totalQuantity: 0, totalAmount: 0))) }
        _ = perform { service.removeCartItem(itemId: "i-1", completion: $0) }

        let request = StubURLProtocol.requests.first
        XCTAssertEqual(request?.httpMethod, "DELETE")
        XCTAssertEqual(request?.url?.path, "/api/mobile/mall/v1/cart/items/i-1")
    }

    // MARK: - 地址

    func testCreateAddressBodyFields() {
        StubURLProtocol.handler = { _ in .json(mallEnvelope(data: mallAddressJSON("a-1"))) }
        let payload = MallAddressRequest(receiverName: "张三", phone: "13800001234", province: "北京市",
                                         city: "北京市", district: "朝阳区", detailAddress: "某路 1 号",
                                         tag: "家", isDefault: true)
        _ = perform { service.createAddress(payload, completion: $0) }

        let request = StubURLProtocol.requests.first
        XCTAssertEqual(request?.httpMethod, "POST")
        XCTAssertEqual(request?.url?.path, "/api/mobile/mall/v1/addresses")
        let body = request?.avatarTestJSONBody()
        XCTAssertEqual(body?["receiverName"] as? String, "张三")
        XCTAssertEqual(body?["province"] as? String, "北京市")
        XCTAssertEqual(body?["district"] as? String, "朝阳区")
        XCTAssertEqual(body?["detailAddress"] as? String, "某路 1 号")
        XCTAssertEqual(body?["isDefault"] as? Bool, true)
    }

    func testDeleteAddressReturnsHasDefault() {
        StubURLProtocol.handler = { _ in .json(mallEnvelope(data: ["addressId": "a-1", "hasDefault": true])) }
        let result = perform { service.deleteAddress(addressId: "a-1", completion: $0) }

        XCTAssertEqual(StubURLProtocol.requests.first?.httpMethod, "DELETE")
        XCTAssertEqual(try? result.get().hasDefault, true)
    }

    func testSetDefaultAddressUsesDefaultEndpoint() {
        StubURLProtocol.handler = { _ in .json(mallEnvelope(data: mallAddressJSON("a-1", isDefault: true))) }
        _ = perform { service.setDefaultAddress(addressId: "a-1", completion: $0) }

        let request = StubURLProtocol.requests.first
        XCTAssertEqual(request?.httpMethod, "POST")
        XCTAssertEqual(request?.url?.path, "/api/mobile/mall/v1/addresses/a-1/default")
    }

    // MARK: - 订单

    func testCreateOrderSendsOnlyItemIdsAndOptionalAddress() {
        StubURLProtocol.handler = { _ in .json(mallEnvelope(data: mallOrderJSON("o-1"))) }
        _ = perform { service.createOrder(itemIds: ["i-1", "i-2"], addressId: "a-1", completion: $0) }

        let request = StubURLProtocol.requests.first
        XCTAssertEqual(request?.httpMethod, "POST")
        XCTAssertEqual(request?.url?.path, "/api/mobile/mall/v1/orders")
        let body = request?.avatarTestJSONBody()
        XCTAssertEqual(body?["itemIds"] as? [String], ["i-1", "i-2"])
        XCTAssertEqual(body?["addressId"] as? String, "a-1")
        // 客户端不得传金额与状态（服务端按下单时商品价格快照计算）
        XCTAssertNil(body?["totalAmount"])
        XCTAssertNil(body?["amount"])
        XCTAssertNil(body?["status"])
    }

    func testCreateOrderWithoutAddressOmitsAddressId() {
        StubURLProtocol.handler = { _ in .json(mallEnvelope(data: mallOrderJSON("o-1"))) }
        _ = perform { service.createOrder(itemIds: ["i-1"], addressId: nil, completion: $0) }

        let body = StubURLProtocol.requests.first?.avatarTestJSONBody()
        XCTAssertNil(body?["addressId"])
    }

    func testPayOrderPath() {
        StubURLProtocol.handler = { _ in .json(mallEnvelope(data: mallOrderJSON("o-1", status: "PAID"))) }
        _ = perform { service.payOrder(orderId: "o-1", completion: $0) }

        let request = StubURLProtocol.requests.first
        XCTAssertEqual(request?.httpMethod, "POST")
        XCTAssertEqual(request?.url?.path, "/api/mobile/mall/v1/orders/o-1/action/pay")
    }

    func testOrdersQueryPaging() {
        StubURLProtocol.handler = { _ in .json(mallEnvelope(data: mallPageJSON(items: [], total: 0))) }
        _ = perform { service.orders(page: 3, size: 10, completion: $0) }

        let request = StubURLProtocol.requests.first
        XCTAssertEqual(request?.url?.path, "/api/mobile/mall/v1/orders")
        XCTAssertEqual(queryItems(request?.url)["page"], "3")
        XCTAssertEqual(queryItems(request?.url)["size"], "10")
    }

    // MARK: - 错误码分类

    func testBusinessCodesMapToTypedFailures() {
        XCTAssertEqual(MallFailure.from(code: "106005"), .productOffSale)
        XCTAssertEqual(MallFailure.from(code: "106008"), .unauthenticated)
        XCTAssertEqual(MallFailure.from(code: "106012"), .addressNotFound)
        XCTAssertEqual(MallFailure.from(code: "106013"), .addressConflict)
        XCTAssertEqual(MallFailure.from(code: "106011"), .categoryUnavailable)
        XCTAssertEqual(MallFailure.from(code: "106003"), .cartItemNotFound)
        XCTAssertEqual(MallFailure.from(code: "106004"), .orderNotFound)
        XCTAssertEqual(MallFailure.from(code: "106006"), .orderStateConflict)
        XCTAssertEqual(MallFailure.from(code: "106010"), .temporarilyUnavailable)
        XCTAssertEqual(MallFailure.from(code: "106999", message: "未知"), .other(code: "106999", message: "未知"))
        XCTAssertTrue(MallFailure.unauthenticated.requiresLogin)
        XCTAssertFalse(MallFailure.productOffSale.requiresLogin)
    }

    func testProductOffSaleSurfacesTypedFailure() {
        StubURLProtocol.handler = { _ in .json(mallEnvelope(data: nil, code: "106005")) }
        let result = perform { service.addToCart(productId: "p-1", quantity: 1, completion: $0) }
        XCTAssertEqual(result.failure, .productOffSale)
    }

    func testUnavailableCategorySurfacesTypedFailure() {
        StubURLProtocol.handler = { _ in .json(mallEnvelope(data: nil, code: "106011")) }
        let result = perform { service.topicDetail(topicId: "t-1", completion: $0) }
        XCTAssertEqual(result.failure, .categoryUnavailable)
    }

    func testSuccessWithoutDataIsInvalidResponse() {
        StubURLProtocol.handler = { _ in .json(mallEnvelope(data: nil, code: "000000")) }
        let result = perform { service.cart(completion: $0) }
        XCTAssertEqual(result.failure, .invalidResponse)
    }

    func testDecodingFailureIsInvalidResponseNotNetwork() {
        StubURLProtocol.handler = { _ in .json(Data("not-json".utf8)) }
        let result = perform { service.channels(completion: $0) }
        XCTAssertEqual(result.failure, .invalidResponse)
    }

    // MARK: - 工具

    private func perform<T>(_ action: (@escaping (Result<T, MallFailure>) -> Void) -> Void) -> Result<T, MallFailure> {
        let expectation = expectation(description: "mall")
        var output: Result<T, MallFailure>?
        let lock = NSLock()
        action { result in
            lock.lock()
            output = result
            lock.unlock()
            expectation.fulfill()
        }
        wait(for: [expectation], timeout: 3)
        return output ?? .failure(.invalidResponse)
    }

    private func queryItems(_ url: URL?) -> [String: String] {
        guard let url = url,
              let components = URLComponents(url: url, resolvingAgainstBaseURL: false) else { return [:] }
        var result: [String: String] = [:]
        for item in components.queryItems ?? [] {
            result[item.name] = item.value ?? ""
        }
        return result
    }
}

private extension Result where Failure == MallFailure {
    var failure: MallFailure? {
        if case let .failure(error) = self { return error }
        return nil
    }
}
