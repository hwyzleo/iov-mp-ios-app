//
//  MallTestSupport.swift
//  iovTests
//
//  Created by CR IOS-APP-DSN-CR-018 on 2026/12/03.
//

import Combine
import Foundation
import XCTest
@testable import iov

// MARK: - 响应包络 / JSON

func mallEnvelope(data: Any?, code: String = "000000", message: String? = nil) -> Data {
    var payload: [String: Any] = [
        "code": code,
        "message": message ?? (code == "000000" ? "ok" : "error"),
        "ts": 1_700_000_000_000,
        "timestamp": 1_700_000_000_000
    ]
    if let data = data {
        payload["data"] = data
    }
    return try! JSONSerialization.data(withJSONObject: payload)
}

func mallJSON(_ payload: Any) -> Data {
    return try! JSONSerialization.data(withJSONObject: payload)
}

// MARK: - 夹具

func mallChannelJSON(_ code: String, _ name: String, sortNo: Int = 10) -> [String: Any] {
    return ["channelCode": code, "name": name, "sortNo": sortNo, "status": "ENABLED"]
}

func mallImageJSON(_ url: String?, width: Int = 800, height: Int = 600) -> [String: Any] {
    var payload: [String: Any] = ["width": width, "height": height, "mime": "image/webp"]
    if let url = url { payload["url"] = url }
    return payload
}

func mallBannerJSON(_ id: String,
                    title: String = "促销",
                    imageURL: String? = "https://cdn.example/banner.webp",
                    targetType: String = "PRODUCT",
                    refId: String? = "p-1",
                    url: String? = nil,
                    routeCode: String? = nil) -> [String: Any] {
    var target: [String: Any] = ["type": targetType]
    if let refId = refId { target["refId"] = refId }
    if let url = url { target["url"] = url }
    if let routeCode = routeCode { target["routeCode"] = routeCode }
    return [
        "bannerId": id,
        "title": title,
        "image": mallImageJSON(imageURL),
        "target": target,
        "sortNo": 10
    ]
}

func mallCategoryJSON(_ code: String,
                       _ name: String,
                       children: [[String: Any]] = []) -> [String: Any] {
    return ["categoryCode": code,
            "categoryId": "cat-" + code,
            "name": name,
            "level": children.isEmpty ? 1 : 1,
            "sortNo": 10,
            "children": children]
}

func mallProductSummaryJSON(_ id: String,
                            _ title: String,
                            price: Int64? = 12_345,
                            originalPrice: Int64? = nil,
                            cover: String? = "https://cdn.example/cover.webp",
                            summary: String? = "摘要") -> [String: Any] {
    var payload: [String: Any] = ["productId": id, "title": title, "status": "ON_SALE", "sortNo": 10]
    if let price = price { payload["price"] = price }
    if let originalPrice = originalPrice { payload["originalPrice"] = originalPrice }
    if let cover = cover { payload["coverUrl"] = cover }
    if let summary = summary { payload["summary"] = summary }
    return payload
}

func mallPageJSON(items: [Any], total: Int, page: Int = 0, size: Int = 10) -> [String: Any] {
    return ["items": items, "total": total, "page": page, "size": size]
}

func mallProductDetailJSON(_ id: String,
                           title: String = "商品",
                           price: Int64 = 9_900,
                           images: [String] = ["https://cdn.example/1.webp", "https://cdn.example/2.webp"],
                           body: String? = "<p>详情</p>",
                           contentType: String = "text/html") -> [String: Any] {
    var payload: [String: Any] = [
        "productId": id,
        "title": title,
        "summary": "摘要",
        "price": price,
        "status": "ON_SALE",
        "images": images.map { mallImageJSON($0) }
    ]
    if let body = body {
        payload["detail"] = ["contentType": contentType, "body": body]
    }
    return payload
}

