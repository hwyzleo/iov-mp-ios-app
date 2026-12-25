//
//  ServiceFailure.swift
//  iov
//
//  Created by CR IOS-APP-DSN-CR-044 on 2026/12/25.
//

import Foundation
import Alamofire

/// 服务域失败语义（IOS-APP-DSN-CR-044，唯一分类入口）。
///
/// 纪律：
/// - 页面与 Intent 只消费分类结果与本地化文案 key，不得比较或展示原始错误码；
/// - `105xxx` 服务域错误码集中映射，未登记 `105xxx` 统一 `.unknown`（本地化兜底）；
/// - `401 / 701304 / 701403 / SGW-401001` 映射 `.unauthorized`，走既有会话失效流程；
/// - 解析失败 / 网络失败 / 超时分别归 `.invalidResponse` / `.network`。
enum ServiceFailure: Error, Equatable {
    /// 105024：参数 / 配置非法
    case invalidArgument
    /// 105025：服务页无当前有效发布版本
    case pageUnavailable
    /// 105026~105029：发布 / 幂等 / 调度冲突（消费端容错）
    case conflict
    /// 105030：服务暂不可用（或 HTTP 5xx）
    case temporarilyUnavailable
    /// 401 / 701304 / 701403 / SGW-401001：未登录或会话失效
    case unauthorized
    /// 响应无法解码 / 成功但缺 data / 304 无法匹配缓存
    case invalidResponse
    /// 网络不可达或超时
    case network
    /// 未识别错误（包含未登记 105xxx）
    case unknown

    /// 本地化文案 key（两套 Localizable.strings 必一致）
    var messageKey: String {
        switch self {
        case .invalidArgument: return "service_error_invalid_argument"
        case .pageUnavailable: return "service_error_page_unavailable"
        case .conflict: return "service_error_conflict"
        case .temporarilyUnavailable: return "service_error_unavailable"
        case .unauthorized: return "service_error_unauthorized"
        case .invalidResponse: return "service_error_invalid_response"
        case .network: return "service_error_network"
        case .unknown: return "service_error_unknown"
        }
    }

    /// 已本地化用户文案（缺失时回退通用兜底，不显示原始 key）
    var localizedMessage: String {
        ServiceL10n.text(for: messageKey, fallbackKey: "service_error_unknown")
    }

    /// 是否应走既有会话失效流程
    var requiresSessionExpiry: Bool { self == .unauthorized }

    /// 是否允许失败时回退默认配置 / 最近缓存（会话失效不展示旧内容）
    var allowsDefaultFallback: Bool { self != .unauthorized }

    /// 首屏错误态是否可原地重试
    var isRetryable: Bool {
        switch self {
        case .network, .temporarilyUnavailable, .invalidResponse, .unknown, .conflict, .pageUnavailable:
            return true
        case .unauthorized, .invalidArgument:
            return false
        }
    }

    // MARK: - 分类入口

    /// 业务包络 code → 失败语义
    static func from(code: String?) -> ServiceFailure {
        let raw = (code ?? "").trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
        switch raw {
        case "105024":
            return .invalidArgument
        case "105025":
            return .pageUnavailable
        case "105026", "105027", "105028", "105029":
            return .conflict
        case "105030":
            return .temporarilyUnavailable
        case "701304", "701403", "SGW-401001":
            return .unauthorized
        case "", "000000":
            return .invalidResponse
        default:
            if raw.hasPrefix("105") { return .unknown }
            if raw.hasPrefix("401") { return .unauthorized }
            return .unknown
        }
    }

    /// HTTP 状态 + 包络 code → 失败语义
    static func from(statusCode: Int?, code: String?, message: String? = nil) -> ServiceFailure {
        if let statusCode = statusCode {
            if statusCode == 401 { return .unauthorized }
            if statusCode == 503 { return .temporarilyUnavailable }
            if (500...599).contains(statusCode) {
                let raw = (code ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
                if raw.isEmpty || raw == "000000" { return .temporarilyUnavailable }
            }
        }
        let failure = from(code: code)
        // 未登记业务码 + 403 等网关拒绝仍走未识别分类，不猜测语义
        if failure == .invalidResponse, let statusCode = statusCode, statusCode == 404 {
            return .pageUnavailable
        }
        return failure
    }

    /// 网络层 / 解码层 / 会话层错误分类
    static func from(error: Error) -> ServiceFailure {
        if let failure = error as? ServiceFailure {
            return failure
        }
        if let authError = error as? AuthError {
            return authError == .sessionExpired ? .unauthorized : .unknown
        }
        let nsError = error as NSError
        if nsError.domain == "NetworkAPIError" {
            // TspManager.parseData 解码失败：属于服务响应异常，不归为网络问题
            return .invalidResponse
        }
        if nsError.domain == NSURLErrorDomain {
            return .network
        }
        if let afError = error as? AFError,
           afError.underlyingError is URLError || afError.isSessionTaskError {
            return .network
        }
        return .unknown
    }
}
