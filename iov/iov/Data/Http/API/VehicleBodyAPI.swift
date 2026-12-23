//
//  VehicleBodyAPI.swift
//  iov
//
//  Created by CR IOS-APP-DSN-CR-036 on 2026/12/22.
//

import Foundation
import Alamofire

/// MDM 车体图渲染清单端点（IOS-APP-DSN-CR-021 §29.4 / IOS-APP-DSN-CR-037 §45.3）
enum VehicleBodyEndpoint: APIEndpoint {
    case resolve(parameters: Parameters)
    case resolveModel3d(parameters: Parameters)
    case reissueModel3d(model3dId: String)

    var path: String {
        switch self {
        case .resolve:
            return "/api/mobile/vehicleBody/v1/resolve"
        case .resolveModel3d:
            return "/api/mobile/vehicleBody/v1/models3d/resolve"
        case let .reissueModel3d(model3dId):
            return "/api/mobile/vehicleBody/v1/models3d/" + APIPath.encodePathSegment(model3dId)
        }
    }

    var method: APIHTTPMethod {
        switch self {
        case .resolve, .resolveModel3d:
            return .post
        case .reissueModel3d:
            return .get
        }
    }

    var parameters: Parameters {
        switch self {
        case let .resolve(parameters):
            return parameters
        case let .resolveModel3d(parameters):
            return parameters
        case .reissueModel3d:
            return [:]
        }
    }
}

/// 车体图域 API 客户端（2D 清单 1 个接口 + 3D 车模 2 个接口）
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

    /// MDM 移动端 3D 车模解析（MDM-DSN-CR-045 补充修订 / IOS-APP-DSN-CR-037 §45.3）。
    ///
    /// `POST /api/mobile/vehicleBody/v1/models3d/resolve`；入参二选一：
    /// `configurationCode` 或显式 `modelCode`（+ `variantCode` / `bodyColorOptionCode`）。
    /// 成功码 `000000`；`812159 / 812161 / 812162 / 812154` 等由 Service 统一降级为不可用。
    func resolveVehicleBodyModel3d(_ parameters: [String: Any]) async -> Result<TspResponse<VehicleBodyModel3dBean>, Error> {
        await client.request(VehicleBodyEndpoint.resolveModel3d(parameters: parameters),
                          as: TspResponse<VehicleBodyModel3dBean>.self)
    }

    /// 按 `model3dId` 重新签发短期下载地址（`GET /api/mobile/vehicleBody/v1/models3d/{id}`）。
    func reissueVehicleBodyModel3d(model3dId: String) async -> Result<TspResponse<VehicleBodyModel3dBean>, Error> {
        await client.request(VehicleBodyEndpoint.reissueModel3d(model3dId: model3dId),
                          as: TspResponse<VehicleBodyModel3dBean>.self)
    }
}
