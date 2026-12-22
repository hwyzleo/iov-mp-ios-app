//
//  VehicleBodyAPI.swift
//  iov
//
//  Created by CR IOS-APP-DSN-CR-036 on 2026/12/22.
//

import Foundation
import Alamofire

/// MDM 车体图渲染清单端点（IOS-APP-DSN-CR-021 §29.4）
enum VehicleBodyEndpoint: APIEndpoint {
    case resolve(parameters: Parameters)

    var path: String { "/api/mobile/vehicleBody/v1/resolve" }
    var method: APIHTTPMethod { .post }

    var parameters: Parameters {
        switch self {
        case let .resolve(parameters):
            return parameters
        }
    }
}

/// 车体图域 API 客户端（1 个接口）
struct VehicleBodyAPI {

    private let client: any APIClientProtocol

    init(client: any APIClientProtocol = AppDependencies.shared.apiClient) {
        self.client = client
    }

    /// MDM 移动端车体图渲染清单（MDM-DSN-CR-044）。
    ///
    /// `POST /api/mobile/vehicleBody/v1/resolve`；入参为字典，由 `VehicleBodyLocator` 纯函数构造，
    /// 两种定位形态互斥（configurationCode / modelCode + bodyColorOptionCode）。
    /// 成功码为 `000000`；`812151 / 812154 / 812155` 等业务码由 Service 统一降级，不新增全局错误码表。
    func resolveVehicleBody(_ parameters: [String: Any]) async -> Result<TspResponse<VehicleBodyResolveResponse>, Error> {
        await client.request(VehicleBodyEndpoint.resolve(parameters: parameters),
                          as: TspResponse<VehicleBodyResolveResponse>.self)
    }
}
