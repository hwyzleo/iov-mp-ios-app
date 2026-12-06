//
//  CommunityProfileServiceProtocol.swift
//  iov
//
//  Created by CR IOS-APP-DSN-CR-023 on 2026/12/06.
//

import Foundation

/// 社区个人主页统计服务（mkt-comm `/api/mobile/comm/v1`，IOS-APP-DSN-CR-023 §4）。
///
/// 只保留 Protocol + Real：**不提供 mock 成功实现**，避免“假统计”回流。
/// 失败统一为 `CommProfileError`，调用方（“我的”页）静默降级，不把网络细节泄漏到视图。
protocol CommunityProfileServiceProtocol {

    /// 拉取指定用户的主页统计（本场景固定传当前登录用户 userId）
    func profile(userId: String, completion: @escaping (Result<CommProfile, CommProfileError>) -> Void)
}

/// 社区统计失败语义（IOS-APP-DSN-CR-023 §4，唯一映射入口）。
///
/// 纪律：不携带业务码字符串（避免页面比较错误码）；本场景失败一律静默降级，
/// 因此错误只用于日志与测试断言，不产生任何用户可见文案。
enum CommProfileError: Error, Equatable {
    /// HTTP 401 / 会话失效：账号未透传或会话过期
    case unauthorized
    /// 响应无法解码 / 成功但缺 data / userId 非法
    case invalidResponse
    /// 网络不可达
    case network
    /// 未归类失败（含未登记业务码）
    case unknown
}

// MARK: - 分类入口

extension CommProfileError {

    /// HTTP 状态 + 包络码 → 失败语义
    ///
    /// - 401 优先：缺鉴权头由 SGW / mkt-comm 返回 HTTP 401；
    /// - 成功码 `000000` 走到这里说明 data 缺失，属响应异常；
    /// - 其它业务码（如 mkt-comm 104000~104018）不单独建映射表，统一 `unknown`。
    static func from(statusCode: Int, code: String?) -> CommProfileError {
        if statusCode == 401 {
            return .unauthorized
        }
        let rawCode = (code ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        switch rawCode {
        case "", "000000":
            return .invalidResponse
        default:
            return .unknown
        }
    }

    /// 网络层 / 解码层 / 会话层错误分类
    static func from(error: Error) -> CommProfileError {
        if let failure = error as? CommProfileError {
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
        return .unknown
    }
}
