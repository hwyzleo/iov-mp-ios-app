//
//  ServiceEnergyModels.swift
//  iov
//
//  Created by CR IOS-APP-DSN-CR-045 on 2026/12/28.
//
//  服务页能源组件（SERVICE_ENERGY）客户端领域模型：
//  - 组件配置缺省补齐 / 非法回退（MKT-CMS-DSN-CR-014）
//  - 车辆位置时效矩阵（IOV-TSP-DSN-CR-030）
//  - 附近站点 / 页级总数 / 价格 / 模拟标注（IOV-ES-DSN-CR-003）
//  - 错误分类（IOS-APP-DSN-CR-045 §4）与状态机
//

import Foundation

// MARK: - 组件配置（值对象）

enum ServiceEnergySourceScope: String, CaseIterable, Equatable {
    case all = "ALL"
    case real = "REAL"
    case simulated = "SIMULATED"

    /// 缺省 / 非法值一律回退 `ALL`
    static func parse(_ raw: String?) -> ServiceEnergySourceScope {
        guard let text = raw?.trimmingCharacters(in: .whitespacesAndNewlines), !text.isEmpty else {
            return .all
        }
        return ServiceEnergySourceScope(rawValue: text.uppercased()) ?? .all
    }
}

/// `SERVICE_ENERGY` 组件层平铺配置的规范化值对象。
struct ServiceEnergyConfig: Equatable {
    static let defaultRadiusMeters = 5000
    static let radiusMetersRange = 100...50000

    let radiusMeters: Int
    let onlyAvailable: Bool
    let sourceScope: ServiceEnergySourceScope
    /// 可配置跳转位：仅保留有效 target（NATIVE / H5）；缺省 / NONE / 非法一律为 nil（不可点）
    let mapTarget: ServiceTargetViewState?
    let stationTarget: ServiceTargetViewState?
    let moreTarget: ServiceTargetViewState?

    /// 原始字段 → 规范化配置：缺省补齐 `radiusMeters=5000 / onlyAvailable=false / sourceScope=ALL`，
    /// 非法半径（不在 100...50000）/ 非法枚举回退缺省值。
    init(radiusMeters: Int? = nil,
         onlyAvailable: Bool? = nil,
         sourceScope: String? = nil,
         mapTarget: ServiceTargetViewState? = nil,
         stationTarget: ServiceTargetViewState? = nil,
         moreTarget: ServiceTargetViewState? = nil) {
        if let radius = radiusMeters, Self.radiusMetersRange.contains(radius) {
            self.radiusMeters = radius
        } else {
            self.radiusMeters = Self.defaultRadiusMeters
        }
        self.onlyAvailable = onlyAvailable ?? false
        self.sourceScope = ServiceEnergySourceScope.parse(sourceScope)
        self.mapTarget = Self.effectiveTarget(mapTarget)
        self.stationTarget = Self.effectiveTarget(stationTarget)
        self.moreTarget = Self.effectiveTarget(moreTarget)
    }

    init(radiusMeters: Int,
         onlyAvailable: Bool,
         sourceScope: ServiceEnergySourceScope,
         mapTarget: ServiceTargetViewState? = nil,
         stationTarget: ServiceTargetViewState? = nil,
         moreTarget: ServiceTargetViewState? = nil) {
        if Self.radiusMetersRange.contains(radiusMeters) {
            self.radiusMeters = radiusMeters
        } else {
            self.radiusMeters = Self.defaultRadiusMeters
        }
        self.onlyAvailable = onlyAvailable
        self.sourceScope = sourceScope
        self.mapTarget = Self.effectiveTarget(mapTarget)
        self.stationTarget = Self.effectiveTarget(stationTarget)
        self.moreTarget = Self.effectiveTarget(moreTarget)
    }

    /// 仅 NATIVE / H5 为可执行 target；缺省 / NONE / 未知 / 非法一律归一为 nil（不可点）
    private static func effectiveTarget(_ target: ServiceTargetViewState?) -> ServiceTargetViewState? {
        guard let target = target else { return nil }
        switch target {
        case let .native(routeCode, params):
            return routeCode.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
                ? nil
                : .native(routeCode: routeCode, params: params)
        case .h5:
            return target
        case .none, .unknown, .invalid:
            return nil
        }
    }

