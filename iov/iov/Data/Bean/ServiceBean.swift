//
//  ServiceBean.swift
//  iov
//
//  Created by CR IOS-APP-DSN-CR-044 on 2026/12/25.
//

import Foundation

// MARK: - 字段级容错

private enum ServiceFieldDecoding {

    static func int<K: CodingKey>(_ container: KeyedDecodingContainer<K>, forKey key: K) -> Int? {
        if let value = try? container.decode(Int.self, forKey: key) {
            return value
        }
        if let value = try? container.decode(Double.self, forKey: key), value.isFinite {
            return Int(value)
        }
        if let text = try? container.decode(String.self, forKey: key) {
            let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
            return Int(trimmed)
        }
        return nil
    }

    static func bool<K: CodingKey>(_ container: KeyedDecodingContainer<K>, forKey key: K) -> Bool? {
        if let value = try? container.decode(Bool.self, forKey: key) {
            return value
        }
        if let value = try? container.decode(Int.self, forKey: key) {
            return value != 0
        }
        if let text = try? container.decode(String.self, forKey: key) {
            switch text.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() {
            case "true", "1": return true
            case "false", "0": return false
            default: return nil
            }
        }
        return nil
    }

    static func string<K: CodingKey>(_ container: KeyedDecodingContainer<K>, forKey key: K) -> String? {
        guard let raw = try? container.decode(String.self, forKey: key) else {
            return nil
        }
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }

    /// 原始字符串解码：保留显式空串 / 空白的原始值（不 trim），字段缺失 / null / 非字符串为 nil。
    /// 用于需要区分「字段缺失」与「显式空串」的语义（如 SERVICE_AFTER_SALES.titleKey）。
    static func rawString<K: CodingKey>(_ container: KeyedDecodingContainer<K>, forKey key: K) -> String? {
        guard container.contains(key), (try? container.decodeNil(forKey: key)) != true else {
            return nil
        }
        return try? container.decode(String.self, forKey: key)
    }

    static func timestampText<K: CodingKey>(_ container: KeyedDecodingContainer<K>, forKey key: K) -> String? {
        if let text = try? container.decode(String.self, forKey: key) {
            let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
            return trimmed.isEmpty ? nil : trimmed
        }
        if let value = try? container.decode(Int64.self, forKey: key) {
            return String(value)
        }
        if let value = try? container.decode(Double.self, forKey: key), value.isFinite {
            return String(value)
        }
        return nil
    }
}

// MARK: - 服务页 DTO（GET /api/mobile/service/v1/pages/current）

/// 服务 Tab 当前发布页面。
///
/// 契约（MKT-CMS-DSN-CR-013 §5）：`components[]` 内嵌 `items[]`，无顶层 `items`；
/// 所有字段均做元素级 / 字段级容错，单个组件或条目异常不得令整页解码失败。
struct ServicePageDTO: Codable, Equatable {
    var schemaVersion: Int?
    var pageCode: String?
    var releaseId: String?
    var publishedAt: String?
    var components: [ServiceComponentDTO]

    enum CodingKeys: String, CodingKey {
        case schemaVersion, pageCode, releaseId, publishedAt, components
    }

    init(schemaVersion: Int? = 1,
         pageCode: String? = "SERVICE",
         releaseId: String? = nil,
         publishedAt: String? = nil,
         components: [ServiceComponentDTO] = []) {
        self.schemaVersion = schemaVersion
        self.pageCode = pageCode
        self.releaseId = releaseId
        self.publishedAt = publishedAt
        self.components = components
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        schemaVersion = ServiceFieldDecoding.int(container, forKey: .schemaVersion)
        pageCode = ServiceFieldDecoding.string(container, forKey: .pageCode)
        releaseId = ServiceFieldDecoding.string(container, forKey: .releaseId)
        publishedAt = ServiceFieldDecoding.timestampText(container, forKey: .publishedAt)
        components = TolerantArrayDecoding.decode(container, forKey: .components)
    }
}

