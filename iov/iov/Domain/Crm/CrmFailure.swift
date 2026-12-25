//
//  CrmFailure.swift
//  iov
//
//  Created by CR IOS-APP-DSN-CR-043 on 2026/12/24.
//

import Foundation
import Alamofire

/// 预约试驾失败语义（IOS-APP-DSN-CR-043 §51.6，唯一分类入口）。
///
/// 纪律：
/// - 页面只消费分类结果与文案 key，禁止比较错误码字符串；
/// - `103xxx` 段集中映射，未登记码走 `.other`，不展示原始码；
/// - 401 / 701304 / 701403 走既有会话失效流程。
enum CrmFailure: Error, Equatable {
    /// 未登录 / 会话失效
    case unauthorized
    /// 预约单不存在（103001）
    case notFound
    /// 无权限（103002）
    case forbidden
    /// 参数非法（103000，或本地校验失败）
    case invalidArgument(String?)
    /// 时段已约满（103004）
    case slotFull
    /// 车系不存在（103005）
    case seriesNotFound
    /// 门店不存在或不可用（103006）
    case dealershipNotFound
    /// 试驾车资源未启用（103007）
    case vehicleUnavailable
    /// 重复预约（103008），尽量提取已存在的预约单号
    case duplicateAppointment(existingNo: String?)
    /// 状态机冲突（103009）
    case stateConflict
    /// 距试驾开始不足 2 小时（103010）
    case tooLateToCancel
    /// 预约已处于终态（103011）
    case terminalState
    /// 试驾时段配额不存在（103012）
    case slotNotFound
    /// 主数据或上游服务暂不可用（103013）
    case temporarilyUnavailable
    /// 限流（701003 / HTTP 429）
    case rateLimited
    /// 响应无法解码 / 成功但缺 data
    case invalidResponse
    /// 网络不可达
    case network
    /// 未登记业务码
    case other(code: String, message: String?)
}

// MARK: - 分类入口

extension CrmFailure {

    /// 本地化文案 key（两套 Localizable.strings 必一致）
    var messageKey: String {
        switch self {
        case .unauthorized: return "crm_error_unauthorized"
        case .notFound: return "crm_error_not_found"
        case .forbidden: return "crm_error_forbidden"
        case .invalidArgument: return "crm_error_invalid_argument"
        case .slotFull: return "crm_error_slot_full"
        case .seriesNotFound: return "crm_error_series_not_found"
        case .dealershipNotFound: return "crm_error_dealership_not_found"
        case .vehicleUnavailable: return "crm_error_vehicle_unavailable"
        case let .duplicateAppointment(existingNo):
            return existingNo == nil ? "crm_error_duplicate_appointment" : "crm_error_duplicate_appointment_with_no"
        case .stateConflict: return "crm_error_state_conflict"
        case .tooLateToCancel: return "crm_error_too_late"
        case .terminalState: return "crm_error_terminal"
        case .slotNotFound: return "crm_error_slot_not_found"
        case .temporarilyUnavailable: return "crm_error_unavailable"
        case .rateLimited: return "crm_error_rate_limited"
        case .invalidResponse: return "crm_error_invalid_response"
        case .network: return "crm_error_network"
        case .other: return "crm_error_default"
        }
    }

    /// 失败时是否应走既有会话失效流程
    var requiresLogin: Bool { self == .unauthorized }

    /// 首屏/表单错误是否可原地重试
    var isRetryable: Bool {
        switch self {
        case .network, .temporarilyUnavailable, .invalidResponse, .rateLimited, .other:
            return true
        default:
            return false
        }
    }

    /// 重复预约时服务端回显的已存在预约单号（其它失败为 nil）
    var duplicateAppointmentNo: String? {
        if case let .duplicateAppointment(existingNo) = self {
            return existingNo
        }
        return nil
    }