func mallCartItemJSON(_ id: String,
                      productId: String = "p-1",
                      title: String = "商品",
                      price: Int64 = 10_000,
                      quantity: Int = 2,
                      amount: Int64 = 20_000,
                      productStatus: String = "ON_SALE") -> [String: Any] {
    return [
        "itemId": id,
        "productId": productId,
        "title": title,
        "coverUrl": "https://cdn.example/cover.webp",
        "price": price,
        "amount": amount,
        "quantity": quantity,
        "productStatus": productStatus
    ]
}

func mallCartJSON(items: [[String: Any]], totalQuantity: Int, totalAmount: Int64) -> [String: Any] {
    return ["items": items, "totalQuantity": totalQuantity, "totalAmount": totalAmount]
}

func mallAddressJSON(_ id: String,
                     receiverName: String = "张三",
                     phone: String = "138****1234",
                     province: String = "北京市",
                     city: String = "北京市",
                     district: String = "朝阳区",
                     detailAddress: String = "某路 1 号",
                     tag: String? = "家",
                     isDefault: Bool = false) -> [String: Any] {
    var payload: [String: Any] = [
        "addressId": id,
        "receiverName": receiverName,
        "phone": phone,
        "province": province,
        "city": city,
        "district": district,
        "detailAddress": detailAddress,
        "isDefault": isDefault
    ]
    if let tag = tag { payload["tag"] = tag }
    return payload
}

func mallOrderJSON(_ id: String,
                   status: String = "PENDING_PAYMENT",
                   totalAmount: Int64 = 20_000,
                   receiverName: String? = "张三",
                   receiverPhone: String? = "138****1234",
                   receiverAddress: String? = "北京市 北京市 朝阳区 某路 1 号",
                   items: [[String: Any]] = [["productId": "p-1",
                                              "title": "商品",
                                              "price": 10_000,
                                              "quantity": 2,
                                              "amount": 20_000]]) -> [String: Any] {
    var payload: [String: Any] = [
        "orderId": id,
        "orderNo": "MO20261203174530123456",
        "status": status,
        "totalAmount": totalAmount,
        "items": items
    ]
    if let receiverName = receiverName { payload["receiverName"] = receiverName }
    if let receiverPhone = receiverPhone { payload["receiverPhone"] = receiverPhone }
    if let receiverAddress = receiverAddress { payload["receiverAddress"] = receiverAddress }
    return payload
}

// MARK: - 商城服务替身

/// 可编排的商城服务替身：每个方法可设置结果队列，并记录调用参数。
final class FakeMallService: MallServiceProtocol {

    struct ProductsCall: Equatable {
        let categoryCode: String?
        let keyword: String?
        let sort: MallProductSort
        let page: Int
        let size: Int
    }

    struct AddressCall {
        let addressId: String?
        let request: MallAddressRequest
    }

    struct OrderCall: Equatable {
        let itemIds: [String]
        let addressId: String?
    }

    var channelsResult: Result<[MallChannel], MallFailure> = .success([])
    var bannersResult: Result<[MallBanner], MallFailure> = .success([])
    var categoriesResult: Result<[MallCategory], MallFailure> = .success([])
    var topicsResult: Result<[MallTopic], MallFailure> = .success([])
    var topicDetailResult: Result<MallTopicDetail, MallFailure> = .failure(.contentUnavailable)
    var productDetailResult: Result<MallProductDetail, MallFailure> = .failure(.contentUnavailable)
    var addressesResult: Result<[MallAddress], MallFailure> = .success([])
    var createAddressResult: Result<MallAddress, MallFailure> = .failure(.invalidResponse)
    var updateAddressResult: Result<MallAddress, MallFailure> = .failure(.invalidResponse)
    var deleteAddressResult: Result<MallAddressDeleteResult, MallFailure> = .success(MallAddressDeleteResult())
    var setDefaultAddressResult: Result<MallAddress, MallFailure> = .failure(.invalidResponse)
    var createOrderResult: Result<MallOrder, MallFailure> = .failure(.invalidResponse)
    var payOrderResult: Result<MallOrder, MallFailure> = .failure(.invalidResponse)
    var cancelOrderResult: Result<MallOrder, MallFailure> = .failure(.invalidResponse)
    var orderDetailResult: Result<MallOrder, MallFailure> = .failure(.orderNotFound)

