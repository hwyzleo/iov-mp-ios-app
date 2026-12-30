//
//  AppVersionAPI.swift
//  iov
//
//  Created by CR IOS-APP-DSN-CR-049 on 2026/12/30.
//
//  App 版本检查域 API（第 17 个分域 API client）：
//  - GET /api/mobile/app/version/v1/check?platform=IOS&channel=APP_STORE&currentVersion=&buildNumber=
//  - 匿名请求：使用 `.anonymous`，不携带 Authorization、不触发 token 刷新
//

import Foundation
import Alamofire

/// 本地参数拦截错误（不发起网络请求）
enum AppVersionAPIError: Error, Equatable {
    case invalidParameters
}

/// App 版本检查端点（基础路径 `/api/mobile/app/version/v1`）
enum AppVersionEndpoint: APIEndpoint {
    case check(platform: String, channel: String, currentVersion: String, buildNumber: String?)

    var path: String {
        AppVersionAPI.checkPath
    }

    var method: APIHTTPMethod { .get }

    var parameters: Parameters {
        switch self {
        case let .check(platform, channel, currentVersion, buildNumber):
            var query: Parameters = [
                "platform": platform,
                "channel": channel,
                "currentVersion": currentVersion
            ]
            if let buildNumber = buildNumber, !buildNumber.isEmpty {
                query["buildNumber"] = buildNumber
            }
            return query
        }
    }

    /// 仅版本元数据，默认关闭响应体日志
    var logResponseBody: Bool { false }

    /// 匿名检查：不注入凭证、不触发 token 刷新
    var authMode: APIAuthMode { .anonymous }
}

/// App 版本检查 API 客户端（1 个端点）
struct AppVersionAPI {

    static let basePath = "/api/mobile/app/version/v1"
    static let checkPath = "/api/mobile/app/version/v1/check"

    private let client: any APIClientProtocol

    init(client: any APIClientProtocol = AppDependencies.shared.apiClient) {
        self.client = client
    }

    /// 检查更新：platform / channel / currentVersion 非空，currentVersion 必须三段数字；
    /// buildNumber 可选（trim 后非空才携带）；非法参数本地拦截零请求。
    func check(platform: String,
               channel: String,
               currentVersion: String,
               buildNumber: String? = nil) async -> Result<TspManager.MetadataEnvelope<AppVersionCheckDTO>, Error> {
        let normalizedPlatform = platform.trimmingCharacters(in: .whitespacesAndNewlines)
        let normalizedChannel = channel.trimmingCharacters(in: .whitespacesAndNewlines)
        let normalizedVersion = currentVersion.trimmingCharacters(in: .whitespacesAndNewlines)
        let normalizedBuild = buildNumber?.trimmingCharacters(in: .whitespacesAndNewlines)
        let effectiveBuild = (normalizedBuild?.isEmpty == false) ? normalizedBuild : nil

        guard !normalizedPlatform.isEmpty,
              !normalizedChannel.isEmpty,
              AppVersionVersion.isValidThreePartNumeric(normalizedVersion) else {
            return .failure(AppVersionAPIError.invalidParameters)
        }

        let endpoint = AppVersionEndpoint.check(platform: normalizedPlatform,
                                                channel: normalizedChannel,
                                                currentVersion: normalizedVersion,
                                                buildNumber: effectiveBuild)
        return await client.sendWithMetadata(endpoint, as: AppVersionCheckDTO.self)
    }
}
