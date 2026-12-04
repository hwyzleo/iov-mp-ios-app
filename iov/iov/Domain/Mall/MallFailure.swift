//
//  MallFailure.swift
//  iov
//
//  Created by CR IOS-APP-DSN-CR-018 on 2026/12/03.
//

import Foundation

/// 商城失败语义（IOS-APP-DSN-CR-018 §26.7，错误码 106001~106013 集中分类）。
///
/// 纪律：
/// - 页面只消费分类结果与文案 key，禁止比较错误码字符串；
/// - 未登记业务码走 `.other`，展示通用文案并保留服务端 message 供排障（不直接展示原始码）；
/// - `106008` 是「未登录」而不是「参数错误」，必须引导登录。
enum MallFailure: Error, Equatable {
    case unauthenticated
    case invalidArgument(String?)
    case contentUnavailable
    case cartItemNotFound
    case orderNotFound
    case productOffSale
    case orderStateConflict
    case versionConflict
    case orderNoGenerationFailed
    case temporarilyUnavailable
    case categoryUnavailable
    case addressNotFound
    case addressConflict
    case network
    case invalidResponse
    case other(code: String, message: String?)

    /// 本地化文案 key（两套 Localizable.strings 必一致）
    var messageKey: String {
        switch self {
        case .unauthenticated: return "mall_error_unauthenticated"
        case .invalidArgument: return "mall_error_invalid_argument"
        case .contentUnavailable: return "mall_error_content_unavailable"
        case .cartItemNotFound: return "mall_error_cart_item_missing"
        case .orderNotFound: return "mall_error_order_missing"
        case .productOffSale: return "mall_error_product_off_sale"
        case .orderStateConflict: return "mall_error_order_state"
        case .versionConflict: return "mall_error_version_conflict"
        case .orderNoGenerationFailed: return "mall_error_order_no"
        case .temporarilyUnavailable: return "mall_error_unavailable"
        case .categoryUnavailable: return "mall_error_category_unavailable"
        case .addressNotFound: return "mall_error_address_missing"
        case .addressConflict: return "mall_error_address_conflict"
        case .network: return "mall_error_network"
        case .invalidResponse: return "mall_error_invalid_response"
        case .other: return "mall_error_default"
        }
    }

    /// 失败时是否应引导登录（仅 106008）
    var requiresLogin: Bool { self == .unauthenticated }

    /// 失败时是否可原地重试（网络 / 服务暂不可用）
    var isRetryable: Bool {
        switch self {
        case .network, .temporarilyUnavailable: return true
        default: return false
        }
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

    /// 包络码 → 失败语义（`TspResponse.code`，MALL 106000 段）
    static func from(code: String?, message: String? = nil) -> MallFailure {
        let raw = (code ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        let trimmedMessage = message?.trimmingCharacters(in: .whitespacesAndNewlines)
        switch raw {
        case "000000", "":
            return .other(code: raw, message: trimmedMessage)
        case "106001": return .invalidArgument(trimmedMessage)
        case "106002": return .contentUnavailable
        case "106003": return .cartItemNotFound
        case "106004": return .orderNotFound
        case "106005": return .productOffSale
        case "106006": return .orderStateConflict
        case "106007": return .versionConflict
        case "106008": return .unauthenticated
        case "106009": return .orderNoGenerationFailed
        case "106010": return .temporarilyUnavailable
        case "106011": return .categoryUnavailable
        case "106012": return .addressNotFound
        case "106013": return .addressConflict
        default:
            return .other(code: raw, message: trimmedMessage)
        }
    }

    /// 网络层 / 解码层错误分类
    static func from(error: Error) -> MallFailure {
        if let failure = error as? MallFailure { return failure }
        let nsError = error as NSError
        if nsError.domain == NSURLErrorDomain { return .network }
        // TspManager.parseData 解码失败：属于「服务响应异常」，不得说成网络问题
        if nsError.domain == "NetworkAPIError" { return .invalidResponse }
        return .network
    }
}
