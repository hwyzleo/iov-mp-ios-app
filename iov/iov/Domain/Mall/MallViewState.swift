//
//  MallViewState.swift
//  iov
//
//  Created by CR IOS-APP-DSN-CR-018 on 2026/12/03.
//

import Foundation

// MARK: - 目标

/// 类型化跳转目标（轮播等）：未知类型一律 `.invalid`，由页面展示不可用，不做猜测。
enum MallTargetViewState: Equatable {
    case product(String)
    case topic(String)
    case h5(URL)
    case native(routeCode: String, params: String?)
    case invalid
}

// MARK: - 频道 / 轮播 / 类目 / 专题

struct MallChannelViewState: Equatable, Identifiable {
    let code: String
    let name: String

    var id: String { code }

    var isRecommend: Bool { code.uppercased() == "RECOMMEND" }
    var isCategory: Bool { code.uppercased() == "CATEGORY" }
}

struct MallBannerViewState: Equatable, Identifiable {
    let id: String
    let title: String?
    let imageURL: URL?
    let target: MallTargetViewState
}

struct MallCategoryViewState: Equatable, Identifiable {
    let code: String
    let name: String
    let children: [MallCategoryViewState]

    var id: String { code }
}

struct MallTopicViewState: Equatable, Identifiable {
    let id: String
    let name: String
    let summary: String?
    let imageURL: URL?
}

struct MallTopicDetailViewState: Equatable {
    let topicId: String
    let name: String
    let summary: String?
    let imageURL: URL?
    let products: [MallProductViewState]
}

// MARK: - 商品

struct MallProductViewState: Equatable, Identifiable {
    let id: String
    let title: String
    let summary: String?
    let priceFen: Int64?
    let originalPriceFen: Int64?
    let coverURL: URL?

    var priceText: String? { MallMoney.display(fen: priceFen) }
    var originalPriceText: String? { MallMoney.display(fen: originalPriceFen) }

    /// 原价必须大于现价才展示（避免划线价等于现价的噪声）
    var showsOriginalPrice: Bool {
        guard let original = originalPriceFen, let price = priceFen else { return false }
        return original > price
    }
}

struct MallProductDetailViewState: Equatable {
    let productId: String
    let title: String
    let summary: String?
    let priceFen: Int64?
    let originalPriceFen: Int64?
    let imageURLs: [URL]
    /// 官方已清洗 HTML（只读渲染）；无正文时为 nil
    let bodyHTML: String?
    /// 正文降级纯文本（HTML 渲染失败时展示）
    let bodyText: String?

    var priceText: String? { MallMoney.display(fen: priceFen) }
    var originalPriceText: String? { MallMoney.display(fen: originalPriceFen) }
    var showsOriginalPrice: Bool {
        guard let original = originalPriceFen, let price = priceFen else { return false }
        return original > price
    }
    var hasBody: Bool { !(bodyHTML ?? "").isEmpty || !(bodyText ?? "").isEmpty }
}

// MARK: - 购物车

struct MallCartItemViewState: Equatable, Identifiable {
    let itemId: String
    let productId: String
    let title: String
    let coverURL: URL?
    let priceFen: Int64?
    /// 服务端金额快照（分）
    let amountFen: Int64?
    let quantity: Int
    /// 商品是否仍在售（下架仍可展示，结算时服务端拒绝 → 106005）
    let isOnSale: Bool

    var id: String { itemId }
    var priceText: String? { MallMoney.display(fen: priceFen) }
    var amountText: String? { MallMoney.display(fen: amountFen) }
}

struct MallCartViewState: Equatable {
    let items: [MallCartItemViewState]
    let totalQuantity: Int
    let totalAmountFen: Int64?

    static let empty = MallCartViewState(items: [], totalQuantity: 0, totalAmountFen: nil)

    var isEmpty: Bool { items.isEmpty }
    var totalAmountText: String? { MallMoney.display(fen: totalAmountFen) }
}

// MARK: - 收货地址

struct MallAddressViewState: Equatable, Identifiable {
    let addressId: String
    let receiverName: String
    /// 服务端已脱敏
    let phone: String
    let province: String
    let city: String
    let district: String
    let detailAddress: String
    let tag: String?
    let isDefault: Bool

    var id: String { addressId }

    var regionText: String {
        [province, city, district].filter { !$0.isEmpty }.joined(separator: " ")
    }

    var fullAddress: String {
        let region = regionText
        return region.isEmpty ? detailAddress : region + " " + detailAddress
    }

    var displayTag: String? {
        let trimmed = (tag ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }
}

// MARK: - 订单

struct MallOrderItemViewState: Equatable, Identifiable {
    let productId: String
    let title: String
    let priceFen: Int64?
    let quantity: Int
    let amountFen: Int64?

    var id: String { productId + "#" + title }

