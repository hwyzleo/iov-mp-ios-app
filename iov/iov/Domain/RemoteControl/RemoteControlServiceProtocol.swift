//
//  RemoteControlServiceProtocol.swift
//  iov
//
//  Created by CR IOS-APP-DSN-CR-014 on 2026/11/30.
//
//  远控服务边界（IOS-APP-DSN-CR-014 §6 / D-014-1）
//
//  - 协议在 Domain，实现在 Data（`RealRemoteControlService` / `RealStatusSnapshotService`）；
//  - **不提供** mock 成功实现：车控与快照链路无条件走真实请求（§13.3，与 `isGlobalMock` 解耦）；
//  - 协议返回值保留 HTTP 状态与响应头，供 202 判定与 `701003` 的 `Retry-After` 读取。
//

import Foundation

/// 一次远控请求的原始结果（保留 HTTP 元信息，业务码在 `envelope.code`）
struct RemoteControlHTTPEnvelope<Model: Codable> {
    var statusCode: Int
    var headers: [String: String]
    var envelope: TspResponse<Model>
    /// 原始响应体：仅用于读取错误附加信息（如 `401205` 的 `inFlightOperationId`）
    var rawData: Data?

    func headerValue(_ name: String) -> String? {
        headers.first { $0.key.caseInsensitiveCompare(name) == .orderedSame }?.value
    }

    var retryAfter: String? { headerValue("Retry-After") }

    /// 202 = 已受理（不等于已执行）
    var isAccepted: Bool { statusCode == 202 }

    var code: String { envelope.code }
    var isBusinessSuccess: Bool { envelope.code == "000000" }
}

/// 提交 / 查询操作
protocol RemoteControlServiceProtocol {
    /// `POST /api/mobile/remote-operation/v1/operations`（必带 `Idempotency-Key`）
    func submitOperation(vin: String,
                         request: RemoteOperationSubmitRequest,
                         idempotencyKey: String,
                         completion: @escaping (Result<RemoteControlHTTPEnvelope<RemoteOperationAcceptedDTO>, Error>) -> Void)

    /// `GET /api/mobile/remote-operation/v1/operations/{operationId}`（唯一终态事实来源）
    func queryOperation(operationId: String,
                        completion: @escaping (Result<RemoteControlHTTPEnvelope<RemoteOperationDTO>, Error>) -> Void)
}

/// 读取 / 刷新快照
protocol StatusSnapshotServiceProtocol {
    /// `GET /api/mobile/remote-operation/v1/vehicles/{vin}/status`
    func getSnapshot(vin: String,
                     completion: @escaping (Result<RemoteControlHTTPEnvelope<VehicleStatusSnapshotDTO>, Error>) -> Void)

    /// `POST /api/mobile/remote-operation/v1/vehicles/{vin}/status/refresh`
    /// 等价 `POST /operations` + `operationType=STATE_REFRESH`；**必带** `Idempotency-Key`，返回 202 + 同一 OperationVo
    func refreshSnapshot(vin: String,
                         requestedFields: [String]?,
                         idempotencyKey: String,
                         completion: @escaping (Result<RemoteControlHTTPEnvelope<RemoteOperationAcceptedDTO>, Error>) -> Void)
}

/// 未终态操作上下文的持久化边界（实现见 `RemoteOperationContextStore`）
protocol RemoteOperationContextStoring: AnyObject {
    func loadAll() -> [RemoteOperationContext]
    func upsert(_ context: RemoteOperationContext)
    func remove(operationId: String)
    func removeAll()
    /// 删除超出 TTL（`expiresAt + 24h`）与归属不符的记录；返回被清理的 operationId
    @discardableResult
    func purge(now: Date, accountOwner: String?) -> [String]
}