/// 页面组件（`SERVICE_GRID` / `SERVICE_BANNER` / `SERVICE_NOTICE` / `SERVICE_ENERGY` / `SERVICE_AFTER_SALES`）。
struct ServiceComponentDTO: Codable, Equatable {
    var componentId: String?
    var type: String?
    var sortNo: Int?
    var titleKey: String?
    var style: String?
    var columns: Int?
    var intervalSeconds: Int?
    var bodyKey: String?
    var visible: Bool?
    /// `SERVICE_ENERGY` 平铺配置（IOS-APP-DSN-CR-045 / MKT-CMS-DSN-CR-014）：
    /// 组件层零条目，配置平铺而非嵌套 `config`。
    var radiusMeters: Int?
    var onlyAvailable: Bool?
    var sourceScope: String?
    /// `SERVICE_ENERGY` 可配置跳转位（IOS-APP-DSN-CR-045）：缺省 / 类型非法容错为 nil（不可点）
    var mapTarget: ServiceTargetDTO?
    var stationTarget: ServiceTargetDTO?
    var moreTarget: ServiceTargetDTO?
    /// `SERVICE_AFTER_SALES` 平铺配置（IOS-APP-DSN-CR-048）：运营图片 + 四个独立跳转位
    var imageUrl: String?
    var imageTarget: ServiceTargetDTO?
    var storeTarget: ServiceTargetDTO?
    var bookingTarget: ServiceTargetDTO?
    var items: [ServiceItemDTO]

    enum CodingKeys: String, CodingKey {
        case componentId, type, sortNo, titleKey, style, columns
        case intervalSeconds, bodyKey, visible
        case radiusMeters, onlyAvailable, sourceScope
        case mapTarget, stationTarget, moreTarget
        case imageUrl, imageTarget, storeTarget, bookingTarget
        case items
        // 注意：条件字段为服务端求值字段，契约不下发；若意外出现也必须被忽略，不参与客户端判定。
    }

    init(componentId: String? = nil,
         type: String? = nil,
         sortNo: Int? = nil,
         titleKey: String? = nil,
         style: String? = nil,
         columns: Int? = nil,
         intervalSeconds: Int? = nil,
         bodyKey: String? = nil,
         visible: Bool? = nil,
         radiusMeters: Int? = nil,
         onlyAvailable: Bool? = nil,
         sourceScope: String? = nil,
         mapTarget: ServiceTargetDTO? = nil,
         stationTarget: ServiceTargetDTO? = nil,
         moreTarget: ServiceTargetDTO? = nil,
         imageUrl: String? = nil,
         imageTarget: ServiceTargetDTO? = nil,
         storeTarget: ServiceTargetDTO? = nil,
         bookingTarget: ServiceTargetDTO? = nil,
         items: [ServiceItemDTO] = []) {
        self.componentId = componentId
        self.type = type
        self.sortNo = sortNo
        self.titleKey = titleKey
        self.style = style
        self.columns = columns
        self.intervalSeconds = intervalSeconds
        self.bodyKey = bodyKey
        self.visible = visible
        self.radiusMeters = radiusMeters
        self.onlyAvailable = onlyAvailable
        self.sourceScope = sourceScope
        self.mapTarget = mapTarget
        self.stationTarget = stationTarget
        self.moreTarget = moreTarget
        self.imageUrl = imageUrl
        self.imageTarget = imageTarget
        self.storeTarget = storeTarget
        self.bookingTarget = bookingTarget
        self.items = items
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        componentId = ServiceFieldDecoding.string(container, forKey: .componentId)
        type = ServiceFieldDecoding.string(container, forKey: .type)
        sortNo = ServiceFieldDecoding.int(container, forKey: .sortNo)
        // 保留原始 titleKey（显式 "" / 空白与缺失 / null 区分）；其余组件在映射层按既有 normalized 规则处理。
        titleKey = ServiceFieldDecoding.rawString(container, forKey: .titleKey)
        style = ServiceFieldDecoding.string(container, forKey: .style)
        columns = ServiceFieldDecoding.int(container, forKey: .columns)
        intervalSeconds = ServiceFieldDecoding.int(container, forKey: .intervalSeconds)
        bodyKey = ServiceFieldDecoding.string(container, forKey: .bodyKey)
        visible = ServiceFieldDecoding.bool(container, forKey: .visible)
        radiusMeters = ServiceFieldDecoding.int(container, forKey: .radiusMeters)
        onlyAvailable = ServiceFieldDecoding.bool(container, forKey: .onlyAvailable)
        sourceScope = ServiceFieldDecoding.string(container, forKey: .sourceScope)
        mapTarget = try? container.decode(ServiceTargetDTO.self, forKey: .mapTarget)
        stationTarget = try? container.decode(ServiceTargetDTO.self, forKey: .stationTarget)
        moreTarget = try? container.decode(ServiceTargetDTO.self, forKey: .moreTarget)
        imageUrl = ServiceFieldDecoding.string(container, forKey: .imageUrl)
        imageTarget = try? container.decode(ServiceTargetDTO.self, forKey: .imageTarget)
        storeTarget = try? container.decode(ServiceTargetDTO.self, forKey: .storeTarget)
        bookingTarget = try? container.decode(ServiceTargetDTO.self, forKey: .bookingTarget)
        items = TolerantArrayDecoding.decode(container, forKey: .items)
    }
}

