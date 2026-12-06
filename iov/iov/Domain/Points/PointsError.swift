//
//  PointsError.swift
//  iov
//
//  Created by CR IOS-APP-DSN-CR-024 on 2026/12/06.
//

import Foundation

/// 积分失败语义（IOS-APP-DSN-CR-024 §D-024-5，唯一映射入口）。
///
/// 纪律：
/// - 页面只消费分类结果与文案 key，禁止比较错误码字符串；
/// - `107011` 在 HTTP 401 与 HTTP 200 都可能出现，必须结合 HTTP 状态码区分；
/// - 未登记业务码走 `.other`，保留服务端 message 供排障，不直接展示原始码。
enum PointsError: Error, Equatable {
    /// HTTP 401 / 107011：会话失效或未登录
    case unauthorized
    /// 107000：参数非法
    case invalidArgument(String?)
    /// 107004：余额不足（读写接口共用语义）
    case insufficientBalance
    /// 107005：积分账户不存在（App 侧按 0 积分展示，不作为失败态）
    case accountNotFound
    /// 107006：账户已冻结
    case accountFrozen
    /// 107009：积分服务暂不可用
    case temporarilyUnavailable
    /// 网络不可达
    case network
    /// 响应无法解码 / 成功但缺 data
    case invalidResponse
    /// 未登记业务码
    case other(code: String, message: String?)

    /// 本地化文案 key（两套 Localizable.strings 必一致）
    var messageKey: String {
        switch self {
        case .unauthorized: return "points_error_unauthorized"
        case .invalidArgument: return "points_error_invalid_argument"
        case .insufficientBalance: return "points_error_insufficient_balance"
        case .accountNotFound: return "points_error_account_not_found"
        case .accountFrozen: return "points_error_account_frozen"
        case .temporarilyUnavailable: return "points_error_unavailable"
        case .network: return "points_error_network"
        case .invalidResponse: return "points_error_invalid_response"
        case .other: return "points_error_default"
        }
    }

    /// 失败时是否应走既有会话失效流程（仅 401 / 107011）
    var requiresLogin: Bool { self == .unauthorized }

    /// 失败时是否可原地重试（首屏错误态按钮）
    var isRetryable: Bool {
        switch self {
        case .network, .temporarilyUnavailable, .invalidResponse, .other:
            return true
        case .unauthorized, .invalidArgument, .insufficientBalance, .accountNotFound, .accountFrozen:
            return false
        }
    }

    /// 是否为「账户不存在」（App 侧按 0 积分 / 空明细展示）
    var isAccountNotFound: Bool { self == .accountNotFound }

    /// 服务端原始 message（仅排障 / 兜底，不作为主文案）
    var serverMessage: String? {
        switch self {
        case let .invalidArgument(message): return message
        case let .other(_, message): return message
        default: return nil
        }
    }

    // MARK: - 分类入口（唯一实现）

    /// HTTP 状态 + 包络码 → 失败语义
    ///
    /// - 401 优先：缺鉴权头由 SGW / mkt-points 返回 HTTP 401；
    /// - `000000` / 空码不应走到这里，按响应异常处理；
    /// - 未登记码（如 107001~107003/107007/107008/107010/107012）统一 `.other`。
    static func from(statusCode: Int, code: String?, message: String? = nil) -> PointsError {
        let rawCode = (code ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        let trimmedMessage = message?.trimmingCharacters(in: .whitespacesAndNewlines)

        if statusCode == 401 {
            return .unauthorized
        }
        switch rawCode {
        case "107000":
            return .invalidArgument(trimmedMessage)
        case "107004":
            return .insufficientBalance
        case "107005":
            return .accountNotFound
        case "107006":
            return .accountFrozen
        case "107009":
            return .temporarilyUnavailable
        case "107011":
            return .unauthorized
        case "", "000000":
            return .invalidResponse
        default:
            return .other(code: rawCode, message: trimmedMessage)
        }
    }

    /// 网络层 / 解码层错误分类
    static func from(error: Error) -> PointsError {
        if let failure = error as? PointsError { return failure }
        if let authError = error as? AuthError {
            return authError == .sessionExpired ? .unauthorized : .other(code: "", message: nil)
        }
        let nsError = error as NSError
        if nsError.domain == "NetworkAPIError" {
            // `TspManager.parseData` 解码失败：属于「服务响应异常」，不得说成网络问题
            return .invalidResponse
        }
        if nsError.domain == NSURLErrorDomain {
            return .network
        }
        return .network
    }
}