    /// 服务端原始 message（仅排障 / 兜底，不作为主文案）
    var serverMessage: String? {
        switch self {
        case let .invalidArgument(message): return message
        case let .other(_, message): return message
        default: return nil
        }
    }

    /// 从 103008 服务端 message 中提取已存在预约单号（`该时段已有预约，预约单号: cta_xxx`）
    static func extractExistingAppointmentNo(from message: String?) -> String? {
        guard let message = message?.trimmingCharacters(in: .whitespacesAndNewlines), !message.isEmpty else {
            return nil
        }
        guard let range = message.range(of: "预约单号") else { return nil }
        var tail = String(message[range.upperBound...])
        tail = tail.trimmingCharacters(in: CharacterSet(charactersIn: " \t\n:："))
        // 仅取单号允许字符，避免把后续说明拼进来
        let allowed = CharacterSet.alphanumerics.union(CharacterSet(charactersIn: "-_"))
        let token = tail.unicodeScalars.prefix { allowed.contains($0) }
        let value = String(String.UnicodeScalarView(token)).trimmingCharacters(in: .whitespacesAndNewlines)
        return value.isEmpty ? nil : value
    }

    /// HTTP 状态 + 包络码 → 失败语义
    static func from(statusCode: Int?, code: String?, message: String? = nil) -> CrmFailure {
        let rawCode = (code ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        let trimmedMessage = message?.trimmingCharacters(in: .whitespacesAndNewlines)

        if let statusCode = statusCode {
            switch statusCode {
            case 401:
                return .unauthorized
            case 403:
                if rawCode.uppercased() == "SGW-403001" || rawCode.isEmpty || rawCode == "000000" {
                    return .forbidden
                }
                // 业务码优先于裸 HTTP 403 语义
            case 429:
                return .rateLimited
            case 500...599:
                if rawCode.isEmpty || rawCode == "000000" {
                    return .temporarilyUnavailable
                }
            default:
                break
            }
        }

        switch rawCode.uppercased() {
        case "103000":
            return .invalidArgument(trimmedMessage)
        case "103001":
            return .notFound
        case "103002":
            return .forbidden
        case "103003":
            return .unauthorized
        case "103004":
            return .slotFull
        case "103005":
            return .seriesNotFound
        case "103006":
            return .dealershipNotFound
        case "103007":
            return .vehicleUnavailable
        case "103008":
            return .duplicateAppointment(existingNo: extractExistingAppointmentNo(from: trimmedMessage))
        case "103009":
            return .stateConflict
        case "103010":
            return .tooLateToCancel
        case "103011":
            return .terminalState
        case "103012":
            return .slotNotFound
        case "103013":
            return .temporarilyUnavailable
        case "701304", "701403", "SGW-401001":
            return .unauthorized
        case "701003":
            return .rateLimited
        case "SGW-403001":
            return .forbidden
        case "SGW-404001":
            return .invalidResponse
        case "":
            if let statusCode = statusCode {
                if statusCode == 404 { return .notFound }
                if statusCode == 403 { return .forbidden }
            }
            return .invalidResponse
        case "000000":
            return .invalidResponse
        default:
            if let statusCode = statusCode, statusCode == 403 {
                return .forbidden
            }
            return .other(code: rawCode, message: trimmedMessage)
        }
    }

    /// 网络层 / 解码层 / 会话层错误分类
    static func from(error: Error) -> CrmFailure {
        if let failure = error as? CrmFailure {
            return failure
        }
        if let authError = error as? AuthError {
            return authError == .sessionExpired ? .unauthorized : .other(code: "", message: nil)
        }
        let nsError = error as NSError
        if nsError.domain == "NetworkAPIError" {
            // `TspManager.parseData` 解码失败：属于服务响应异常，不得说成网络问题
            return .invalidResponse
        }
        if nsError.domain == NSURLErrorDomain {
            return .network
        }
        if let afError = error as? AFError, afError.underlyingError is URLError {
            return .network
        }
        return .network
    }
}
