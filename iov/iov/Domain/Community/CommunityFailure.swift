//
//  CommunityFailure.swift
//  iov
//
//  Created by CR IOS-APP-DSN-CR-026 on 2026/12/08.
//

import Foundation
import Alamofire

/// 社区域统一失败语义（IOS-APP-SPEC设计 §34.9）。
///
/// 纪律：
/// - 唯一分类入口：页面不得比较业务码字符串，也不得展示原始码；
/// - `104xxx` 段集中映射，未登记码一律 `unknown`（不猜语义、不重试）；
/// - 登录失效复用既有会话失效流程（`701304 / 701403 / HTTP 401`）。
enum CommunityFailure: Error, Equatable {
    /// 未登录 / 登录失效（写操作需登录，浏览不要求）
    case unauthorized
    /// 帖子 / 评论 / 群不存在或不可见
    case notFound
    /// 无权限（拉黑、群限制、禁言、非成员等）
    case forbidden
    /// 参数 / 内容非法（平台侧应由本地校验提前拦截）
    case invalidArgument
    /// 限流
    case rateLimited
    /// 社区服务暂不可用
    case serviceUnavailable
    /// 响应无法解码 / 成功但缺 data
    case invalidResponse
    /// 网络不可达
    case network
    /// 未归类失败
    case unknown
}

// MARK: - 分类入口

extension CommunityFailure {

    /// 业务码 → 失败语义（MKT-COMM `CommErrorCode` 104000~104031）
    static func from(code: String) -> CommunityFailure {
        let value = code.trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
        switch value {
        case "104012", "701304", "701403", "SGW-401001":
            return .unauthorized
        case "104000", "104001", "104013", "104019", "104030":
            return .notFound
        case "104002", "104008", "104018", "104020", "104024", "104025", "104026", "104031":
            return .forbidden
        case "104017":
            return .serviceUnavailable
        case "701003":
            return .rateLimited
        case "SGW-403001":
            return .forbidden
        case "SGW-404001":
            return .invalidResponse
        case "104003", "104004", "104005", "104006", "104009", "104010", "104011",
             "104014", "104015", "104016", "104021", "104022", "104023", "104027", "104028":
            return .invalidArgument
        default:
            return .unknown
        }
    }

    /// HTTP 状态 + 包络码 → 失败语义
    ///
    /// - 401 优先：缺鉴权头由 SGW / mkt-comm 返回 HTTP 401；
    /// - 成功码（`000000`）走到这里说明 data 缺失，属响应异常；
    /// - 404 视为响应异常（路由未登记或资源不存在，文案不区分）。
    static func from(statusCode: Int?, code: String?) -> CommunityFailure {
        if let statusCode = statusCode {
            switch statusCode {
            case 401:
                return .unauthorized
            case 403:
                return .forbidden
            case 404:
                // 互动目标不存在（104030）优先按业务语义；其余 404 视为响应异常（路由未登记）
                let upper = (code ?? "").trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
                return upper == "104030" ? .notFound : .invalidResponse
            case 429:
                return .rateLimited
            case 500...599:
                return .serviceUnavailable
            default:
                break
            }
        }
        let rawCode = (code ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        switch rawCode.uppercased() {
        case "", "000000":
            return .invalidResponse
        default:
            return from(code: rawCode)
        }
    }

    /// 网络层 / 解码层 / 会话层错误分类
    static func from(error: Error) -> CommunityFailure {
        if let failure = error as? CommunityFailure {
            return failure
        }
        if let authError = error as? AuthError {
            return authError == .sessionExpired ? .unauthorized : .unknown
        }
        let nsError = error as NSError
        if nsError.domain == "NetworkAPIError" {
            // `TspManager.parseData` 解码失败：服务响应异常，不是网络问题
            return .invalidResponse
        }
        if nsError.domain == NSURLErrorDomain {
            return .network
        }
        if let afError = error as? AFError, afError.underlyingError is URLError {
            return .network
        }
        return .unknown
    }
}