    /// `radius(km) = radiusMeters / 1000`（5000→5、100→0.1、50000→50）
    var radiusKilometers: Double {
        Double(radiusMeters) / 1000.0
    }

    /// 查询参数规范化的半径字符串（避免 `5.0` / 科学计数法）
    var radiusQueryValue: String {
        ServiceEnergyNumberFormatting.canonicalDecimal(radiusKilometers, maximumFractionDigits: 3)
    }
}

// MARK: - 可配置跳转位 stationId 注入（IOS-APP-DSN-CR-045）

/// 最近站点卡片 target 的 `stationId` 注入：
/// - NATIVE：写入 / 覆盖 `params["stationId"]`，保留其余参数；
/// - H5：写入 / 覆盖 URL 查询参数 `stationId`，保留其余查询项；
/// - 只处理已解析为有效的 NATIVE / H5，不改变其它目标语义。
enum ServiceEnergyTargetInjector {
    static let stationIdKey = "stationId"

    static func injectStationId(_ stationId: String?,
                                into target: ServiceTargetViewState) -> ServiceTargetViewState {
        guard let stationId = stationId?.trimmingCharacters(in: .whitespacesAndNewlines),
              !stationId.isEmpty else {
            return target
        }
        switch target {
        case let .native(routeCode, params):
            var merged = params
            merged[stationIdKey] = stationId
            return .native(routeCode: routeCode, params: merged)
        case let .h5(url):
            guard var components = URLComponents(url: url, resolvingAgainstBaseURL: false) else {
                return target
            }
            var items = (components.queryItems ?? []).filter { $0.name != stationIdKey }
            items.append(URLQueryItem(name: stationIdKey, value: stationId))
            components.queryItems = items
            guard let updated = components.url else { return target }
            return .h5(updated)
        case .none, .unknown, .invalid:
            return target
        }
    }

    static func stationTarget(_ target: ServiceTargetViewState?,
                              stationId: String?) -> ServiceTargetViewState? {
        guard let target = target else { return nil }
        return injectStationId(stationId, into: target)
    }
}

enum ServiceEnergyNumberFormatting {
    /// 定点小数 + 去尾零（仅用于请求参数与展示，不改变原值）
    static func canonicalDecimal(_ value: Double, maximumFractionDigits: Int) -> String {
        guard value.isFinite else { return "0" }
        let formatter = NumberFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.numberStyle = .decimal
        formatter.usesGroupingSeparator = false
        formatter.minimumFractionDigits = 0
        formatter.maximumFractionDigits = maximumFractionDigits
        formatter.roundingMode = .halfUp
        return formatter.string(from: NSNumber(value: value)) ?? String(format: "%.\(maximumFractionDigits)f", value)
    }
}

// MARK: - 动作 / 失败分类（IOS-APP-DSN-CR-045 §4）

enum ServiceEnergyAction: Equatable {
    case login
    case bindVehicle
    case retry
}

enum ServiceEnergyFailure: Error, Equatable {
    /// 802002 / 401 / 701304 / 701403 / SGW-401001：未登录，走登录门禁（动作=登录）
    case notLoggedIn
    /// 407011：radius / 坐标非法（位置参数异常）
    case invalidLocationParam
    /// 407018 / 100001：sourceScope / onlyAvailable 非法（参数异常兜底）
    case invalidParameter
    /// 401202：TSP 无车辆关系（未绑定车辆，引导绑车）
    case notBound
    /// 401206：TSP 依赖不可用（数据源异常，可重试）
    case dependencyUnavailable
    /// 105024：MKT-CMS 组件配置非法（组件配置异常兜底）
    case configError
    /// IOV-ES 5xx / 超时 / 网络 / 其他 4xx
    case dataSource
    /// 未识别业务码（状态未知，保守可重试）
    case unknown

    /// 本地化文案 key（中英两套 Localizable.strings 必一致；不展示原始错误码）
    var messageKey: String {
        switch self {
        case .notLoggedIn: return "service_error_unauthorized"
        case .invalidLocationParam: return "service_energy_invalid_radius"
        case .invalidParameter: return "service_energy_invalid_param"
        case .notBound: return "service_energy_unbound"
        case .dependencyUnavailable, .dataSource, .unknown: return "service_energy_error"
        case .configError: return "service_energy_config_error"
        }
    }

