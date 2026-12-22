//
//  MallAPI.swift
//  iov
//
//  Created by CR IOS-APP-DSN-CR-036 on 2026/12/22.
//

import Foundation
import Alamofire

/// 商城域端点（IOS-APP-DSN-CR-036）
enum MallEndpoint: APIEndpoint {
    case channels
    case banners
    case categories
    case products(categoryCode: String?, keyword: String?, sort: MallProductSort, page: Int, size: Int)
    case recommendProducts(page: Int, size: Int)
    case topics
    case topicDetail(topicId: String)
    case productDetail(productId: String)
    case cart
    case addCartItem(productId: String, quantity: Int)
    case updateCartQuantity(itemId: String, quantity: Int)
    case removeCartItem(itemId: String)
    case addresses
    case createAddress(MallAddressRequest)
    case updateAddress(addressId: String, request: MallAddressRequest)
    case deleteAddress(addressId: String)
    case setDefaultAddress(addressId: String)
    case createOrder(itemIds: [String], addressId: String?)
    case payOrder(orderId: String)
    case cancelOrder(orderId: String)
    case orders(page: Int, size: Int)
    case orderDetail(orderId: String)

    var path: String {
        switch self {
        case .channels: return MallAPI.mallBasePath + "/channels"
        case .banners: return MallAPI.mallBasePath + "/banners"
        case .categories: return MallAPI.mallBasePath + "/categories"
        case .products: return MallAPI.mallBasePath + "/products"
        case .recommendProducts: return MallAPI.mallBasePath + "/recommend/products"
        case .topics: return MallAPI.mallBasePath + "/topics"
        case let .topicDetail(topicId):
            return MallAPI.mallBasePath + "/topics/" + APIPath.encodePathComponent(topicId)
        case let .productDetail(productId):
            return MallAPI.mallBasePath + "/products/" + APIPath.encodePathComponent(productId)
        case .cart: return MallAPI.mallBasePath + "/cart"
        case .addCartItem: return MallAPI.mallBasePath + "/cart/items"
        case let .updateCartQuantity(itemId, _):
            return MallAPI.mallBasePath + "/cart/items/" + APIPath.encodePathComponent(itemId)
        case let .removeCartItem(itemId):
            return MallAPI.mallBasePath + "/cart/items/" + APIPath.encodePathComponent(itemId)
        case .addresses: return MallAPI.mallBasePath + "/addresses"
        case .createAddress: return MallAPI.mallBasePath + "/addresses"
        case let .updateAddress(addressId, _):
            return MallAPI.mallBasePath + "/addresses/" + APIPath.encodePathComponent(addressId)
        case let .deleteAddress(addressId):
            return MallAPI.mallBasePath + "/addresses/" + APIPath.encodePathComponent(addressId)
        case let .setDefaultAddress(addressId):
            return MallAPI.mallBasePath + "/addresses/" + APIPath.encodePathComponent(addressId) + "/default"
        case .createOrder: return MallAPI.mallBasePath + "/orders"
        case let .payOrder(orderId):
            return MallAPI.mallBasePath + "/orders/" + APIPath.encodePathComponent(orderId) + "/action/pay"
        case let .cancelOrder(orderId):
            return MallAPI.mallBasePath + "/orders/" + APIPath.encodePathComponent(orderId) + "/action/cancel"
        case .orders: return MallAPI.mallBasePath + "/orders"
        case let .orderDetail(orderId):
            return MallAPI.mallBasePath + "/orders/" + APIPath.encodePathComponent(orderId)
        }
    }

    var method: APIHTTPMethod {
        switch self {
        case .channels, .banners, .categories, .products, .recommendProducts, .topics,
             .topicDetail, .productDetail, .cart, .addresses, .orders, .orderDetail:
            return .get
        case .updateCartQuantity, .updateAddress:
            return .put
        case .removeCartItem, .deleteAddress:
            return .delete
        case .addCartItem, .createAddress, .setDefaultAddress, .createOrder, .payOrder, .cancelOrder:
            return .post
        }
    }

