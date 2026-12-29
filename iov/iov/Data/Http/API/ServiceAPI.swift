//
//  ServiceAPI.swift
//  iov
//
//  Created by CR IOS-APP-DSN-CR-044 on 2026/12/25.
//

import Foundation
import Alamofire

/// 服务域端点（IOS-APP-DSN-CR-044，基础路径 `/api/mobile/service/v1`）
enum ServiceEndpoint: APIEndpoint {
    /// 当前发布且命中的服务页
    case currentPage

    var path: String {
        switch self {
        case .currentPage:
            return ServiceAPI.serviceBasePath + "/pages/current"
        }
    }

    var method: APIHTTPMethod { .get }

    /// 服务页为服务端求值只读配置：客户端不传车主 / 绑定 / 车型 / 地域 / AB 等定向参数
    var parameters: Parameters { [:] }

    var logResponseBody: Bool { false }
}

/// 能源附近站点端点（IOV-ES-DSN-CR-003）
///
/// `radius` 单位为 km（组件层 `radiusMeters / 1000`）；仅传受控查询参数，
/// 坐标只通过请求参数发送，不写日志。
enum ServiceEnergyEndpoint: APIEndpoint {
    case nearbyStations(lng: String, lat: String, radiusKm: String,
                        onlyAvailable: Bool, sourceScope: String,
                        pageNum: Int, pageSize: Int)

    var path: String {
        switch self {
        case .nearbyStations:
            return ServiceAPI.energyBasePath + "/stations/nearby"
        }
    }

    var method: APIHTTPMethod { .get }

    var parameters: Parameters {
        switch self {
        case let .nearbyStations(lng, lat, radiusKm, onlyAvailable, sourceScope, pageNum, pageSize):
            return [
                "lng": lng,
                "lat": lat,
                "radius": radiusKm,
                "onlyAvailable": onlyAvailable ? "true" : "false",
                "sourceScope": sourceScope,
                "pageNum": String(pageNum),
                "pageSize": String(pageSize)
            ]
        }
    }

    var logResponseBody: Bool { false }
}

/// 服务域 API 客户端（服务页 + 能源 nearby）
///
/// - 公共头、Authorization 与 token 刷新由 `APIClient` 统一注入；
/// - 支持 `If-None-Match` / ETag / HTTP 304（304 无 `TspResponse` 包络）；
/// - 能源 nearby 通过受控查询参数请求，坐标不进日志。
struct ServiceAPI {

    static let serviceBasePath = "/api/mobile/service/v1"
    static let energyBasePath = "/api/mobile/energy/v1"

    private let client: any APIClientProtocol

    init(client: any APIClientProtocol = AppDependencies.shared.apiClient) {
        self.client = client
    }

    /// 当前服务页（条件 GET）
    func serviceCurrentPage(ifNoneMatch: String?) async -> Result<TspManager.ConditionalGetOutcome<ServicePageDTO>, Error> {
        await client.conditionalGet(ServiceEndpoint.currentPage,
                                    ifNoneMatch: ifNoneMatch,
                                    as: ServicePageDTO.self)
    }

    /// 附近站点查询（`pageNum=1&pageSize=1` 取主推站点并读取页级 total/radiusStationTotal）
    func nearbyStations(lng: Double,
                        lat: Double,
                        radiusKm: Double,
                        onlyAvailable: Bool,
                        sourceScope: ServiceEnergySourceScope,
                        pageNum: Int = 1,
                        pageSize: Int = 1) async -> Result<TspManager.MetadataEnvelope<ServiceEnergyNearbyPageDTO>, Error> {
        let endpoint = ServiceEnergyEndpoint.nearbyStations(
            lng: ServiceEnergyNumberFormatting.canonicalDecimal(lng, maximumFractionDigits: 6),
            lat: ServiceEnergyNumberFormatting.canonicalDecimal(lat, maximumFractionDigits: 6),
            radiusKm: ServiceEnergyNumberFormatting.canonicalDecimal(radiusKm, maximumFractionDigits: 3),
            onlyAvailable: onlyAvailable,
            sourceScope: sourceScope.rawValue,
            pageNum: pageNum,
            pageSize: pageSize
        )
        return await client.sendWithMetadata(endpoint, as: ServiceEnergyNearbyPageDTO.self)
    }
}