    var productsResults: [Result<MallPageResult<MallProductSummary>, MallFailure>] = []
    var recommendResults: [Result<MallPageResult<MallRecommendSlot>, MallFailure>] = []
    var ordersResults: [Result<MallPageResult<MallOrder>, MallFailure>] = []
    var cartResults: [Result<MallCart, MallFailure>] = []
    var addCartResults: [Result<MallCart, MallFailure>] = []
    var updateCartResults: [Result<MallCart, MallFailure>] = []
    var removeCartResults: [Result<MallCart, MallFailure>] = []

    private(set) var channelsCallCount = 0
    private(set) var productCalls: [ProductsCall] = []
    private(set) var recommendCalls: [(page: Int, size: Int)] = []
    private(set) var cartCallCount = 0
    private(set) var addCartCalls: [(productId: String, quantity: Int)] = []
    private(set) var updateCartCalls: [(itemId: String, quantity: Int)] = []
    private(set) var removeCartCalls: [String] = []
    private(set) var createAddressCalls: [MallAddressRequest] = []
    private(set) var updateAddressCalls: [AddressCall] = []
    private(set) var deleteAddressCalls: [String] = []
    private(set) var setDefaultCalls: [String] = []
    private(set) var createOrderCalls: [OrderCall] = []
    /// 挂起下单回调，用于断言「提交期间重复触发只发一次请求」
    var holdCreateOrder = false
    private var heldCreateOrder: [(Result<MallOrder, MallFailure>) -> Void] = []
    private(set) var payOrderCalls: [String] = []
    private(set) var cancelOrderCalls: [String] = []
    private(set) var orderCalls: [(page: Int, size: Int)] = []
    private(set) var orderDetailCalls: [String] = []

    func channels(completion: @escaping (Result<[MallChannel], MallFailure>) -> Void) {
        channelsCallCount += 1
        completion(channelsResult)
    }

    func banners(completion: @escaping (Result<[MallBanner], MallFailure>) -> Void) {
        completion(bannersResult)
    }

    func categories(completion: @escaping (Result<[MallCategory], MallFailure>) -> Void) {
        completion(categoriesResult)
    }

    func products(categoryCode: String?,
                  keyword: String?,
                  sort: MallProductSort,
                  page: Int,
                  size: Int,
                  completion: @escaping (Result<MallPageResult<MallProductSummary>, MallFailure>) -> Void) {
        productCalls.append(ProductsCall(categoryCode: categoryCode, keyword: keyword, sort: sort, page: page, size: size))
        if productsResults.isEmpty {
            completion(.success(MallPageResult()))
        } else {
            completion(productsResults.removeFirst())
        }
    }

    func recommendProducts(page: Int,
                           size: Int,
                           completion: @escaping (Result<MallPageResult<MallRecommendSlot>, MallFailure>) -> Void) {
        recommendCalls.append((page, size))
        if recommendResults.isEmpty {
            completion(.success(MallPageResult()))
        } else {
            completion(recommendResults.removeFirst())
        }
    }

    func topics(completion: @escaping (Result<[MallTopic], MallFailure>) -> Void) {
        completion(topicsResult)
    }

    func topicDetail(topicId: String, completion: @escaping (Result<MallTopicDetail, MallFailure>) -> Void) {
        completion(topicDetailResult)
    }

    func productDetail(productId: String, completion: @escaping (Result<MallProductDetail, MallFailure>) -> Void) {
        completion(productDetailResult)
    }

    func cart(completion: @escaping (Result<MallCart, MallFailure>) -> Void) {
        cartCallCount += 1
        if cartResults.isEmpty {
            completion(.success(MallCart()))
        } else {
            completion(cartResults.removeFirst())
        }
    }

