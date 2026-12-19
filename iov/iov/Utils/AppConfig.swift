//
//  AppConfig.swift
//  iov
//
//  Created by CR IOS-APP-DSN-CR-001 on 2026/11/9.
//

import Foundation

/// 构建配置读取（IOS-APP-DSN-CR-001 §6.2）
/// X-Client-Id 必须来自构建配置，且与 CIAM 客户端允许清单一致。
struct AppConfig {

    /// TSP 客户端标识的默认值，保持与当前已上线行为一致
    static let defaultTspClientId = "iphone-capp"

    /// 服务网关默认地址（Info.plist 缺失 / 空 / 占位符时回落）
    static let defaultBaseURL = "https://sgw.openiov.top"

    /// Info.plist 中的客户端标识（由构建配置 TSP_CLIENT_ID 注入）
    static var tspClientId: String {
        resolveString(key: "TSPServerClientId", info: Bundle.main.infoDictionary) ?? defaultTspClientId
    }

    /// Info.plist 中的服务网关地址（由构建配置 TSP_BASE_URL 注入）
    static var baseURL: String {
        resolveString(key: "TSPBaseURL", info: Bundle.main.infoDictionary) ?? defaultBaseURL
    }

    /// Info.plist 中的极光推送 AppKey（由构建配置 JPUSH_APP_KEY 注入）
    static var jpushAppKey: String {
        resolveString(key: "JPushAppKey", info: Bundle.main.infoDictionary) ?? ""
    }

    /// 读取并校验 info 字典字符串：缺失 / 空 / 未展开占位符均视为未配置
    static func resolveString(key: String, info: [String: Any]?) -> String? {
        guard let value = info?[key] as? String,
              !value.isEmpty,
              !value.hasPrefix("$(") else {
            return nil
        }
        return value
    }
}