    var parameters: Parameters {
        switch self {
        case .channels, .banners, .categories, .topics, .topicDetail, .productDetail,
             .cart, .removeCartItem, .addresses, .deleteAddress, .setDefaultAddress,
             .payOrder, .cancelOrder, .orderDetail:
            return [:]
        case let .products(categoryCode, keyword, sort, page, size):
            var parameters: Parameters = ["page": page, "size": size, "sort": sort.serverValue]
            if let categoryCode = categoryCode, !categoryCode.isEmpty {
                parameters["categoryCode"] = categoryCode
            }
            if let keyword = keyword?.trimmingCharacters(in: .whitespacesAndNewlines), !keyword.isEmpty {
                parameters["keyword"] = keyword
            }
            return parameters
        case let .recommendProducts(page, size):
            return ["page": page, "size": size]
        case let .addCartItem(productId, quantity):
            let request = MallCartAddRequest(productId: productId, quantity: quantity)
            return TspManager.model2Dic(request) ?? [:]
        case let .updateCartQuantity(_, quantity):
            let request = MallCartQuantityRequest(quantity: quantity)
            return TspManager.model2Dic(request) ?? [:]
        case let .createAddress(request):
            return TspManager.model2Dic(request) ?? [:]
        case let .updateAddress(_, request):
            return TspManager.model2Dic(request) ?? [:]
        case let .createOrder(itemIds, addressId):
            let request = MallCreateOrderRequest(itemIds: itemIds, addressId: addressId)
            return TspManager.model2Dic(request) ?? [:]
        case let .orders(page, size):
            return ["page": page, "size": size]
        }
    }

    var logResponseBody: Bool { false }
}

/// 商城域 API 客户端（23 个接口）
struct MallAPI {

    static let mallBasePath = "/api/mobile/mall/v1"

    private let client: any APIClientProtocol

    init(client: any APIClientProtocol = AppDependencies.shared.apiClient) {
        self.client = client
    }

    /// 频道
    func mallChannels() async -> Result<TspResponse<[MallChannel]>, Error> {
        await client.request(MallEndpoint.channels, as: TspResponse<[MallChannel]>.self)
    }

    /// 轮播
    func mallBanners() async -> Result<TspResponse<[MallBanner]>, Error> {
        await client.request(MallEndpoint.banners, as: TspResponse<[MallBanner]>.self)
    }

    /// 两级类目树
    func mallCategories() async -> Result<TspResponse<[MallCategory]>, Error> {
        await client.request(MallEndpoint.categories, as: TspResponse<[MallCategory]>.self)
    }

    /// 在售商品列表（物理分页）
    func mallProducts(categoryCode: String?,
                      keyword: String?,
                      sort: MallProductSort,
                      page: Int,
                      size: Int) async -> Result<TspResponse<MallPageResult<MallProductSummary>>, Error> {
        await client.request(MallEndpoint.products(categoryCode: categoryCode,
                                                keyword: keyword,
                                                sort: sort,
                                                page: page,
                                                size: size),
                          as: TspResponse<MallPageResult<MallProductSummary>>.self)
    }

    /// 推荐位商品（仅启用且商品在售）
    func mallRecommendProducts(page: Int,
                               size: Int) async -> Result<TspResponse<MallPageResult<MallRecommendSlot>>, Error> {
        await client.request(MallEndpoint.recommendProducts(page: page, size: size),
                          as: TspResponse<MallPageResult<MallRecommendSlot>>.self)
    }

    /// 专题列表
    func mallTopics() async -> Result<TspResponse<[MallTopic]>, Error> {
        await client.request(MallEndpoint.topics, as: TspResponse<[MallTopic]>.self)
    }

    /// 专题详情
    func mallTopicDetail(topicId: String) async -> Result<TspResponse<MallTopicDetail>, Error> {
        await client.request(MallEndpoint.topicDetail(topicId: topicId), as: TspResponse<MallTopicDetail>.self)
    }

