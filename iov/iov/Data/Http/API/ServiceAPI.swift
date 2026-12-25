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

/// 服务域 API 客户端（1 个接口）
///
/// - 公共头、Authorization 与 token 刷新由 `APIClient` 统一注入；
/// - 支持 `If-None-Match` / ETag / HTTP 304（304 无 `TspResponse` 包络）。
struct ServiceAPI {

    static let serviceBasePath = "/api/mobile/service/v1"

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
}