    var isRetryable: Bool {
        switch self {
        case .dependencyUnavailable, .dataSource, .unknown:
            return true
        case .notLoggedIn, .invalidLocationParam, .invalidParameter, .notBound, .configError:
            return false
        }
    }

    /// 需要引导的动作（登录 / 绑车）；其余错误由视图展示重试
    var action: ServiceEnergyAction? {
        switch self {
        case .notLoggedIn: return .login
        case .notBound: return .bindVehicle
        default: return nil
        }
    }

    /// 业务包络码分类（IOV-ES nearby / TSP status 共用可控码表）
    static func from(code raw: String?) -> ServiceEnergyFailure {
        let code = (raw ?? "").trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
        switch code {
        case "802002":
            return .notLoggedIn
        case "407011":
            return .invalidLocationParam
        case "407018", "100001":
            return .invalidParameter
        case "401202":
            return .notBound
        case "401206":
            return .dependencyUnavailable
        case "105024":
            return .configError
        case "701304", "701403", "SGW-401001":
            return .notLoggedIn
        default:
            return .unknown
        }
    }

    /// HTTP 状态 + 业务码联合分类：
    /// - 401 → 登录；
    /// - 5xx → 数据源异常；
    /// - 4xx → 已识别业务码（含 105024 配置异常）优先，其余数据源异常；
    /// - 200 时按业务码分类，未识别码 → `.unknown`（状态未知）。
    static func from(statusCode: Int?, code: String?) -> ServiceEnergyFailure {
        let mapped = from(code: code)
        if let statusCode = statusCode {
            if statusCode == 401 { return .notLoggedIn }
            if (500...599).contains(statusCode) { return .dataSource }
            if (400...499).contains(statusCode) {
                switch mapped {
                case .notLoggedIn, .invalidLocationParam, .invalidParameter, .dependencyUnavailable, .notBound, .configError:
                    return mapped
                default:
                    return .dataSource
                }
            }
        }
        let raw = (code ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        if raw.isEmpty || raw == "000000" { return .dataSource }
        return mapped
    }

    /// 网络层 / 解码层 / 会话层错误分类
    static func from(error: Error) -> ServiceEnergyFailure {
        if let failure = error as? ServiceEnergyFailure { return failure }
        if let serviceFailure = error as? ServiceFailure {
            switch serviceFailure {
            case .unauthorized: return .notLoggedIn
            case .network, .temporarilyUnavailable, .invalidResponse: return .dataSource
            case .invalidArgument: return .invalidParameter
            default: return .unknown
            }
        }
        if let authError = error as? AuthError {
            return authError == .sessionExpired ? .notLoggedIn : .dataSource
        }
        let nsError = error as NSError
        if nsError.domain == "NetworkAPIError" { return .dataSource }
        if nsError.domain == NSURLErrorDomain { return .dataSource }
        return .unknown
    }
}

// MARK: - 车辆位置解析（IOV-TSP-DSN-CR-030）

struct ServiceEnergyLocation: Equatable {
    let latitude: Double
    let longitude: Double
    /// 仅 `.valid` / `.stale`（解析结果）
    let quality: FieldQuality
    let collectedAt: Date?
    let expiresAt: Date?

    var isStale: Bool { quality == .stale }

    /// 质量文案 key（复用既有字段质量命名空间：有效 / 已过期）
    var qualityKey: String {
        switch quality {
        case .valid: return "remote_field_quality_valid"
        case .stale: return "remote_field_quality_stale"
        default: return "remote_field_quality_unknown"
        }
    }
}

enum ServiceEnergyLocationOutcome: Equatable {
    /// GPS_LOCATION 未授权（reasonCode = PRIVACY_NOT_GRANTED）
    case unauthorized
    /// 无值 / UNKNOWN / INVALID / 坐标越界 / 字段缺失
    case unavailable
    /// STALE（云端质量 STALE 或读侧 now > expiresAt）：作为车辆最后位置用于 nearby / 地图主标注
    case stale(ServiceEnergyLocation)
    /// FRESH / VALID：可用于 nearby 与地图标注
    case fresh(ServiceEnergyLocation)
}

/// 车辆位置五分支判定（纯函数，注入 `now` 便于测试）。
enum ServiceEnergyLocationPolicy {

