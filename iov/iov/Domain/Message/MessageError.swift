//
//  MessageError.swift
//  iov
//
//  Created by CR IOS-APP-DSN-CR-022 on 2026/12/05.
//

import Foundation

/// 消息中心失败语义（IOS-APP-DSN-CR-022 §30.5，唯一映射入口）。
///
/// 纪律：
/// - 页面只消费分类结果与文案 key，禁止比较错误码字符串；
/// - `100001` 在 HTTP 401（缺鉴权头）与 HTTP 200（非法游标）都会出现，
///   必须结合 HTTP 状态码区分，不能只看包络码；
/// - 未登记业务码走 `.other`，保留服务端 message 供排障，不直接展示原始码。
enum MessageError: Error, Equatable {
    /// HTTP 401：SGW 未透传账号 / 会话失效 → 走登录引导
    case unauthorized
    /// 业务码 100001：参数或游标非法
    case invalidArgument(String?)
    /// 业务码 100004：记录不存在（越权与不存在同一语义）
    case notFound
    /// 网络不可达
    case network
    /// 响应无法解码 / 成功但缺 data
    case invalidResponse
    /// 未登记业务码
    case other(code: String, message: String?)

    /// 本地化文案 key（两套 Localizable.strings 必一致）
    var messageKey: String {
        switch self {
        case .unauthorized: return "message_error_unauthorized"
        case .invalidArgument: return "message_error_invalid_argument"
        case .notFound: return "message_error_not_found"
        case .network: return "message_error_network"
        case .invalidResponse: return "message_error_invalid_response"
        case .other: return "message_error_default"
        }
    }

    /// 失败时是否应引导登录（仅 401）
    var requiresLogin: Bool { self == .unauthorized }

    /// 失败时是否可原地重试（首屏错误态按钮）
    var isRetryable: Bool {
        switch self {
        case .network, .invalidResponse, .other:
            return true
        case .unauthorized, .invalidArgument, .notFound:
            return false
        }
    }

    /// 是否为「游标非法」（列表可重置游标重试一次）
    var isInvalidCursor: Bool {
        if case .invalidArgument = self { return true }
        return false
    }

    /// 服务端原始 message（仅排障 / 兜底展示，不作为主文案）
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
    /// - 401 优先：缺鉴权头时 UMR 固定返回 HTTP 401 + `ApiResponse`（code=100001）；
    /// - 100001 / 100004 为 UMR 通用框架码（不新增专属号段）；
    /// - `000000` / 空码不应走到这里，按响应异常处理。
    static func from(statusCode: Int, code: String?, message: String? = nil) -> MessageError {
        let rawCode = (code ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        let trimmedMessage = message?.trimmingCharacters(in: .whitespacesAndNewlines)

        if statusCode == 401 {
            return .unauthorized
        }
        switch rawCode {
        case "100001":
            return .invalidArgument(trimmedMessage)
        case "100004":
            return .notFound
        case "", "000000":
            return .invalidResponse
        default:
            return .other(code: rawCode, message: trimmedMessage)
        }
    }

    /// 网络层 / 解码层错误分类
    static func from(error: Error) -> MessageError {
        if let failure = error as? MessageError { return failure }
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
