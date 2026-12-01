//
//  RemoteControlService.swift
//  iov
//
//  Created by CR IOS-APP-DSN-CR-014 on 2026/11/30.
//
//  远控服务实现（IOS-APP-DSN-CR-014 §11 / D-014-1）
//
//  **不提供 mock 成功实现**：车控与快照链路无条件走真实请求，与 `AppGlobalState.isMock` 解耦
//  （§13.3：不得在 Release 包内提供把车控切回 mock 的开关）。
//

import Foundation

/// `RemoteControlServiceProtocol` 的真实实现（提交 / 查询）
final class RealRemoteControlService: RemoteControlServiceProtocol {

    func submitOperation(vin: String,
                         request: RemoteOperationSubmitRequest,
                         idempotencyKey: String,
                         completion: @escaping (Result<RemoteControlHTTPEnvelope<RemoteOperationAcceptedDTO>, Error>) -> Void) {
        TspApi.submitRemoteOperation(vin: vin,
                                     request: request,
                                     idempotencyKey: idempotencyKey,
                                     completion: completion)
    }

    func queryOperation(operationId: String,
                        completion: @escaping (Result<RemoteControlHTTPEnvelope<RemoteOperationDTO>, Error>) -> Void) {
        TspApi.queryRemoteOperation(operationId: operationId, completion: completion)
    }
}

/// `StatusSnapshotServiceProtocol` 的真实实现（读取 / 刷新）
final class RealStatusSnapshotService: StatusSnapshotServiceProtocol {

    func getSnapshot(vin: String,
                     completion: @escaping (Result<RemoteControlHTTPEnvelope<VehicleStatusSnapshotDTO>, Error>) -> Void) {
        TspApi.getVehicleStatus(vin: vin, completion: completion)
    }

    func refreshSnapshot(vin: String,
                         requestedFields: [String]?,
                         idempotencyKey: String,
                         completion: @escaping (Result<RemoteControlHTTPEnvelope<RemoteOperationAcceptedDTO>, Error>) -> Void) {
        TspApi.refreshVehicleStatus(vin: vin,
                                    requestedFields: requestedFields,
                                    idempotencyKey: idempotencyKey,
                                    completion: completion)
    }
}