    /// 商品详情（含多图与富文本）
    func mallProductDetail(productId: String) async -> Result<TspResponse<MallProductDetail>, Error> {
        await client.request(MallEndpoint.productDetail(productId: productId), as: TspResponse<MallProductDetail>.self)
    }

    /// 当前用户购物车
    func mallCart() async -> Result<TspResponse<MallCart>, Error> {
        await client.request(MallEndpoint.cart, as: TspResponse<MallCart>.self)
    }

    /// 加购（同商品累加数量）
    func mallAddCartItem(productId: String, quantity: Int) async -> Result<TspResponse<MallCart>, Error> {
        await client.request(MallEndpoint.addCartItem(productId: productId, quantity: quantity),
                          as: TspResponse<MallCart>.self)
    }

    /// 修改数量（绝对数量）
    func mallUpdateCartQuantity(itemId: String, quantity: Int) async -> Result<TspResponse<MallCart>, Error> {
        await client.request(MallEndpoint.updateCartQuantity(itemId: itemId, quantity: quantity),
                          as: TspResponse<MallCart>.self)
    }

    /// 移除条目
    func mallRemoveCartItem(itemId: String) async -> Result<TspResponse<MallCart>, Error> {
        await client.request(MallEndpoint.removeCartItem(itemId: itemId), as: TspResponse<MallCart>.self)
    }

    /// 地址列表（默认在前，手机号脱敏）
    func mallAddresses() async -> Result<TspResponse<[MallAddress]>, Error> {
        await client.request(MallEndpoint.addresses, as: TspResponse<[MallAddress]>.self)
    }

    /// 新增地址（首条自动默认）
    func mallCreateAddress(_ request: MallAddressRequest) async -> Result<TspResponse<MallAddress>, Error> {
        await client.request(MallEndpoint.createAddress(request), as: TspResponse<MallAddress>.self)
    }

    /// 修改地址
    func mallUpdateAddress(addressId: String, request: MallAddressRequest) async -> Result<TspResponse<MallAddress>, Error> {
        await client.request(MallEndpoint.updateAddress(addressId: addressId, request: request),
                          as: TspResponse<MallAddress>.self)
    }

    /// 删除地址（返回删除后是否仍存在默认地址）
    func mallDeleteAddress(addressId: String) async -> Result<TspResponse<MallAddressDeleteResult>, Error> {
        await client.request(MallEndpoint.deleteAddress(addressId: addressId),
                          as: TspResponse<MallAddressDeleteResult>.self)
    }

    /// 设为默认地址
    func mallSetDefaultAddress(addressId: String) async -> Result<TspResponse<MallAddress>, Error> {
        await client.request(MallEndpoint.setDefaultAddress(addressId: addressId), as: TspResponse<MallAddress>.self)
    }

    /// 下单（勾选购物车条目 + 可选地址）
    func mallCreateOrder(itemIds: [String], addressId: String?) async -> Result<TspResponse<MallOrder>, Error> {
        await client.request(MallEndpoint.createOrder(itemIds: itemIds, addressId: addressId),
                          as: TspResponse<MallOrder>.self)
    }

    /// 模拟支付
    func mallPayOrder(orderId: String) async -> Result<TspResponse<MallOrder>, Error> {
        await client.request(MallEndpoint.payOrder(orderId: orderId), as: TspResponse<MallOrder>.self)
    }

    /// 取消待支付订单
    func mallCancelOrder(orderId: String) async -> Result<TspResponse<MallOrder>, Error> {
        await client.request(MallEndpoint.cancelOrder(orderId: orderId), as: TspResponse<MallOrder>.self)
    }

    /// 我的订单分页
    func mallOrders(page: Int, size: Int) async -> Result<TspResponse<MallPageResult<MallOrder>>, Error> {
        await client.request(MallEndpoint.orders(page: page, size: size),
                          as: TspResponse<MallPageResult<MallOrder>>.self)
    }

    /// 我的订单详情
    func mallOrderDetail(orderId: String) async -> Result<TspResponse<MallOrder>, Error> {
        await client.request(MallEndpoint.orderDetail(orderId: orderId), as: TspResponse<MallOrder>.self)
    }
}
