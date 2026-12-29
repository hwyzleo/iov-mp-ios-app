//
//  APIEndpoint.swift
//  iov
//
//  Created by CR IOS-APP-DSN-CR-036 on 2026/12/22.
//

import Foundation
import Alamofire

/// 端点 HTTP 方法（IOS-APP-DSN-CR-036）
enum APIHTTPMethod {
    case get
    case post
    case put
    case delete

    var alamofireMethod: HTTPMethod {
        switch self {
        case .get: return .get
        case .post: return .post
        case .put: return .put
        case .delete: return .delete
        }
    }
}

/// 端点统一描述：path（相对 baseURL）/ method / 参数 / 附加头 / 日志策略 / 认证策略。
/// 每域一个枚举（或 struct）实现本协议，由 `APIClient` 统一执行。
protocol APIEndpoint {
    /// 相对 `AppConfig.baseURL` 的路径（含 query 时直接拼在 path 中）
    var path: String { get }
    /// HTTP 方法，默认 POST
    var method: APIHTTPMethod { get }
    /// 查询参数（GET）或 JSON 请求体参数（POST/PUT/DELETE）
    var parameters: Parameters { get }
    /// 附加请求头（如远控 `Idempotency-Key`）
    var extraHeaders: HTTPHeaders? { get }
    /// 是否在响应解码日志中输出响应体（列表 / 阅读类接口关闭）
    var logResponseBody: Bool { get }
    /// 是否在请求日志中输出参数与请求头（携带正文 / 联系方式 / 幂等键等敏感信息的端点关闭）
    var logRequestDetails: Bool { get }
    /// 认证处理策略
    var authMode: APIAuthMode { get }
}

extension APIEndpoint {
    var method: APIHTTPMethod { .post }
    var parameters: Parameters { [:] }
    var extraHeaders: HTTPHeaders? { nil }
    var logResponseBody: Bool { true }
    var logRequestDetails: Bool { true }
    var authMode: APIAuthMode { .standard }
}

/// 端点路径构造工具（IOS-APP-DSN-CR-036：`encodePathSegment` 自 TspApi 下沉）
enum APIPath {

    /// 路径段安全字符集：不允许 `/`，避免 userId 中的分隔符改变路由
    static let segmentAllowed: CharacterSet = {
        var allowed = CharacterSet.alphanumerics
        allowed.insert(charactersIn: "-._~")
        return allowed
    }()

    /// 路径段严格百分号编码（`/` 不会改变路由层级）
    static func encodePathSegment(_ value: String) -> String {
        let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.addingPercentEncoding(withAllowedCharacters: segmentAllowed) ?? trimmed
    }

    /// 路径分量百分号编码（ID / code，商城使用）
    static func encodePathComponent(_ value: String) -> String {
        value.addingPercentEncoding(withAllowedCharacters: .urlPathAllowed) ?? value
    }

    /// 探索页路径标识严格百分号编码（不解析、不合成游标）
    static func encodeExploreComponent(_ value: String) -> String {
        var allowed = CharacterSet.urlPathAllowed
        allowed.remove(charactersIn: "/?#%")
        return value.addingPercentEncoding(withAllowedCharacters: allowed) ?? value
    }
}