    static let latitudeCode = "LOCATION_LATITUDE"
    static let longitudeCode = "LOCATION_LONGITUDE"
    static let privacyReasonCode = "PRIVACY_NOT_GRANTED"

    static func resolve(snapshot: VehicleStatusSnapshotDTO,
                        now: Date = Date()) -> ServiceEnergyLocationOutcome {
        let fields = snapshot.fields ?? []
        let locationFields = fields.filter {
            RemoteControlFieldCatalog.locationFieldCodes.contains($0.fieldCode.uppercased())
        }

        // 1) 未授权：位置字段隐私投影（value=null / quality=UNKNOWN / reasonCode=PRIVACY_NOT_GRANTED）
        if locationFields.contains(where: {
            ($0.reasonCode ?? "").trimmingCharacters(in: .whitespacesAndNewlines).uppercased() == privacyReasonCode
        }) {
            return .unauthorized
        }

        // 2) 无值 / 缺失字段 / 非法坐标 / 非 VALID/STALE 质量 → 位置不可用
        guard let latitudeField = locationFields.first(where: { $0.fieldCode.uppercased() == latitudeCode }),
              let longitudeField = locationFields.first(where: { $0.fieldCode.uppercased() == longitudeCode }),
              let latitude = decimalValue(latitudeField.value),
              let longitude = decimalValue(longitudeField.value),
              latitude.isFinite, longitude.isFinite,
              (-90.0...90.0).contains(latitude),
              (-180.0...180.0).contains(longitude) else {
            return .unavailable
        }

        let latitudeQuality = latitudeField.parsedQuality
        let longitudeQuality = longitudeField.parsedQuality
        let allowedQualities: [FieldQuality] = [.valid, .stale]
        guard allowedQualities.contains(latitudeQuality), allowedQualities.contains(longitudeQuality) else {
            return .unavailable
        }

        let expiresAt = [latitudeField.expiresDate, longitudeField.expiresDate]
            .compactMap { $0 }
            .min()
        let collectedAt = latitudeField.collectedDate
            ?? longitudeField.collectedDate
            ?? snapshot.snapshotDate

        let cloudStale = latitudeQuality == .stale || longitudeQuality == .stale
        let readSideStale = expiresAt.map { now > $0 } ?? false
        let isStale = cloudStale || readSideStale

        let location = ServiceEnergyLocation(latitude: latitude,
                                             longitude: longitude,
                                             quality: isStale ? .stale : .valid,
                                             collectedAt: collectedAt,
                                             expiresAt: expiresAt)
        return isStale ? .stale(location) : .fresh(location)
    }

    private static func decimalValue(_ value: AnyCodable?) -> Double? {
        switch value?.value {
        case let int as Int: return Double(int)
        case let double as Double: return double
        case let number as NSNumber: return number.doubleValue
        case let text as String: return Double(text.trimmingCharacters(in: .whitespacesAndNewlines))
        default: return nil
        }
    }
}

// MARK: - 站点视图状态 / 映射

struct ServiceEnergyPriceViewState: Equatable {
    let electricityFee: Double?
    let serviceFee: Double?
    let parkingFee: String?
    let currency: String?
    let unit: String?
    let known: Bool
}

struct ServiceEnergyStationViewState: Equatable, Identifiable {
    let id: String
    let name: String?
    let address: String?
    /// `distanceMeters` 唯一权威（不根据经纬度二次计算距离）
    let distanceMeters: Int?
    let idleGunCount: Int?
    let occupiedGunCount: Int?
    let unknownGunCount: Int?
    let price: ServiceEnergyPriceViewState?
    let simulated: Bool
    let sourceName: String?
    let sourceUpdateTime: Date?
    let latitude: Double?
    let longitude: Double?
    /// 站点 `id` 字段的字符串形式（优先 DTO.id；NATIVE / H5 跳转时作为 stationId 注入）
    var stationId: String? = nil
}

struct ServiceEnergyNearbyPage: Equatable {
    let station: ServiceEnergyStationViewState?
    let total: Int
    let radiusStationTotal: Int
}

enum ServiceEnergyMapper {

