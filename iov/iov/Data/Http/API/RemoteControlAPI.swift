//
//  RemoteControlAPI.swift
//  iov
//
//  Created by CR IOS-APP-DSN-CR-036 on 2026/12/22.
//

import Foundation
import Alamofire

/// 远程车辆操作域端点（IOS-APP-DSN-CR-036）
enum RemoteControlEndpoint: APIEndpoint {
    case submitOperation(parameters: Parameters, idempotencyKey: String)
    case queryOperation(operationId: String)
    case vehicleStatus(vin: String)
    case refreshVehicleStatus(vin: String, requestedFields: [String]?, idempotencyKey: String)

    var path: String {
        switch self {
        case .submitOperation:
            return RemoteControlAPI.remoteControlBasePath + "/operations"
        case let .queryOperation(operationId):
            let encoded = operationId.addingPercentEncoding(withAllowedCharacters: .alphanumerics) ?? operationId
            return RemoteControlAPI.remoteControlBasePath + "/operations/" + encoded
        case let .vehicleStatus(vin):
            let encoded = vin.addingPercentEncoding(withAllowedCharacters: .alphanumerics) ?? vin
            return RemoteControlAPI.remoteControlBasePath + "/vehicles/" + encoded + "/status"
        case let .refreshVehicleStatus(vin, _, _):
            let encoded = vin.addingPercentEncoding(withAllowedCharacters: .alphanumerics) ?? vin
            return RemoteControlAPI.remoteControlBasePath + "/vehicles/" + encoded + "/status/refresh"
        }
    }

    var method: APIHTTPMethod {
        switch self {
        case .queryOperation, .vehicleStatus:
            return .get
        case .submitOperation, .refreshVehicleStatus:
            return .post
        }
    }

    var parameters: Parameters {
        switch self {
        case let .submitOperation(parameters, _):
            return parameters
        case .queryOperation, .vehicleStatus:
            return [:]
        case let .refreshVehicleStatus(vin, requestedFields, _):
            let request = RemoteOperationSubmitRequest(vin: vin,
                                                       operationType: RemoteOperationType.stateRefresh.rawValue,
                                                       targets: nil,
                                                       requestedFields: requestedFields)
            return TspManager.model2Dic(request) ?? [:]
        }
    }

    var extraHeaders: HTTPHeaders? {
        switch self {
        case let .submitOperation(_, idempotencyKey), let .refreshVehicleStatus(_, _, idempotencyKey):
            var headers = HTTPHeaders()
            headers["Idempotency-Key"] = idempotencyKey
            return headers
        case .queryOperation, .vehicleStatus:
            return nil
        }
    }

    /// 状态快照可能包含位置坐标（IOS-APP-DSN-CR-045 §53.5 日志不得记录坐标），不输出响应体
    var logResponseBody: Bool {
        switch self {
        case .vehicleStatus:
            return false
        default:
            return true
        }
    }
}

/// 远程车辆操作域 API 客户端（4 个接口）
struct RemoteControlAPI {

    static let remoteControlBasePath = "/api/mobile/remote-operation/v1"

    private let client: any APIClientProtocol

    init(client: any APIClientProtocol = AppDependencies.shared.apiClient) {
        self.client = client
    }

    /// 提交操作：一次意图一次提交，必带 `Idempotency-Key`；成功与幂等回放均为 202
    func submitRemoteOperation(vin: String,
                               request: RemoteOperationSubmitRequest,
                               idempotencyKey: String) async -> Result<RemoteControlHTTPEnvelope<RemoteOperationAcceptedDTO>, Error> {
        let parameters = TspManager.model2Dic(request) ?? [:]
        let result: Result<TspManager.MetadataEnvelope<RemoteOperationAcceptedDTO>, Error> =
            await client.sendWithMetadata(RemoteControlEndpoint.submitOperation(parameters: parameters, idempotencyKey: idempotencyKey),
                                          as: RemoteOperationAcceptedDTO.self)
        return Self.map(result)
    }

    /// 查询操作（`operationId` 进路径前按 alphanumerics 编码）
    func queryRemoteOperation(operationId: String) async -> Result<RemoteControlHTTPEnvelope<RemoteOperationDTO>, Error> {
        let result: Result<TspManager.MetadataEnvelope<RemoteOperationDTO>, Error> =
            await client.sendWithMetadata(RemoteControlEndpoint.queryOperation(operationId: operationId),
                                          as: RemoteOperationDTO.self)
        return Self.map(result)
    }

    /// 读取车况快照（字段 / 能力目录唯一事实来源）
    func getVehicleStatus(vin: String) async -> Result<RemoteControlHTTPEnvelope<VehicleStatusSnapshotDTO>, Error> {
        let result: Result<TspManager.MetadataEnvelope<VehicleStatusSnapshotDTO>, Error> =
            await client.sendWithMetadata(RemoteControlEndpoint.vehicleStatus(vin: vin),
                                          as: VehicleStatusSnapshotDTO.self)
        return Self.map(result)
    }

    /// 刷新车况快照：等价 `POST /operations` + `operationType=STATE_REFRESH`，返回 202 + 同一 OperationVo
    /// （**不返回字段**；随后必须再读一次 `GET status`）
    func refreshVehicleStatus(vin: String,
                              requestedFields: [String]?,
                              idempotencyKey: String) async -> Result<RemoteControlHTTPEnvelope<RemoteOperationAcceptedDTO>, Error> {
        let result: Result<TspManager.MetadataEnvelope<RemoteOperationAcceptedDTO>, Error> =
            await client.sendWithMetadata(RemoteControlEndpoint.refreshVehicleStatus(vin: vin,
                                                                                     requestedFields: requestedFields,
                                                                                     idempotencyKey: idempotencyKey),
                                          as: RemoteOperationAcceptedDTO.self)
        return Self.map(result)
    }

    // MARK: - Private

    private static func map<T: Codable>(_ result: Result<TspManager.MetadataEnvelope<T>, Error>) -> Result<RemoteControlHTTPEnvelope<T>, Error> {
        switch result {
        case let .success(payload):
            return .success(RemoteControlHTTPEnvelope(statusCode: payload.metadata.statusCode,
                                                      headers: payload.metadata.headers,
                                                      envelope: payload.response,
                                                      rawData: payload.metadata.data))
        case let .failure(error):
            return .failure(error)
        }
    }
}
