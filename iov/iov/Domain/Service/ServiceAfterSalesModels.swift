//
//  ServiceAfterSalesModels.swift
//  iov
//
//  Created by CR IOS-APP-DSN-CR-048 on 2026/12/30.
//
//  服务页售后服务组件（SERVICE_AFTER_SALES）客户端领域模型：
//  - 组件配置缺省 / 非法回退（radiusMeters 100...50000 缺省 5000，直接以米传 AFS 接口）
//  - 四目标解析（NONE / 未知 / 非法 → nil 不可点）与 NATIVE dealershipCode 注入
//  - 门店 DTO → ViewState 映射（distanceMeters 唯一权威）
//  - 错误分类与状态机（与 SERVICE_ENERGY 同构位置矩阵，复用 ServiceEnergyLocationPolicy）
//

import Foundation
import Alamofire

// MARK: - 组件配置

/// `SERVICE_AFTER_SALES` 组件平铺配置规范化值对象。
struct ServiceAfterSalesConfig: Equatable {
    static let defaultRadiusMeters = 5000
    static let radiusMetersRange = 100...50000
    /// 默认标题文案 key（旧 CMS 缺失 titleKey / null 时兼容显示「售后服务」）
    static let defaultTitleKey = "service_after_sales_title"
    /// 标题白名单：仅默认标题 key 可显示；未知值安全隐藏，不展示原始 key
    static let titleKeyWhitelist: Set<String> = [defaultTitleKey]

    /// 解析后的标题 key：nil 表示隐藏标题行（显式空串 / 未知 key）；缺省兼容默认显示
    let titleKey: String?
    let radiusMeters: Int
    /// 运营图片：仅合法 https；非法 / 缺失为 nil（视图显示占位，不伪造图片）
    let imageURL: URL?
    /// 四个独立跳转位：仅保留有效 NATIVE / H5；NONE / 未知 / 非法一律 nil（不可点）
    let imageTarget: ServiceTargetViewState?
    let storeTarget: ServiceTargetViewState?
    let bookingTarget: ServiceTargetViewState?
    let moreTarget: ServiceTargetViewState?

    init(titleKey: String? = ServiceAfterSalesConfig.defaultTitleKey,
         radiusMeters: Int? = nil,
         imageUrl: String? = nil,
         imageTarget: ServiceTargetViewState? = nil,
         storeTarget: ServiceTargetViewState? = nil,
         bookingTarget: ServiceTargetViewState? = nil,
         moreTarget: ServiceTargetViewState? = nil) {
        self.titleKey = Self.resolvedTitleKey(titleKey)
        if let radius = radiusMeters, Self.radiusMetersRange.contains(radius) {
            self.radiusMeters = radius
        } else {
            self.radiusMeters = Self.defaultRadiusMeters
        }
        self.imageURL = ServiceWebPolicy.allowedImageURL(from: imageUrl)
        self.imageTarget = Self.effectiveTarget(imageTarget)
        self.storeTarget = Self.effectiveTarget(storeTarget)
        self.bookingTarget = Self.effectiveTarget(bookingTarget)
        self.moreTarget = Self.effectiveTarget(moreTarget)
    }

    /// 查询 AFS list 的 `radiusMeters` 规范字符串（整数米，不做 km 换算）
    var radiusQueryValue: String {
        String(radiusMeters)
    }

    /// 来自 DTO 的 titleKey 兼容解析：
    /// - 字段缺失 / null（nil，旧 CMS 配置）→ 默认 `service_after_sales_title`；
    /// - 显式空串 / 空白（trim 后为空）→ nil（隐藏标题行）；
    /// - `service_after_sales_title` → 显示该 key；
    /// - 其它未知非空值 → nil（安全隐藏，不展示原始 key）。
    static func resolveTitleKey(fromDTO raw: String?) -> String? {
        guard let raw = raw else { return defaultTitleKey }
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        return titleKeyWhitelist.contains(trimmed) ? trimmed : nil
    }

    /// 配置内归一：保留 nil 表示显式隐藏；空白 / 未白名单 key 一律隐藏。
    private static func resolvedTitleKey(_ raw: String?) -> String? {
        guard let raw = raw else { return nil }
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, titleKeyWhitelist.contains(trimmed) else { return nil }
        return trimmed
    }

    private static func effectiveTarget(_ target: ServiceTargetViewState?) -> ServiceTargetViewState? {
        guard let target = target else { return nil }
        switch target {
        case let .native(routeCode, params):
            let trimmed = routeCode.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty else { return nil }
            return .native(routeCode: trimmed, params: params)
        case let .h5(url):
            guard ServiceWebPolicy.isAllowedH5URL(url) else { return nil }
            return .h5(url)
        case .none, .unknown, .invalid:
            return nil
        }
    }
}