    static func map(_ dto: ServiceEnergyNearbyPageDTO) -> ServiceEnergyNearbyPage {
        let stations = dto.items.map(mapStation)
        // 服务端已按 distanceMeters 升序返回且 pageSize=1；客户端仅取主推首个，不重排 / 不二次计算距离
        let primary = stations.first
        return ServiceEnergyNearbyPage(station: primary,
                                       total: max(0, dto.total ?? 0),
                                       radiusStationTotal: max(0, dto.radiusStationTotal ?? 0))
    }

    static func mapStation(_ dto: ServiceEnergyStationDTO) -> ServiceEnergyStationViewState {
        let name = dto.stationName
        let fallbackId = dto.stationCode
            ?? dto.id
            ?? name
            ?? "energy_station"
        let stationId = dto.id ?? fallbackId
        let sourceType = dto.sourceType?.uppercased()
        let simulated = dto.simulated ?? (sourceType == "SELF_SIMULATED")
        return ServiceEnergyStationViewState(
            id: fallbackId,
            name: name,
            address: dto.address,
            distanceMeters: sanitizeNonNegative(dto.distanceMeters),
            idleGunCount: sanitizeNonNegative(dto.idleGunCount),
            occupiedGunCount: sanitizeNonNegative(dto.occupiedGunCount),
            unknownGunCount: sanitizeNonNegative(dto.unknownGunCount),
            price: dto.price.map(mapPrice),
            simulated: simulated,
            sourceName: dto.sourceName,
            sourceUpdateTime: parseDate(dto.sourceUpdateTime),
            latitude: dto.latitude,
            longitude: dto.longitude,
            stationId: stationId
        )
    }

    private static func mapPrice(_ dto: ServiceEnergyPriceDTO) -> ServiceEnergyPriceViewState {
        let known = dto.known ?? (dto.electricityFee != nil && dto.serviceFee != nil)
        return ServiceEnergyPriceViewState(electricityFee: dto.electricityFee,
                                           serviceFee: dto.serviceFee,
                                           parkingFee: dto.parkingFee,
                                           currency: dto.currency,
                                           unit: dto.unit,
                                           known: known)
    }

    private static func sanitizeNonNegative(_ value: Int?) -> Int? {
        guard let value, value >= 0 else { return nil }
        return value
    }

    private static func parseDate(_ text: String?) -> Date? {
        guard let text = text?.trimmingCharacters(in: .whitespacesAndNewlines), !text.isEmpty else { return nil }
        return TspManager.parseTimestamp(from: text)
    }
}

// MARK: - 状态机

struct ServiceEnergyContentState: Equatable {
    let config: ServiceEnergyConfig
    let location: ServiceEnergyLocation
    let station: ServiceEnergyStationViewState?
    let total: Int
    let radiusStationTotal: Int
}

enum ServiceEnergyState: Equatable {
    case loading
    /// 主推站点 / 附近总数（total > 0）
    case content(ServiceEnergyContentState)
    /// total=0 且 radiusStationTotal=0：附近暂无充电站
    case empty
    /// total=0 且 radiusStationTotal>0：半径内共有 N 个站点但暂无可确认可用站点
    case noAvailable(radiusStationTotal: Int)
    /// 数据源异常 / 状态未知 / 参数异常 / 配置异常（可重试或提示）
    case error(ServiceEnergyFailure)
    /// 未绑定车辆（本地无 VIN 零请求，或 TSP 401202）
    case unbound
    /// 未登录（802002 / 未登录本地判定）
    case loginRequired
    /// GPS_LOCATION 未授权（PRIVACY_NOT_GRANTED）
    case locationUnauthorized
    /// 无值 / UNKNOWN / INVALID / 坐标非法
    case locationUnavailable

    var isLoginActionRequired: Bool {
        switch self {
        case .loginRequired: return true
        case let .error(failure): return failure == .notLoggedIn
        default: return false
        }
    }