    var priceText: String? { MallMoney.display(fen: priceFen) }
    var amountText: String? { MallMoney.display(fen: amountFen) }
}

struct MallOrderViewState: Equatable, Identifiable {
    let orderId: String
    let orderNo: String
    let status: MallOrderStatus
    let totalAmountFen: Int64?
    let receiverName: String?
    let receiverPhone: String?
    let receiverAddress: String?
    let createdAt: Int64?
    let paidAt: Int64?
    let items: [MallOrderItemViewState]

    var id: String { orderId }
    var totalAmountText: String? { MallMoney.display(fen: totalAmountFen) }
    var itemQuantity: Int { items.reduce(0) { $0 + $1.quantity } }
    var hasAddressSnapshot: Bool {
        let name = (receiverName ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        let address = (receiverAddress ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        return !name.isEmpty || !address.isEmpty
    }
}

// MARK: - DTO → ViewState 映射（唯一实现，视图不得直接消费 DTO）

enum MallViewStateMapper {

    // MARK: 渠道 / 轮播 / 类目 / 专题

    static func channels(_ dtos: [MallChannel]) -> [MallChannelViewState] {
        dtos.compactMap { dto in
            guard let code = trimmed(dto.channelCode) else { return nil }
            return MallChannelViewState(code: code, name: trimmed(dto.name) ?? code)
        }
    }

    static func banners(_ dtos: [MallBanner]) -> [MallBannerViewState] {
        dtos.compactMap { dto in
            guard let id = trimmed(dto.bannerId) else { return nil }
            return MallBannerViewState(id: id,
                                       title: trimmed(dto.title),
                                       imageURL: secureURL(dto.image?.url),
                                       target: target(dto.target))
        }
    }

    static func categories(_ dtos: [MallCategory]) -> [MallCategoryViewState] {
        dtos.compactMap(category)
    }

    static func category(_ dto: MallCategory) -> MallCategoryViewState? {
        guard let code = trimmed(dto.categoryCode) else { return nil }
        let children = (dto.children ?? []).compactMap(category)
        return MallCategoryViewState(code: code,
                                     name: trimmed(dto.name) ?? code,
                                     children: children)
    }

    static func topics(_ dtos: [MallTopic]) -> [MallTopicViewState] {
        dtos.compactMap { dto in
            guard let id = trimmed(dto.topicId) else { return nil }
            return MallTopicViewState(id: id,
                                      name: trimmed(dto.name) ?? id,
                                      summary: trimmed(dto.summary),
                                      imageURL: secureURL(dto.image?.url))
        }
    }

    static func topicDetail(_ dto: MallTopicDetail) -> MallTopicDetailViewState? {
        guard let id = trimmed(dto.topicId) else { return nil }
        return MallTopicDetailViewState(topicId: id,
                                        name: trimmed(dto.name) ?? id,
                                        summary: trimmed(dto.summary),
                                        imageURL: secureURL(dto.image?.url),
                                        products: products(dto.products ?? []))
    }

    // MARK: 商品

    static func products(_ dtos: [MallProductSummary]) -> [MallProductViewState] {
        dtos.compactMap(product)
    }

    static func product(_ dto: MallProductSummary) -> MallProductViewState? {
        guard let id = trimmed(dto.productId) else { return nil }
        return MallProductViewState(id: id,
                                    title: trimmed(dto.title) ?? id,
                                    summary: trimmed(dto.summary),
                                    priceFen: dto.price,
                                    originalPriceFen: dto.originalPrice,
                                    coverURL: secureURL(dto.coverUrl))
    }

    static func recommendProducts(_ dtos: [MallRecommendSlot]) -> [MallProductViewState] {
        dtos.compactMap { slot in
            guard let summary = slot.product else { return nil }
            return product(summary)
        }
    }

    static func productDetail(_ dto: MallProductDetail) -> MallProductDetailViewState? {
        guard let id = trimmed(dto.productId) else { return nil }
        let images = (dto.images ?? []).compactMap { secureURL($0.url) }
        let rawBody = trimmed(dto.detail?.body)
        let isHTML = (dto.detail?.contentType ?? "").lowercased().contains("html")
        return MallProductDetailViewState(productId: id,
                                          title: trimmed(dto.title) ?? id,
                                          summary: trimmed(dto.summary),
                                          priceFen: dto.price,
                                          originalPriceFen: dto.originalPrice,
                                          imageURLs: images,
                                          bodyHTML: isHTML ? rawBody : nil,
                                          bodyText: rawBody.map { isHTML ? plainText(fromHTML: $0) : $0 })
    }

    // MARK: 购物车

    static func cart(_ dto: MallCart) -> MallCartViewState {
        let items = (dto.items ?? []).compactMap { item -> MallCartItemViewState? in
            guard let itemId = trimmed(item.itemId) else { return nil }
            return MallCartItemViewState(itemId: itemId,
                                         productId: trimmed(item.productId) ?? "",
                                         title: trimmed(item.title) ?? "",
                                         coverURL: secureURL(item.coverUrl),
                                         priceFen: item.price,
                                         amountFen: item.amount,
                                         quantity: max(item.quantity ?? 0, 0),
                                         isOnSale: (item.productStatus ?? "ON_SALE").uppercased() == "ON_SALE")
        }
        return MallCartViewState(items: items,
                                 totalQuantity: dto.totalQuantity ?? items.reduce(0) { $0 + $1.quantity },
                                 totalAmountFen: dto.totalAmount)
    }

    // MARK: 地址

    static func addresses(_ dtos: [MallAddress]) -> [MallAddressViewState] {
        dtos.compactMap(address)
    }

    static func address(_ dto: MallAddress) -> MallAddressViewState? {
        guard let id = trimmed(dto.addressId) else { return nil }
        return MallAddressViewState(addressId: id,
                                    receiverName: trimmed(dto.receiverName) ?? "",
                                    phone: trimmed(dto.phone) ?? "",
                                    province: trimmed(dto.province) ?? "",
                                    city: trimmed(dto.city) ?? "",
                                    district: trimmed(dto.district) ?? "",
                                    detailAddress: trimmed(dto.detailAddress) ?? "",
                                    tag: trimmed(dto.tag),
                                    isDefault: dto.isDefault ?? false)
    }

    // MARK: 订单

    static func orders(_ dtos: [MallOrder]) -> [MallOrderViewState] {
        dtos.compactMap(order)
    }

    static func order(_ dto: MallOrder) -> MallOrderViewState? {
        guard let id = trimmed(dto.orderId) else { return nil }
        let items = (dto.items ?? []).compactMap { item -> MallOrderItemViewState? in
            let title = trimmed(item.title) ?? ""
            return MallOrderItemViewState(productId: trimmed(item.productId) ?? "",
                                          title: title,
                                          priceFen: item.price,
                                          quantity: item.quantity ?? 0,
                                          amountFen: item.amount)
        }
        return MallOrderViewState(orderId: id,
                                  orderNo: trimmed(dto.orderNo) ?? id,
                                  status: MallOrderStatus.parse(dto.status),
                                  totalAmountFen: dto.totalAmount,
                                  receiverName: trimmed(dto.receiverName),
                                  receiverPhone: trimmed(dto.receiverPhone),
                                  receiverAddress: trimmed(dto.receiverAddress),
                                  createdAt: dto.createdAt,
                                  paidAt: dto.paidAt,
                                  items: items)
    }

    // MARK: 目标

    static func target(_ dto: MallTarget?) -> MallTargetViewState {
        guard let dto = dto else { return .invalid }
        let type = (dto.type ?? "").uppercased()
        switch type {
        case "PRODUCT":
            guard let refId = trimmed(dto.refId) else { return .invalid }
            return .product(refId)
        case "TOPIC":
            guard let refId = trimmed(dto.refId) else { return .invalid }
            return .topic(refId)
        case "H5":
            guard let url = secureURL(dto.url) else { return .invalid }
            return .h5(url)
        case "NATIVE":
            guard let routeCode = trimmed(dto.routeCode) else { return .invalid }
            return .native(routeCode: routeCode, params: trimmed(dto.params))
        default:
            return .invalid
        }
    }

    // MARK: - 工具

    /// 只接受绝对 https 地址；非法 / http / 空值一律不可用（不做强制解包）
    static func secureURL(_ raw: String?) -> URL? {
        guard let text = trimmed(raw),
              let url = URL(string: text),
              url.scheme?.lowercased() == "https",
              let host = url.host,
              !host.isEmpty else {
            return nil
        }
        return url
    }

    static func trimmed(_ value: String?) -> String? {
        guard let value = value else { return nil }
        let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }

    /// HTML → 纯文本兜底（不执行脚本、不解析标签语义）
    static func plainText(fromHTML html: String) -> String {
        var result = ""
        var insideTag = false
        for character in html {
            if character == "<" {
                insideTag = true
                continue
            }
            if character == ">" {
                insideTag = false
                result.append(" ")
                continue
            }
            if !insideTag {
                result.append(character)
            }
        }
        let decoded = result
            .replacingOccurrences(of: "&nbsp;", with: " ")
            .replacingOccurrences(of: "&amp;", with: "&")
            .replacingOccurrences(of: "&lt;", with: "<")
            .replacingOccurrences(of: "&gt;", with: ">")
            .replacingOccurrences(of: "&quot;", with: "\"")
        return decoded
            .split(whereSeparator: { $0 == " " || $0 == "\n" || $0 == "\t" })
            .joined(separator: " ")
            .trimmingCharacters(in: .whitespacesAndNewlines)
    }
}
