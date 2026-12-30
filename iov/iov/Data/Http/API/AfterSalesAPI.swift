//
//  AfterSalesAPI.swift
//  iov
//
//  Created by CR IOS-APP-DSN-CR-048 on 2026/12/30.
//
//  售后服务网点域 API（第 16 个分域 API client，AFS-ASC-DSN-CR-002 / EDD-SGW-DSN-CR-010）：
//  - GET /api/mobile/service-network/v1/list?lng=&lat=&radiusMeters=
//  - GET /api/mobile/service-network/v1/{dealershipCode}
//

import Foundation
import Alamofire

/// 本地参数拦截错误（不发起网络请求）
enum AfterSalesAPIError: Error, Equatable {
    case invalidParameters
}

/// 售后服务网点端点（基础路径 `/api/mobile/service-network/v1`）。
enum AfterSalesEndpoint: APIEndpoint {
    case list(lng: String, lat: String, radiusMeters: String)
    case store(dealershipCode: String)

    var path: String {
        switch self {
        case .list:
            return AfterSalesAPI.serviceNetworkBasePath + "/list"
        case let .store(dealershipCode):
            return AfterSalesAPI.serviceNetworkBasePath + "/" + APIPath.encodePathSegment(dealershipCode)
        }
    }

    var method: APIHTTPMethod { .get }

    var parameters: Parameters {
        switch self {
        case let .list(lng, lat, radiusMeters):
            return [
                "lng": lng,
                "lat": lat,
                "radiusMeters": radiusMeters
            ]
        case .store:
            return [:]
        }
    }

    /// 坐标 / 门店详情响应可能含位置信息，不输出响应体
    var logResponseBody: Bool { false }

    /// 附近查询参数含车辆位置坐标，不输出请求参数
    var logRequestDetails: Bool { false }

    var authMode: APIAuthMode { .standard }
}

/// 售后服务网点 API 客户端（2 个端点）。
///
/// - 公共头、Authorization 与 token 刷新由 `APIClient` 统一注入；
/// - `radiusMeters` 直接传整数米规范字符串（不做能源 km 换算）；
/// - 空 / 非法参数本地拦截，零请求。
struct AfterSalesAPI {

    static let basePath = "/api/mobile/service-network/v1"
    static let serviceNetworkBasePath = basePath
    static let minRadiusMeters = 100
    static let maxRadiusMeters = 50000

    private let client: any APIClientProtocol

    init(client: any APIClientProtocol = AppDependencies.shared.apiClient) {
        self.client = client
    }

    /// 附近售后网点列表（带定位：lng / lat 成对、radiusMeters 整数米）。
    func list(lng: String,
              lat: String,
              radiusMeters: String) async -> Result<TspManager.MetadataEnvelope<[ServiceAfterSalesStoreDTO]>, Error> {
        guard let normalized = Self.normalizedNearbyQuery(lng: lng, lat: lat, radiusMeters: radiusMeters) else {
            return .failure(AfterSalesAPIError.invalidParameters)
        }
        let endpoint = AfterSalesEndpoint.list(lng: normalized.lng,
                                               lat: normalized.lat,
                                               radiusMeters: normalized.radiusMeters)
        return await client.sendWithMetadata(endpoint, as: [ServiceAfterSalesStoreDTO].self)
    }

    /// 附近售后网点列表（数值入参便利重载；内部仍按规范字符串请求）。
    func list(lng: Double,
              lat: Double,
              radiusMeters: Int) async -> Result<TspManager.MetadataEnvelope<[ServiceAfterSalesStoreDTO]>, Error> {
        guard lng.isFinite, lat.isFinite,
              (-180.0...180.0).contains(lng),
              (-90.0...90.0).contains(lat),
              (Self.minRadiusMeters...Self.maxRadiusMeters).contains(radiusMeters) else {
            return .failure(AfterSalesAPIError.invalidParameters)
        }
        let lngText = ServiceEnergyNumberFormatting.canonicalDecimal(lng, maximumFractionDigits: 6)
        let latText = ServiceEnergyNumberFormatting.canonicalDecimal(lat, maximumFractionDigits: 6)
        return await list(lng: lngText, lat: latText, radiusMeters: String(radiusMeters))
    }

    /// 售后门店详情（`dealershipCode` 路径段百分号编码；空值本地拦截）。
    func store(dealershipCode: String) async -> Result<TspManager.MetadataEnvelope<ServiceAfterSalesStoreDTO>, Error> {
        let trimmed = dealershipCode.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else {
            return .failure(AfterSalesAPIError.invalidParameters)
        }
        return await client.sendWithMetadata(AfterSalesEndpoint.store(dealershipCode: trimmed),
                                             as: ServiceAfterSalesStoreDTO.self)
    }

    // MARK: - 参数规范化

    struct NormalizedNearbyQuery: Equatable {
        let lng: String
        let lat: String
        let radiusMeters: String
    }

    static func normalizedNearbyQuery(lng: String, lat: String, radiusMeters: String) -> NormalizedNearbyQuery? {
        guard let parsedLng = parseDecimalCoordinate(lng, limit: 180),
              let parsedLat = parseDecimalCoordinate(lat, limit: 90),
              let parsedRadius = parseRadiusMeters(radiusMeters) else {
            return nil
        }
        return NormalizedNearbyQuery(
            lng: ServiceEnergyNumberFormatting.canonicalDecimal(parsedLng, maximumFractionDigits: 6),
            lat: ServiceEnergyNumberFormatting.canonicalDecimal(parsedLat, maximumFractionDigits: 6),
            radiusMeters: String(parsedRadius)
        )
    }

    static func parseDecimalCoordinate(_ raw: String, limit: Double) -> Double? {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        var seenDot = false
        var seenDigit = false
        for (index, scalar) in trimmed.unicodeScalars.enumerated() {
            if scalar == "-" {
                guard index == 0 else { return nil }
            } else if scalar == "." {
                guard !seenDot else { return nil }
                seenDot = true
            } else if scalar.value >= 48, scalar.value <= 57 {
                seenDigit = true
            } else {
                return nil
            }
        }
        guard seenDigit, let value = Double(trimmed), value.isFinite, abs(value) <= limit else {
            return nil
        }
        return value
    }

    static func parseRadiusMeters(_ raw: String) -> Int? {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty,
              trimmed.unicodeScalars.allSatisfy({ $0.value >= 48 && $0.value <= 57 }),
              let value = Int(trimmed),
              (minRadiusMeters...maxRadiusMeters).contains(value) else {
            return nil
        }
        return value
    }
}