    var isBindActionRequired: Bool {
        switch self {
        case .unbound: return true
        case let .error(failure): return failure == .notBound
        default: return false
        }
    }

    var failure: ServiceEnergyFailure? {
        if case let .error(failure) = self { return failure }
        return nil
    }
}

// MARK: - 底部总数判定与展示（纯函数，便于断言）

enum ServiceEnergyFooter: Equatable {
    case empty
    case noAvailable(radiusStationTotal: Int)
    case total(Int)

    /// 双字段判定：
    /// - total=0 且 radiusStationTotal=0 → 附近暂无充电站
    /// - total=0 且 radiusStationTotal>0 → 半径内共有 N 个站点但暂无可确认可用站点
    /// - 否则展示 total
    static func resolve(total: Int, radiusStationTotal: Int) -> ServiceEnergyFooter {
        let total = max(0, total)
        let radiusTotal = max(0, radiusStationTotal)
        if total == 0, radiusTotal == 0 { return .empty }
        if total == 0, radiusTotal > 0 { return .noAvailable(radiusStationTotal: radiusTotal) }
        return .total(total)
    }
}

enum ServiceEnergyPresenter {

    static let unknownValueKey = "remote_field_value_unknown"

    static func footer(for state: ServiceEnergyState) -> ServiceEnergyFooter? {
        switch state {
        case .empty:
            return .empty
        case let .noAvailable(radiusStationTotal):
            return .noAvailable(radiusStationTotal: radiusStationTotal)
        case let .content(content):
            return ServiceEnergyFooter.resolve(total: content.total,
                                               radiusStationTotal: content.radiusStationTotal)
        default:
            return nil
        }
    }

    /// 距车距离仅由 `distanceMeters` 格式化，绝不使用经纬度二次计算
    static func distanceText(meters: Int?) -> String? {
        guard let meters, meters >= 0 else { return nil }
        if meters >= 1000 {
            let km = Double(meters) / 1000.0
            return String(format: "%.1f km", km)
        }
        return "\(meters) m"
    }

    static func gunCountText(_ count: Int?) -> String? {
        guard let count, count >= 0 else { return nil }
        return "\(count)"
    }

    /// 价格摘要（电费 + 服务费，缺失字段不猜值；停车费单独追加）
    static func priceText(_ price: ServiceEnergyPriceViewState?) -> String? {
        guard let price else { return nil }
        let hasElectricity = price.electricityFee != nil
        let hasService = price.serviceFee != nil
        guard hasElectricity || hasService else { return nil }
        let unit = price.unit?.trimmingCharacters(in: .whitespacesAndNewlines)
        var parts: [String] = []
        let electricityLabel = ServiceL10n.text(for: "service_energy_electricity_fee",
                                                fallbackKey: "service_energy_electricity_fee")
        let serviceLabel = ServiceL10n.text(for: "service_energy_fee_service",
                                            fallbackKey: "service_energy_fee_service")
        if let electricity = price.electricityFee {
            let value = ServiceEnergyNumberFormatting.canonicalDecimal(electricity, maximumFractionDigits: 2)
            parts.append("\(electricityLabel) \(value)")
        }
        if let service = price.serviceFee {
            let value = ServiceEnergyNumberFormatting.canonicalDecimal(service, maximumFractionDigits: 2)
            parts.append("\(serviceLabel) \(value)")
        }
        if let parking = price.parkingFee?.trimmingCharacters(in: .whitespacesAndNewlines), !parking.isEmpty {
            let parkingLabel = ServiceL10n.text(for: "service_energy_parking_fee",
                                                fallbackKey: "service_energy_parking_fee")
            parts.append("\(parkingLabel) \(parking)")
        }
        var text = parts.joined(separator: " + ")
        if let unit = unit, !unit.isEmpty {
            text += " \(unit)"
        }
        return text
    }

    /// 时间展示（本地时区，只读快照采集时间）
    static func timeText(_ date: Date?, timeZone: TimeZone = .current) -> String? {
        guard let date else { return nil }
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.timeZone = timeZone
        formatter.dateFormat = "yyyy-MM-dd HH:mm"
        return formatter.string(from: date)
    }
}
