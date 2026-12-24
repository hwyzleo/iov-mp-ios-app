//
//  VehicleBindingAPI.swift
//  iov
//
//  Created by CR IOS-APP-DSN-CR-036 on 2026/12/22.
//

import Foundation
import Alamofire

/// 绑车激活域端点（IOS-APP-DSN-CR-036；IOV-TSP-DSN-CR-028 新增 bindings / nickname）
enum VehicleBindingEndpoint: APIEndpoint {
    case queryUserVehicleRelation(vin: String)
    case queryUserVehicleBindings
    case updateVehicleNickname(vin: String, vehicleNickname: String)
    case scanActivationSession(qrToken: String)
    case cancelActivationSession(sessionId: String)
    case confirmVehicleBinding(sessionId: String, idempotencyKey: String)
    case queryBindingOperation(operationId: String)

    var path: String {
        switch self {
        case .queryUserVehicleRelation:
            return "/api/mobile/activation/v1/binding"
        case .queryUserVehicleBindings:
            return "/api/mobile/activation/v1/bindings"
        case .updateVehicleNickname:
            return "/api/mobile/activation/v1/binding/nickname"
        case .scanActivationSession:
            return "/api/mobile/activation/v1/session/scan"
        case let .cancelActivationSession(sessionId):
            let encoded = sessionId.addingPercentEncoding(withAllowedCharacters: .alphanumerics) ?? sessionId
            return "/api/mobile/activation/v1/session/cancel?sessionId=\(encoded)"
        case .confirmVehicleBinding:
            return "/api/mobile/activation/v1/binding/confirm"
        case let .queryBindingOperation(operationId):
            let encoded = operationId.addingPercentEncoding(withAllowedCharacters: .alphanumerics) ?? operationId
            return "/api/mobile/activation/v1/binding/operations/\(encoded)"
        }
    }

    var method: APIHTTPMethod {
        switch self {
        case .queryUserVehicleRelation, .queryUserVehicleBindings, .queryBindingOperation:
            return .get
        case .updateVehicleNickname:
            return .put
        case .scanActivationSession, .cancelActivationSession, .confirmVehicleBinding:
            return .post
        }
    }

    var parameters: Parameters {
        switch self {
        case let .queryUserVehicleRelation(vin):
            return ["vin": vin]
        case .queryUserVehicleBindings:
            return [:]
        case let .updateVehicleNickname(vin, vehicleNickname):
            return ["vin": vin, "vehicleNickname": vehicleNickname]
        case let .scanActivationSession(qrToken):
            return ["qrToken": qrToken]
        case .cancelActivationSession, .queryBindingOperation:
            return [:]
        case let .confirmVehicleBinding(sessionId, idempotencyKey):
            return ["sessionId": sessionId, "idempotencyKey": idempotencyKey]
        }
    }
}

/// 绑车激活域 API 客户端（5 个接口）
struct VehicleBindingAPI {

    private let client: any APIClientProtocol

    init(client: any APIClientProtocol = AppDependencies.shared.apiClient) {
        self.client = client
    }

    /// 查询当前账号在指定 VIN 上的人车关系（IOV-TSP-DSN-CR-018）
    /// GET /api/mobile/activation/v1/binding?vin=...
    /// - accountId 只取登录态；VIN 必须为单个合法 17 位值
    func queryUserVehicleRelation(vin: String) async -> Result<TspResponse<UserVehicleRelationResult>, Error> {
        await client.request(VehicleBindingEndpoint.queryUserVehicleRelation(vin: vin),
                          as: TspResponse<UserVehicleRelationResult>.self)
    }

    /// 查询当前账号全部有效绑定车辆及昵称（IOV-TSP-DSN-CR-028）
    /// GET /api/mobile/activation/v1/bindings
    func queryUserVehicleBindings() async -> Result<TspResponse<[VehicleBindingItemResult]>, Error> {
        await client.request(VehicleBindingEndpoint.queryUserVehicleBindings,
                          as: TspResponse<[VehicleBindingItemResult]>.self)
    }

    /// 设置或清除当前账号下指定车辆的昵称（IOV-TSP-DSN-CR-028）
    /// PUT /api/mobile/activation/v1/binding/nickname
    /// - vehicleNickname 为 nil 时发送空串，服务端按清除处理
    func updateVehicleNickname(vin: String,
                               vehicleNickname: String?) async -> Result<TspResponse<VehicleNicknameResult>, Error> {
        await client.request(VehicleBindingEndpoint.updateVehicleNickname(vin: vin,
                                                                        vehicleNickname: vehicleNickname ?? ""),
                          as: TspResponse<VehicleNicknameResult>.self)
    }

    /// 扫码认领激活会话并获取最小待确认车辆信息
    /// POST /api/mobile/activation/v1/session/scan
    func scanActivationSession(qrToken: String) async -> Result<TspResponse<ActivationScanResult>, Error> {
        await client.request(VehicleBindingEndpoint.scanActivationSession(qrToken: qrToken),
                          as: TspResponse<ActivationScanResult>.self)
    }

    /// 取消激活会话（不修改已有云端关系）
    /// POST /api/mobile/activation/v1/session/cancel?sessionId=...
    func cancelActivationSession(sessionId: String) async -> Result<TspResponse<Bool>, Error> {
        await client.request(VehicleBindingEndpoint.cancelActivationSession(sessionId: sessionId),
                          as: TspResponse<Bool>.self)
    }

    /// 确认绑定（幂等：同一 idempotencyKey + 同内容返回原结果）
    /// POST /api/mobile/activation/v1/binding/confirm
    func confirmVehicleBinding(sessionId: String,
                               idempotencyKey: String) async -> Result<TspResponse<ActivationConfirmResult>, Error> {
        await client.request(VehicleBindingEndpoint.confirmVehicleBinding(sessionId: sessionId, idempotencyKey: idempotencyKey),
                          as: TspResponse<ActivationConfirmResult>.self)
    }

    /// 查询绑定操作权威结果（仅本人操作；查询不到不等于已失败）
    /// GET /api/mobile/activation/v1/binding/operations/{operationId}
    func queryBindingOperation(operationId: String) async -> Result<TspResponse<ActivationOperationResult>, Error> {
        await client.request(VehicleBindingEndpoint.queryBindingOperation(operationId: operationId),
                          as: TspResponse<ActivationOperationResult>.self)
    }
}