    func addToCart(productId: String,
                   quantity: Int,
                   completion: @escaping (Result<MallCart, MallFailure>) -> Void) {
        addCartCalls.append((productId, quantity))
        if addCartResults.isEmpty {
            completion(.success(MallCart()))
        } else {
            completion(addCartResults.removeFirst())
        }
    }

    func updateCartQuantity(itemId: String,
                            quantity: Int,
                            completion: @escaping (Result<MallCart, MallFailure>) -> Void) {
        updateCartCalls.append((itemId, quantity))
        if updateCartResults.isEmpty {
            completion(.success(MallCart()))
        } else {
            completion(updateCartResults.removeFirst())
        }
    }

    func removeCartItem(itemId: String, completion: @escaping (Result<MallCart, MallFailure>) -> Void) {
        removeCartCalls.append(itemId)
        if removeCartResults.isEmpty {
            completion(.success(MallCart()))
        } else {
            completion(removeCartResults.removeFirst())
        }
    }

    func addresses(completion: @escaping (Result<[MallAddress], MallFailure>) -> Void) {
        completion(addressesResult)
    }

    func createAddress(_ request: MallAddressRequest,
                       completion: @escaping (Result<MallAddress, MallFailure>) -> Void) {
        createAddressCalls.append(request)
        completion(createAddressResult)
    }

    func updateAddress(addressId: String,
                       request: MallAddressRequest,
                       completion: @escaping (Result<MallAddress, MallFailure>) -> Void) {
        updateAddressCalls.append(AddressCall(addressId: addressId, request: request))
        completion(updateAddressResult)
    }

    func deleteAddress(addressId: String,
                       completion: @escaping (Result<MallAddressDeleteResult, MallFailure>) -> Void) {
        deleteAddressCalls.append(addressId)
        completion(deleteAddressResult)
    }

    func setDefaultAddress(addressId: String,
                           completion: @escaping (Result<MallAddress, MallFailure>) -> Void) {
        setDefaultCalls.append(addressId)
        completion(setDefaultAddressResult)
    }

    func createOrder(itemIds: [String],
                     addressId: String?,
                     completion: @escaping (Result<MallOrder, MallFailure>) -> Void) {
        createOrderCalls.append(OrderCall(itemIds: itemIds, addressId: addressId))
        if holdCreateOrder {
            heldCreateOrder.append(completion)
            return
        }
        completion(createOrderResult)
    }

    func releaseCreateOrder() {
        let pending = heldCreateOrder
        heldCreateOrder = []
        holdCreateOrder = false
        pending.forEach { $0(createOrderResult) }
    }

    func payOrder(orderId: String, completion: @escaping (Result<MallOrder, MallFailure>) -> Void) {
        payOrderCalls.append(orderId)
        completion(payOrderResult)
    }

    func cancelOrder(orderId: String, completion: @escaping (Result<MallOrder, MallFailure>) -> Void) {
        cancelOrderCalls.append(orderId)
        completion(cancelOrderResult)
    }

    func orders(page: Int,
                size: Int,
                completion: @escaping (Result<MallPageResult<MallOrder>, MallFailure>) -> Void) {
        orderCalls.append((page, size))
        if ordersResults.isEmpty {
            completion(.success(MallPageResult()))
        } else {
            completion(ordersResults.removeFirst())
        }
    }

    func orderDetail(orderId: String, completion: @escaping (Result<MallOrder, MallFailure>) -> Void) {
        orderDetailCalls.append(orderId)
        completion(orderDetailResult)
    }
}

// MARK: - 登录门禁替身

final class MallFakeLoginGate: LoginGateProviding {
    var isLoggedIn: Bool = false
    let subject = CurrentValueSubject<Bool, Never>(false)

    var loginState: AnyPublisher<Bool, Never> { subject.eraseToAnyPublisher() }

    func send(_ loggedIn: Bool) {
        isLoggedIn = loggedIn
        subject.send(loggedIn)
    }
}

// MARK: - 解码小工具

func decodeMall<T: Decodable>(_ type: T.Type, from payload: Any) -> T {
    return try! JSONDecoder().decode(type, from: mallJSON(payload))
}