/// 组件条目（`SERVICE_BANNER` 条目额外使用 `imageUrl`，其余字段共用同一解码结构）。
struct ServiceItemDTO: Codable, Equatable {
    var itemId: String?
    var entryKey: String?
    var sortNo: Int?
    var titleKey: String?
    var subtitleKey: String?
    var icon: ServiceIconDTO?
    var target: ServiceTargetDTO?
    var badge: String?
    var loginRequired: Bool?
    /// `SERVICE_BANNER` 轮播图地址（仅 https，由映射层校验并过滤非法帧）
    var imageUrl: String?

    enum CodingKeys: String, CodingKey {
        case itemId, entryKey, sortNo, titleKey, subtitleKey
        case icon, target, badge, loginRequired, imageUrl
    }

    init(itemId: String? = nil,
         entryKey: String? = nil,
         sortNo: Int? = nil,
         titleKey: String? = nil,
         subtitleKey: String? = nil,
         icon: ServiceIconDTO? = nil,
         target: ServiceTargetDTO? = nil,
         badge: String? = nil,
         loginRequired: Bool? = nil,
         imageUrl: String? = nil) {
        self.itemId = itemId
        self.entryKey = entryKey
        self.sortNo = sortNo
        self.titleKey = titleKey
        self.subtitleKey = subtitleKey
        self.icon = icon
        self.target = target
        self.badge = badge
        self.loginRequired = loginRequired
        self.imageUrl = imageUrl
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        itemId = ServiceFieldDecoding.string(container, forKey: .itemId)
        entryKey = ServiceFieldDecoding.string(container, forKey: .entryKey)
        sortNo = ServiceFieldDecoding.int(container, forKey: .sortNo)
        titleKey = ServiceFieldDecoding.string(container, forKey: .titleKey)
        subtitleKey = ServiceFieldDecoding.string(container, forKey: .subtitleKey)
        icon = try? container.decode(ServiceIconDTO.self, forKey: .icon)
        target = try? container.decode(ServiceTargetDTO.self, forKey: .target)
        badge = ServiceFieldDecoding.string(container, forKey: .badge)
        loginRequired = ServiceFieldDecoding.bool(container, forKey: .loginRequired)
        imageUrl = ServiceFieldDecoding.string(container, forKey: .imageUrl)
    }
}

/// 图标协议：仅稳定资源 key 或受控 https 图片地址；不接受 SF Symbol 名作为配置值。
struct ServiceIconDTO: Codable, Equatable {
    var kind: String?
    var value: String?

    enum CodingKeys: String, CodingKey {
        case kind, value
    }

    init(kind: String? = nil, value: String? = nil) {
        self.kind = kind
        self.value = value
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        kind = ServiceFieldDecoding.string(container, forKey: .kind)
        value = ServiceFieldDecoding.string(container, forKey: .value)
    }
}

/// 目标判别联合：`NATIVE{routeCode, params}` / `H5{url}` / `NONE`。
/// 未知 `type` 原样保留给映射层判为 `.invalid`（不猜测、不跳转）。
struct ServiceTargetDTO: Codable, Equatable {
    var type: String?
    var routeCode: String?
    var params: [String: String]
    var url: String?

    enum CodingKeys: String, CodingKey {
        case type, routeCode, params, url
    }

    init(type: String? = nil,
         routeCode: String? = nil,
         params: [String: String] = [:],
         url: String? = nil) {
        self.type = type
        self.routeCode = routeCode
        self.params = params
        self.url = url
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        type = ServiceFieldDecoding.string(container, forKey: .type)
        routeCode = ServiceFieldDecoding.string(container, forKey: .routeCode)
        url = ServiceFieldDecoding.string(container, forKey: .url)
        let wrapped = (try? container.decode([String: TolerantElement<String>].self, forKey: .params)) ?? [:]
        var decoded: [String: String] = [:]
        for (key, element) in wrapped {
            let trimmedKey = key.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmedKey.isEmpty, let value = element.value else { continue }
            decoded[trimmedKey] = value
        }
        params = decoded
    }
}
