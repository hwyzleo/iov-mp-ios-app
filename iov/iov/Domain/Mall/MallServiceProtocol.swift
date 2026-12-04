//
//  MallServiceProtocol.swift
//  iov
//
//  Created by CR IOS-APP-DSN-CR-018 on 2026/12/03.
//

import Foundation

/// 商城服务（MKT-MALL 手机端契约 `/api/mobile/mall/v1`）。
///
/// 只保留 Protocol + Real：**不提供 mock 成功实现**，避免「假商城」回流。
/// 所有失败统一为 `MallFailure`，页面不接触网络细节与业务码字符串。
protocol MallServiceProtocol {

    // 浏览（免登录）
    func channels(completion: @escaping (Result<[MallChannel], MallFailure>) -> Void)
    func banners(completion: @escaping (Result<[MallBanner], MallFailure>) -> Void)
    func categories(completion: @escaping (Result<[MallCategory], MallFailure>) -> Void)
    func products(categoryCode: String?,
                  keyword: String?,
                  sort: MallProductSort,
                  page: Int,
                  size: Int,
                  completion: @escaping (Result<MallPageResult<MallProductSummary>, MallFailure>) -> Void)
    func recommendProducts(page: Int,
                           size: Int,
                           completion: @escaping (Result<MallPageResult<MallRecommendSlot>, MallFailure>) -> Void)
    func topics(completion: @escaping (Result<[MallTopic], MallFailure>) -> Void)
    func topicDetail(topicId: String, completion: @escaping (Result<MallTopicDetail, MallFailure>) -> Void)
    func productDetail(productId: String, completion: @escaping (Result<MallProductDetail, MallFailure>) -> Void)

    // 购物车（登录）
    func cart(completion: @escaping (Result<MallCart, MallFailure>) -> Void)
    func addToCart(productId: String,
                   quantity: Int,
                   completion: @escaping (Result<MallCart, MallFailure>) -> Void)
    func updateCartQuantity(itemId: String,
                            quantity: Int,
                            completion: @escaping (Result<MallCart, MallFailure>) -> Void)
    func removeCartItem(itemId: String, completion: @escaping (Result<MallCart, MallFailure>) -> Void)

    // 收货地址（登录）
    func addresses(completion: @escaping (Result<[MallAddress], MallFailure>) -> Void)
    func createAddress(_ request: MallAddressRequest,
                       completion: @escaping (Result<MallAddress, MallFailure>) -> Void)
    func updateAddress(addressId: String,
                       request: MallAddressRequest,
                       completion: @escaping (Result<MallAddress, MallFailure>) -> Void)
    func deleteAddress(addressId: String,
                       completion: @escaping (Result<MallAddressDeleteResult, MallFailure>) -> Void)
    func setDefaultAddress(addressId: String,
                           completion: @escaping (Result<MallAddress, MallFailure>) -> Void)

    // 订单（登录）
    func createOrder(itemIds: [String],
                     addressId: String?,
                     completion: @escaping (Result<MallOrder, MallFailure>) -> Void)
    func payOrder(orderId: String, completion: @escaping (Result<MallOrder, MallFailure>) -> Void)
    func cancelOrder(orderId: String, completion: @escaping (Result<MallOrder, MallFailure>) -> Void)
    func orders(page: Int,
                size: Int,
                completion: @escaping (Result<MallPageResult<MallOrder>, MallFailure>) -> Void)
    func orderDetail(orderId: String, completion: @escaping (Result<MallOrder, MallFailure>) -> Void)
}

/// 分页常量（服务端 page 从 0 开始、size ≤ 50）
enum MallPaging {
    static let firstPage = 0
    static let pageSize = 10
    static let maxPageSize = 50
}

/// 登录门禁（复用既有 `LoginGateProviding`，购物车/订单/地址前置校验）。
enum MallLoginGate {
    static var provider: LoginGateProviding = AppLoginGate.shared
    static var isLoggedIn: Bool { provider.isLoggedIn }
}
