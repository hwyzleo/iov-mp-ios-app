//
//  MallBean.swift
//  iov
//
//  Created by CR IOS-APP-DSN-CR-018 on 2026/12/03.
//

import Foundation

// MARK: - 频道 / 轮播 / 类目

/// 商城频道（GET /api/mobile/mall/v1/channels）
struct MallChannel: Codable {
    var channelCode: String?
    var name: String?
    var sortNo: Int?
    var status: String?
}

/// 图片素材（商品多图 / 轮播 / 专题）
struct MallImage: Codable {
    var url: String?
    var width: Int?
    var height: Int?
    var mime: String?
    var size: Int64?
}

/// 跳转目标（轮播等）：type = PRODUCT / TOPIC / H5 / NATIVE
struct MallTarget: Codable {
    var type: String?
    var refId: String?
    var url: String?
    var routeCode: String?
    var params: String?
}

/// 广告轮播图（GET /api/mobile/mall/v1/banners）
struct MallBanner: Codable {
    var bannerId: String?
    var title: String?
    var image: MallImage?
    var target: MallTarget?
    var sortNo: Int?
    @FlexibleTimestamp var startAt: Int64?
    @FlexibleTimestamp var endAt: Int64?
}

/// 两级类目（GET /api/mobile/mall/v1/categories）
struct MallCategory: Codable {
    var categoryId: String?
    var categoryCode: String?
    var name: String?
    var parentId: String?
    var level: Int?
    var sortNo: Int?
    var children: [MallCategory]?
}

// MARK: - 商品

/// 商品摘要（列表 / 推荐位 / 专题内）
struct MallProductSummary: Codable {
    var productId: String?
    var title: String?
    var summary: String?
    /// 单位：分
    var price: Int64?
    /// 单位：分（划线价，可空）
    var originalPrice: Int64?
    var coverUrl: String?
    var status: String?
    var sortNo: Int?
}

/// 推荐位条目（GET /api/mobile/mall/v1/recommend/products）
struct MallRecommendSlot: Codable {
    var slotId: String?
    var productId: String?
    var sortNo: Int?
    var status: String?
    var product: MallProductSummary?
}

/// 商品富文本详情
struct MallProductDetailBody: Codable {
    var contentType: String?
    var body: String?
}

/// 商品详情（GET /api/mobile/mall/v1/products/{productId}）
struct MallProductDetail: Codable {
    var productId: String?
    var title: String?
    var summary: String?
    /// 单位：分
    var price: Int64?
    /// 单位：分
    var originalPrice: Int64?
    var status: String?
    var sortNo: Int?
    var images: [MallImage]?
    var detail: MallProductDetailBody?
    @FlexibleTimestamp var createdAt: Int64?
    @FlexibleTimestamp var updatedAt: Int64?
}

/// 专题（GET /api/mobile/mall/v1/topics）
struct MallTopic: Codable {
    var topicId: String?
    var name: String?
    var summary: String?
    var image: MallImage?
    var sortNo: Int?
    var status: String?
}

/// 专题详情（GET /api/mobile/mall/v1/topics/{topicId}）
struct MallTopicDetail: Codable {
    var topicId: String?
    var name: String?
    var summary: String?
    var image: MallImage?
    var sortNo: Int?
    var products: [MallProductSummary]?
}

/// 物理分页
struct MallPageResult<Item: Codable>: Codable {
    var items: [Item]?
    var total: Int64?
    var page: Int?
    var size: Int?
}

// MARK: - 购物车

struct MallCartItem: Codable {
    var itemId: String?
    var productId: String?
    var title: String?
    var coverUrl: String?
    /// 单位：分
    var price: Int64?
    /// 单位：分
    var originalPrice: Int64?
    var productStatus: String?
    var quantity: Int?
    /// 单位：分
    var amount: Int64?
    @FlexibleTimestamp var createdAt: Int64?
    @FlexibleTimestamp var updatedAt: Int64?
}

struct MallCart: Codable {
    var items: [MallCartItem]?
    var totalQuantity: Int?
    /// 单位：分
    var totalAmount: Int64?
}

struct MallCartAddRequest: Codable {
    var productId: String
    var quantity: Int
}

struct MallCartQuantityRequest: Codable {
    var quantity: Int
}

// MARK: - 收货地址

struct MallAddress: Codable {
    var addressId: String?
    var receiverName: String?
    /// 服务端已脱敏（如 138****1234）
    var phone: String?
    var province: String?
    var city: String?
    var district: String?
    var detailAddress: String?
    var tag: String?
    var isDefault: Bool?
    @FlexibleTimestamp var createdAt: Int64?
    @FlexibleTimestamp var updatedAt: Int64?
}

struct MallAddressDeleteResult: Codable {
    var addressId: String?
    var hasDefault: Bool?
}

struct MallAddressRequest: Codable {
    var receiverName: String
    var phone: String
    var province: String
    var city: String
    var district: String
    var detailAddress: String
    var tag: String?
    var isDefault: Bool?
}

// MARK: - 订单

struct MallOrderItem: Codable {
    var productId: String?
    var title: String?
    /// 单位：分
    var price: Int64?
    var quantity: Int?
    /// 单位：分
    var amount: Int64?
}

struct MallOrder: Codable {
    var orderId: String?
    var orderNo: String?
    var userId: String?
    var status: String?
    /// 单位：分
    var totalAmount: Int64?
    var receiverName: String?
    var receiverPhone: String?
    var receiverAddress: String?
    var addressSourceId: String?
    @FlexibleTimestamp var createdAt: Int64?
    @FlexibleTimestamp var paidAt: Int64?
    @FlexibleTimestamp var finishedAt: Int64?
    @FlexibleTimestamp var cancelledAt: Int64?
    var items: [MallOrderItem]?
}

struct MallCreateOrderRequest: Codable {
    var itemIds: [String]
    var addressId: String?
}

// MARK: - 枚举

/// 商品排序（GET /products 的 sort 参数）
enum MallProductSort: String, CaseIterable, Identifiable {
    case `default` = "sort_no"
    case priceAsc = "price_asc"
    case priceDesc = "price_desc"

    var id: String { rawValue }

    /// 服务端值（默认排序显式传 sort_no，后端同时接受 default）
    var serverValue: String { rawValue }

    var titleKey: String {
        switch self {
        case .default: return "mall_sort_default"
        case .priceAsc: return "mall_sort_price_asc"
        case .priceDesc: return "mall_sort_price_desc"
        }
    }

    static func parse(_ raw: String?) -> MallProductSort {
        guard let raw = raw else { return .default }
        return MallProductSort(rawValue: raw) ?? .default
    }
}

/// 订单状态（服务端状态机唯一权威）
enum MallOrderStatus: Equatable {
    case pendingPayment
    case paid
    case finished
    case cancelled
    case unknown(raw: String)

    static func parse(_ raw: String?) -> MallOrderStatus {
        switch (raw ?? "").uppercased() {
        case "PENDING_PAYMENT": return .pendingPayment
        case "PAID": return .paid
        case "FINISHED": return .finished
        case "CANCELLED": return .cancelled
        default: return .unknown(raw: raw ?? "-")
        }
    }

    var titleKey: String {
        switch self {
        case .pendingPayment: return "mall_order_status_pending_payment"
        case .paid: return "mall_order_status_paid"
        case .finished: return "mall_order_status_finished"
        case .cancelled: return "mall_order_status_cancelled"
        case .unknown: return "mall_order_status_unknown"
        }
    }

    var canPay: Bool { self == .pendingPayment }
    var canCancel: Bool { self == .pendingPayment }
}