// MARK: - 四目标解析与门店标识注入

/// 售后组件目标解析：NONE / 未知 / 非法一律 nil（不可点、不跳转、不报错）。
enum ServiceAfterSalesTargetParser {
    static func clickableTarget(from dto: ServiceTargetDTO?) -> ServiceTargetViewState? {
        guard let dto = dto else { return nil }
        switch ServiceViewStateMapper.mapTarget(dto) {
        case let .native(routeCode, params):
            let trimmed = routeCode.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmed.isEmpty else { return nil }
            return .native(routeCode: trimmed, params: params)
        case let .h5(url):
            return ServiceWebPolicy.isAllowedH5URL(url) ? .h5(url) : nil
        case .none, .unknown, .invalid:
            return nil
        }
    }
}

/// 有门店时 NATIVE 目标注入 / 覆盖 `params["dealershipCode"]`；H5 不追加 query；NONE 不注入。
enum ServiceAfterSalesTargetInjector {
    static let dealershipCodeKey = "dealershipCode"

    static func injectDealershipCode(_ dealershipCode: String?,
                                     into target: ServiceTargetViewState) -> ServiceTargetViewState {
        guard let code = dealershipCode?.trimmingCharacters(in: .whitespacesAndNewlines),
              !code.isEmpty else {
            return target
        }
        switch target {
        case let .native(routeCode, params):
            var merged = params
            merged[dealershipCodeKey] = code
            return .native(routeCode: routeCode, params: merged)
        case .h5, .none, .unknown, .invalid:
            // 需求：H5 不自动追加门店参数；NONE / 无效目标保持不变
            return target
        }
    }

    static func target(_ target: ServiceTargetViewState?,
                       store: ServiceAfterSalesStore?) -> ServiceTargetViewState? {
        guard let target = target else { return nil }
        guard let store = store, let code = store.dealershipCode, !code.isEmpty else {
            return target
        }
        return injectDealershipCode(code, into: target)
    }
}

// MARK: - 失败分类

enum ServiceAfterSalesFailure: Error, Equatable {
    /// 未登录 / 会话失效（401 / 701304 / 701403 / SGW-401001 / 802002）
    case unauthorized
    /// 门店不存在 / 不可见（501001 / 313 / NOT_FOUND / HTTP 404）
    case notFound
    /// 参数非法（501011 / 105024 / 本地拦截）
    case invalidParameter
    /// AFS 501005 / 5xx / 数据源异常（可重试）
    case dataSource
    /// 网络不可达 / 超时（可重试）
    case network
    /// 响应无法解码 / 成功但缺 data（可重试）
    case invalidResponse
    /// 未识别错误（可重试）
    case unknown
    /// TSP 401202：无车辆关系
    case notBound

    var messageKey: String {
        switch self {
        case .unauthorized: return "service_after_sales_login_required"
        case .notBound: return "service_after_sales_unbound"
        case .notFound: return "service_after_sales_not_found"
        case .invalidParameter, .dataSource, .network, .invalidResponse, .unknown:
            return "service_after_sales_error"
        }
    }

    var isRetryable: Bool {
        switch self {
        case .unauthorized, .notBound, .notFound:
            return false
        case .invalidParameter, .dataSource, .network, .invalidResponse, .unknown:
            return true
        }
    }

    static func from(code raw: String?) -> ServiceAfterSalesFailure {
        let code = (raw ?? "").trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
        switch code {
        case "401202":
            return .notBound
        case "501001", "313", "NOT_FOUND":
            return .notFound
        case "501011", "105024":
            return .invalidParameter
        case "501005":
            return .dataSource
        case "401", "701304", "701403", "SGW-401001", "802002":
            return .unauthorized
        case "", "000000":
            return .invalidResponse
        default:
            if code.hasPrefix("501") { return .dataSource }
            if code.hasPrefix("401") { return .unauthorized }
            return .unknown
        }
    }

