//
//  FeedbackFailure.swift
//  iov
//
//  Created by CR IOS-APP-DSN-CR-046 on 2026/12/29.
//

import Foundation
import Alamofire

/// 反馈参数非法分类（不展示原始码，仅本地化分类文案）
enum FeedbackArgumentIssue: String, Equatable {
    case generic
    case typeInvalid
    case contentInvalid
    case contactInvalid
    case imageInvalid
}

/// 意见反馈失败语义（IOS-APP-DSN-CR-046 §1 / MKT-CRM-DSN-CR-003 §7，唯一分类入口）。
///
/// 纪律：
/// - 页面 / Intent 只消费分类结果与本地化文案 key，不比较错误码字符串、不展示原始码；
/// - `103023~103030` 集中映射，未登记码走 `.unknown`；
/// - `103003 / 401 / 701304` 走既有会话失效 / 登录门禁；
/// - 错误文案不输出反馈正文 / 联系方式 / 签名 URL。
enum FeedbackFailure: Error, Equatable {
    /// 未登录 / 会话失效（103003 / 401 / 701304）
    case unauthorized
    /// 服务暂不可用（103013 / HTTP 5xx，可重试）
    case serviceUnavailable
    /// 反馈不存在（103023）
    case notFound
    /// 参数非法（103000 / 103024~103027 或本地校验拦截）
    case invalidArgument(FeedbackArgumentIssue?)
    /// 图片不可用（103028）
    case imageUnavailable
    /// 状态冲突（103029）
    case stateConflict
    /// 需要结果确认（103030）
    case resultRequired
    /// 响应无法解码 / 成功但缺 data
    case invalidResponse
    /// 网络不可达 / 超时
    case network
    /// 未登记业务码 / 其他异常
    case unknown

    /// 本地化文案 key（两套 Localizable.strings 必一致）
    var messageKey: String {
        switch self {
        case .unauthorized:
            return "feedback_error_unauthorized"
        case .serviceUnavailable:
            return "feedback_error_service_unavailable"
        case .notFound:
            return "feedback_error_not_found"
        case let .invalidArgument(issue):
            switch issue {
            case .typeInvalid: return "feedback_error_invalid_type"
            case .contentInvalid: return "feedback_error_invalid_content"
            case .contactInvalid: return "feedback_error_invalid_contact"
            case .imageInvalid: return "feedback_error_invalid_image"
            case .generic, .none: return "feedback_error_invalid_argument"
            }
        case .imageUnavailable:
            return "feedback_error_image_unavailable"
        case .stateConflict:
            return "feedback_error_state_conflict"
        case .resultRequired:
            return "feedback_error_result_required"
        case .invalidResponse:
            return "feedback_error_invalid_response"
        case .network:
            return "feedback_error_network"
        case .unknown:
            return "feedback_error_unknown"
        }
    }

    /// 用户可读本地化文案（不含原始码 / 原始 message）
    var localizedMessage: String {
        NSLocalizedString(messageKey, comment: "")
    }

    /// 是否走既有会话失效 / 登录门禁
    var requiresLogin: Bool { self == .unauthorized }

    /// 是否可重试（结果未知 / 临时不可用 / 网络）
    var isRetryable: Bool {
        switch self {
        case .network, .serviceUnavailable, .invalidResponse, .unknown:
            return true
        default:
            return false
        }
    }

    /// 提交结果是否不确定（断网 / 超时 / 5xx / 网络异常 / 响应异常）：
    /// 是 → 提示「提交结果未知，请重试」并保留同一幂等键
    var isResultUncertain: Bool {
        switch self {
        case .network, .serviceUnavailable, .invalidResponse:
            return true
        default:
            return false
        }
    }

    // MARK: - 分类入口

    /// 业务包络 code → 失败语义
    static func from(code: String?) -> FeedbackFailure {
        let raw = (code ?? "").trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
        switch raw {
        case "103000":
            return .invalidArgument(.generic)
        case "103003", "701304", "701403", "SGW-401001":
            return .unauthorized
        case "103013":
            return .serviceUnavailable
        case "103023":
            return .notFound
        case "103024":
            return .invalidArgument(.typeInvalid)
        case "103025":
            return .invalidArgument(.contentInvalid)
        case "103026":
            return .invalidArgument(.contactInvalid)
        case "103027":
            return .invalidArgument(.imageInvalid)
        case "103028":
            return .imageUnavailable
        case "103029":
            return .stateConflict
        case "103030":
            return .resultRequired
        case "", "000000":
            return .invalidResponse
        default:
            return .unknown
        }
    }

    /// HTTP 状态 + 包络码 → 失败语义
    static func from(statusCode: Int?, code: String?, message: String? = nil) -> FeedbackFailure {
        if let statusCode = statusCode {
            switch statusCode {
            case 401:
                return .unauthorized
            case 404:
                let raw = (code ?? "").trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
                if raw == "103023" { return .notFound }
                if raw.isEmpty || raw == "000000" { return .notFound }
            case 429, 500...599:
                return .serviceUnavailable
            default:
                break
            }
        }
        return from(code: code)
    }

    /// 网络层 / 解码层 / 会话层错误分类
    static func from(error: Error) -> FeedbackFailure {
        if let failure = error as? FeedbackFailure {
            return failure
        }
        if let authError = error as? AuthError {
            return authError == .sessionExpired ? .unauthorized : .unknown
        }
        let nsError = error as NSError
        if nsError.domain == "NetworkAPIError" {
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
