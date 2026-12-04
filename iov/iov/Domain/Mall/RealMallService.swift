//
//  RealMallService.swift
//  iov
//
//  Created by CR IOS-APP-DSN-CR-018 on 2026/12/03.
//

import Foundation

/// 商城真实服务实现：唯一网络出口为 `TspApi`，失败统一映射为 `MallFailure`。
///
/// 不提供 mock 实现：云中断言「无 mock 成功路径」由源码扫描用例守护。
final class RealMallService: MallServiceProtocol {

    private let api: TspApi.Type

    init(api: TspApi.Type = TspApi.self) {
        self.api = api
    }

    // MARK: - 浏览

    func channels(completion: @escaping (Result<[MallChannel], MallFailure>) -> Void) {
        api.mallChannels { result in
            Self.handle(result, completion: completion)
        }
    }

    func banners(completion: @escaping (Result<[MallBanner], MallFailure>) -> Void) {
        api.mallBanners { result in
            Self.handle(result, completion: completion)
        }
    }

    func categories(completion: @escaping (Result<[MallCategory], MallFailure>) -> Void) {
        api.mallCategories { result in
            Self.handle(result, completion: completion)
        }
    }

    func products(categoryCode: String?,
                  keyword: String?,
                  sort: MallProductSort,
                  page: Int,
                  size: Int,
                  completion: @escaping (Result<MallPageResult<MallProductSummary>, MallFailure>) -> Void) {
        api.mallProducts(categoryCode: categoryCode,
                         keyword: keyword,
                         sort: sort,
                         page: max(page, 0),
                         size: min(max(size, 1), MallPaging.maxPageSize)) { result in
            Self.handle(result, completion: completion)
        }
    }

    func recommendProducts(page: Int,
                           size: Int,
                           completion: @escaping (Result<MallPageResult<MallRecommendSlot>, MallFailure>) -> Void) {
        api.mallRecommendProducts(page: max(page, 0),
                                  size: min(max(size, 1), MallPaging.maxPageSize)) { result in
            Self.handle(result, completion: completion)
        }
    }

    func topics(completion: @escaping (Result<[MallTopic], MallFailure>) -> Void) {
        api.mallTopics { result in
            Self.handle(result, completion: completion)
        }
    }

    func topicDetail(topicId: String, completion: @escaping (Result<MallTopicDetail, MallFailure>) -> Void) {
        api.mallTopicDetail(topicId: topicId) { result in
            Self.handle(result, completion: completion)
        }
    }

    func productDetail(productId: String, completion: @escaping (Result<MallProductDetail, MallFailure>) -> Void) {
        api.mallProductDetail(productId: productId) { result in
            Self.handle(result, completion: completion)
        }
    }

    // MARK: - 购物车

    func cart(completion: @escaping (Result<MallCart, MallFailure>) -> Void) {
        api.mallCart { result in
            Self.handle(result, completion: completion)
        }
    }

    func addToCart(productId: String,
                   quantity: Int,
                   completion: @escaping (Result<MallCart, MallFailure>) -> Void) {
        api.mallAddCartItem(productId: productId, quantity: max(quantity, 1)) { result in
            Self.handle(result, completion: completion)
        }
    }

    func updateCartQuantity(itemId: String,
                            quantity: Int,
                            completion: @escaping (Result<MallCart, MallFailure>) -> Void) {
        api.mallUpdateCartQuantity(itemId: itemId, quantity: max(quantity, 1)) { result in
            Self.handle(result, completion: completion)
        }
    }

    func removeCartItem(itemId: String, completion: @escaping (Result<MallCart, MallFailure>) -> Void) {
        api.mallRemoveCartItem(itemId: itemId) { result in
            Self.handle(result, completion: completion)
        }
    }

    // MARK: - 地址

    func addresses(completion: @escaping (Result<[MallAddress], MallFailure>) -> Void) {
        api.mallAddresses { result in
            Self.handle(result, completion: completion)
        }
    }

    func createAddress(_ request: MallAddressRequest,
                       completion: @escaping (Result<MallAddress, MallFailure>) -> Void) {
        api.mallCreateAddress(request) { result in
            Self.handle(result, completion: completion)
        }
    }

    func updateAddress(addressId: String,
                       request: MallAddressRequest,
                       completion: @escaping (Result<MallAddress, MallFailure>) -> Void) {
        api.mallUpdateAddress(addressId: addressId, request: request) { result in
            Self.handle(result, completion: completion)
        }
    }

    func deleteAddress(addressId: String,
                       completion: @escaping (Result<MallAddressDeleteResult, MallFailure>) -> Void) {
        api.mallDeleteAddress(addressId: addressId) { result in
            Self.handle(result, completion: completion)
        }
    }

    func setDefaultAddress(addressId: String,
                           completion: @escaping (Result<MallAddress, MallFailure>) -> Void) {
        api.mallSetDefaultAddress(addressId: addressId) { result in
            Self.handle(result, completion: completion)
        }
    }

    // MARK: - 订单

    func createOrder(itemIds: [String],
                     addressId: String?,
                     completion: @escaping (Result<MallOrder, MallFailure>) -> Void) {
        api.mallCreateOrder(itemIds: itemIds, addressId: addressId) { result in
            Self.handle(result, completion: completion)
        }
    }

    func payOrder(orderId: String, completion: @escaping (Result<MallOrder, MallFailure>) -> Void) {
        api.mallPayOrder(orderId: orderId) { result in
            Self.handle(result, completion: completion)
        }
    }

    func cancelOrder(orderId: String, completion: @escaping (Result<MallOrder, MallFailure>) -> Void) {
        api.mallCancelOrder(orderId: orderId) { result in
            Self.handle(result, completion: completion)
        }
    }

    func orders(page: Int,
                size: Int,
                completion: @escaping (Result<MallPageResult<MallOrder>, MallFailure>) -> Void) {
        api.mallOrders(page: max(page, 0),
                       size: min(max(size, 1), MallPaging.maxPageSize)) { result in
            Self.handle(result, completion: completion)
        }
    }

    func orderDetail(orderId: String, completion: @escaping (Result<MallOrder, MallFailure>) -> Void) {
        api.mallOrderDetail(orderId: orderId) { result in
            Self.handle(result, completion: completion)
        }
    }

    // MARK: - 统一解包

    /// `TspResponse<T>` → `T`，成功但缺 `data` 视为响应异常（不得当作空成功）
    static func handle<T>(_ result: Result<TspResponse<T>, Error>,
                          completion: (Result<T, MallFailure>) -> Void) {
        switch result {
        case let .success(response):
            if response.isSuccess {
                guard let data = response.data else {
                    completion(.failure(.invalidResponse))
                    return
                }
                completion(.success(data))
            } else {
                completion(.failure(MallFailure.from(code: response.code, message: response.message)))
            }
        case let .failure(error):
            completion(.failure(MallFailure.from(error: error)))
        }
    }
}