    static func from(statusCode: Int?, code: String?) -> ServiceAfterSalesFailure {
        let mapped = from(code: code)
        if let statusCode = statusCode {
            if statusCode == 401 { return .unauthorized }
            if statusCode == 404 || statusCode == 313 { return .notFound }
            if (500...599).contains(statusCode) { return .dataSource }
            if (400...499).contains(statusCode) {
                switch mapped {
                case .notFound, .invalidParameter, .unauthorized, .notBound, .dataSource:
                    return mapped
                default:
                    return .dataSource
                }
            }
        }
        let raw = (code ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        if raw.isEmpty || raw == "000000" { return .invalidResponse }
        return mapped
    }

    static func from(error: Error) -> ServiceAfterSalesFailure {
        if let failure = error as? ServiceAfterSalesFailure { return failure }
        if let apiError = error as? AfterSalesAPIError, apiError == .invalidParameters {
            return .invalidParameter
        }
        if let serviceFailure = error as? ServiceFailure {
            switch serviceFailure {
            case .unauthorized: return .unauthorized
            case .network: return .network
            case .invalidResponse: return .invalidResponse
            case .invalidArgument: return .invalidParameter
            case .temporarilyUnavailable, .pageUnavailable, .conflict: return .dataSource
            case .unknown: return .unknown
            }
        }
        if let authError = error as? AuthError {
            switch authError {
            case .sessionExpired: return .unauthorized
            case .networkUnavailable: return .network
            case .invalidServerResponse: return .invalidResponse
            default: return .dataSource
            }
        }
        let nsError = error as NSError
        if nsError.domain == "NetworkAPIError" { return .invalidResponse }
        if nsError.domain == NSURLErrorDomain { return .network }
        if let afError = error as? AFError {
            if afError.underlyingError is URLError || afError.isSessionTaskError {
                return .network
            }
            return .invalidResponse
        }
        return .unknown
    }
}

// MARK: - 门店 ViewState / 映射

struct ServiceAfterSalesStore: Equatable, Identifiable {
    let id: String
    let dealershipCode: String?
    let name: String?
    let shortName: String?
    let address: String?
    let lon: Double?
    let lat: Double?
    let provinceCode: String?
    let cityCode: String?
    let countyCode: String?
    let regionCode: String?
    let areaCode: String?
    let businessHours: String?
    let serviceType: String?
    let capabilityCodes: [String]
    let displayStatus: String?
    let acceptStatus: String?
    let displayLabel: String?
    let canAcceptOrder: Bool?
    /// nil / false / 未知均不可预约
    let canInitiateBooking: Bool?
    let effectiveVisible: Bool?
    /// 唯一权威距离（米），缺失 / 非法为 nil
    let distanceMeters: Int?

    init(id: String? = nil,
         dealershipCode: String? = nil,
         name: String? = nil,
         shortName: String? = nil,
         address: String? = nil,
         lon: Double? = nil,
         lat: Double? = nil,
         provinceCode: String? = nil,
         cityCode: String? = nil,
         countyCode: String? = nil,
         regionCode: String? = nil,
         areaCode: String? = nil,
         businessHours: String? = nil,
         serviceType: String? = nil,
         capabilityCodes: [String] = [],
         displayStatus: String? = nil,
         acceptStatus: String? = nil,
         displayLabel: String? = nil,
         canAcceptOrder: Bool? = nil,
         canInitiateBooking: Bool? = nil,
         effectiveVisible: Bool? = nil,
         distanceMeters: Int? = nil) {
        self.id = id ?? Self.stableID(dealershipCode: dealershipCode, name: name, address: address)
        self.dealershipCode = dealershipCode
        self.name = name
        self.shortName = shortName
        self.address = address
        self.lon = lon
        self.lat = lat
        self.provinceCode = provinceCode
        self.cityCode = cityCode
        self.countyCode = countyCode
        self.regionCode = regionCode
        self.areaCode = areaCode
        self.businessHours = businessHours
        self.serviceType = serviceType
        self.capabilityCodes = capabilityCodes
        self.displayStatus = displayStatus
        self.acceptStatus = acceptStatus
        self.displayLabel = displayLabel
        self.canAcceptOrder = canAcceptOrder
        self.canInitiateBooking = canInitiateBooking
        self.effectiveVisible = effectiveVisible
        self.distanceMeters = distanceMeters
    }

    var isBookingAvailable: Bool { canInitiateBooking == true }

    private static func stableID(dealershipCode: String?, name: String?, address: String?) -> String {
        if let code = dealershipCode?.trimmingCharacters(in: .whitespacesAndNewlines), !code.isEmpty {
            return code
        }
        let parts = [name, address]
            .compactMap { $0?.trimmingCharacters(in: .whitespacesAndNewlines) }
            .filter { !$0.isEmpty }
        return parts.isEmpty ? "after_sales_store" : parts.joined(separator: "|")
    }
}

enum ServiceAfterSalesMapper {

    static func mapStores(_ dtos: [ServiceAfterSalesStoreDTO]) -> [ServiceAfterSalesStore] {
        dtos.enumerated().map { index, dto in mapStore(dto, index: index) }
    }

