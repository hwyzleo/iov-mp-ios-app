//
//  PushAPI.swift
//  iov
//
//  Created by CR IOS-APP-DSN-CR-036 on 2026/12/22.
//

import Foundation
import Alamofire

/// 设备推送端点（IOS-APP-DSN-CR-015 D-015-4）
enum PushEndpoint: APIEndpoint {
    case reportDevicePush(parameters: Parameters)

    var path: String { "/api/mobile/account/v1/devices/push" }
    var method: APIHTTPMethod { .post }

    var parameters: Parameters {
        switch self {
        case let .reportDevicePush(parameters):
            return parameters
        }
    }
}

/// 设备推送域 API 客户端（1 个接口）
struct PushAPI {

    private let client: any APIClientProtocol

    init(client: any APIClientProtocol = AppDependencies.shared.apiClient) {
        self.client = client
    }

    /// 上报 / 清除当前设备的推送端点。
    ///
    /// `POST /api/mobile/account/v1/devices/push`；公共头（`X-Device-Id` / `X-Client-Id` /
    /// `X-Client-Type`）与 token 有效性由 `APIClient` 统一处理。
    /// 清除时 `pushToken` 传空串（字段必须存在）。
    func reportDevicePush(_ request: DevicePushReportRequest) async -> Result<TspResponse<NoReply>, Error> {
        var parameters: Parameters = [
            "deviceId": request.deviceId,
            "pushToken": request.pushToken,
            "channel": request.channel,
            "appId": request.appId
        ]
        if let os = request.os, !os.isEmpty {
            parameters["os"] = os
        }
        return await client.request(PushEndpoint.reportDevicePush(parameters: parameters),
                                 as: TspResponse<NoReply>.self)
    }
}