    static func mapStore(_ dto: ServiceAfterSalesStoreDTO, index: Int = 0) -> ServiceAfterSalesStore {
        let code = normalized(dto.dealershipCode)
        let name = normalized(dto.name)
        let address = normalized(dto.address)
        let fallbackID: String
        if let code = code {
            fallbackID = code
        } else if name != nil || address != nil {
            fallbackID = [name, address].compactMap { $0 }.joined(separator: "|")
        } else {
            fallbackID = "after_sales_store_\(index)"
        }
        let distance: Int?
        if let rawDistance = dto.distanceMeters, rawDistance >= 0 {
            distance = rawDistance
        } else {
            distance = nil
        }
        return ServiceAfterSalesStore(
            id: fallbackID,
            dealershipCode: code,
            name: name,
            shortName: normalized(dto.shortName),
            address: address,
            lon: dto.lon,
            lat: dto.lat,
            provinceCode: normalized(dto.provinceCode),
            cityCode: normalized(dto.cityCode),
            countyCode: normalized(dto.countyCode),
            regionCode: normalized(dto.regionCode),
            areaCode: normalized(dto.areaCode),
            businessHours: normalized(dto.businessHours),
            serviceType: normalized(dto.serviceType),
            capabilityCodes: (dto.capabilityCodes ?? [])
                .map { $0.trimmingCharacters(in: .whitespacesAndNewlines) }
                .filter { !$0.isEmpty },
            displayStatus: normalized(dto.displayStatus),
            acceptStatus: normalized(dto.acceptStatus),
            displayLabel: normalized(dto.displayLabel),
            canAcceptOrder: dto.canAcceptOrder,
            canInitiateBooking: dto.canInitiateBooking,
            effectiveVisible: dto.effectiveVisible,
            distanceMeters: distance
        )
    }

    private static func normalized(_ value: String?) -> String? {
        guard let value = value?.trimmingCharacters(in: .whitespacesAndNewlines), !value.isEmpty else {
            return nil
        }
        return value
    }
}

// MARK: - 状态机

struct ServiceAfterSalesContentState: Equatable {
    let config: ServiceAfterSalesConfig
    let location: ServiceEnergyLocation
    /// 服务端已按 distanceMeters 升序、同距 dealershipCode 升序；客户端只取第一条为最近门店
    let stores: [ServiceAfterSalesStore]

    var nearestStore: ServiceAfterSalesStore? { stores.first }
}

enum ServiceAfterSalesState: Equatable {
    case loading
    case content(ServiceAfterSalesContentState)
    case empty
    case error(ServiceAfterSalesFailure)
    case loginRequired
    case unbound
    case locationUnauthorized
    case locationUnavailable

    var failure: ServiceAfterSalesFailure? {
        if case let .error(failure) = self { return failure }
        return nil
    }

    var isLoginActionRequired: Bool {
        switch self {
        case .loginRequired:
            return true
        case let .error(failure):
            return failure == .unauthorized
        default:
            return false
        }
    }

    var isBindActionRequired: Bool {
        switch self {
        case .unbound:
            return true
        case let .error(failure):
            return failure == .notBound
        default:
            return false
        }
    }
}

// MARK: - 展示口径

enum ServiceAfterSalesPresenter {

    static let unknownValueKey = "remote_field_value_unknown"

    /// 仅由服务端 `distanceMeters` 格式化（复用既有距离格式，绝不二次计算）
    static func distanceText(meters: Int?) -> String? {
        ServiceEnergyPresenter.distanceText(meters: meters)
    }

    static func distanceDisplayText(meters: Int?) -> String {
        if let text = distanceText(meters: meters) {
            return text
        }
        return ServiceL10n.text(for: "service_after_sales_distance_unknown",
                                fallbackKey: "service_after_sales_distance_unknown")
    }

    static func timeText(_ date: Date?, timeZone: TimeZone = .current) -> String? {
        ServiceEnergyPresenter.timeText(date, timeZone: timeZone)
    }

    /// 可预约三态：仅 `canInitiateBooking == true` 可点；false / nil / 未知显示暂不接单且禁用
    static func canBook(_ store: ServiceAfterSalesStore, config: ServiceAfterSalesConfig) -> Bool {
        store.isBookingAvailable && config.bookingTarget != nil
    }

    static func isStoreHighlighted(_ store: ServiceAfterSalesStore,
                                    highlightDealershipCode: String?) -> Bool {
        guard let highlight = highlightDealershipCode?.trimmingCharacters(in: .whitespacesAndNewlines),
              !highlight.isEmpty else { return false }
        return store.dealershipCode == highlight
    }

    static func isServiceUnavailable(_ store: ServiceAfterSalesStore) -> Bool {
        store.effectiveVisible == false
    }
}
