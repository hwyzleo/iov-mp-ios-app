//
//  SafeLog.swift
//  iov
//
//  Created by CR IOS-APP-DSN-CR-001 on 2026/11/9.
//

import Foundation

/// 日志脱敏边界（IOS-APP-DSN-CR-001 RD-001-8 / US-001-7；IOS-APP-DSN-CR-011 D-011-5）
/// 禁止输出原始 Access Token、Refresh Token、Authorization、验证码、完整手机号或完整登录响应；
/// 另外禁止输出 VIN / accountId / userId / orderNo / qrToken / sessionId / operationId / idempotencyKey，
/// 以及车辆 / 查询坐标 lng / lat / longitude / latitude（IOS-APP-DSN-CR-045 §53.5）。
enum SafeLog {

    private static let jsonSensitivePattern = "(?i)\"?(accessToken|refreshToken|refresh_token|access_token|token|authorization|password|code|mobile|phone|vin|accountId|userId|orderNo|qrToken|sessionId|operationId|idempotencyKey|cursor|nextCursor|lng|lat|longitude|latitude)\"?\\s*[:=]\\s*\"?([^\",\\s\\)\\]\\}]+)\"?"
    private static let bearerPattern = "(?i)bearer\\s+[A-Za-z0-9._\\-]+"
    private static let mainlandMobilePattern = "\\b1[3-9]\\d{9}\\b"
    /// 17 位 VIN（ISO 3779：不含 I/O/Q）
    private static let vinPattern = "\\b[A-HJ-NPR-Z0-9]{17}\\b"
    /// 裸幂等键：`op` + 32 位十六进制（34 字符，IOS-APP-DSN-CR-014 D-014-3）
    private static let idempotencyKeyPattern = "\\bop[0-9a-fA-F]{32}\\b"
    /// 裸 operationId：`RMT` + Crockford ULID（契约 29 字符 = `RMT` + 26 位）。
    /// 数量词放宽为 20～30：脱敏是安全边界（CR-014 §13.4「完整 operationId 一律不入日志」），
    /// 不得因长度与契约不符（历史数据 / ULID 版本差异）而漏掩码。
    private static let operationIdPattern = "\\bRMT[0-9A-HJKMNP-TV-Z]{20,30}\\b"

    /// 脱敏任意日志文本
    static func sanitized(_ text: String) -> String {
        var result = text
        result = replace(pattern: bearerPattern, template: "Bearer ***", in: result)
        result = replace(pattern: jsonSensitivePattern, template: "$1=***", in: result)
        result = replaceMainlandMobile(in: result)
        result = maskBareVin(in: result)
        result = replace(pattern: idempotencyKeyPattern, template: "op****", in: result)
        result = replace(pattern: operationIdPattern, template: "RMT****", in: result)
        return result
    }

    /// 幂等键掩码（供日志调用点显式使用）
    static func maskIdempotencyKey(_ key: String?) -> String {
        guard let key, !key.isEmpty else { return "-" }
        return IdempotencyKeyFactory.isCanonical(key) ? "op****" : "***"
    }

    /// operationId 掩码（可排障定位后缀，不暴露全量）
    static func maskOperationId(_ value: String?) -> String {
        guard let value, !value.isEmpty else { return "-" }
        guard value.count > 7 else { return "****" }
        return "\(value.prefix(3))****\(value.suffix(4))"
    }

    /// accountId / userId / vehicleId 掩码：保留前 3 后 4（长度 < 10 全掩）
    static func maskAccountId(_ value: String?) -> String {
        guard let value = value?.trimmingCharacters(in: .whitespacesAndNewlines), !value.isEmpty else {
            return "-"
        }
        guard value.count >= 10 else { return String(repeating: "*", count: max(value.count, 1)) }
        return "\(value.prefix(3))****\(value.suffix(4))"
    }


    /// 推送 token 掩码：只保留后 4 位；长度不足 4 位返回全掩码（IOS-APP-DSN-CR-015 D-015-9）
    static func maskPushToken(_ value: String?) -> String {
        guard let value = value?.trimmingCharacters(in: .whitespacesAndNewlines), !value.isEmpty else {
            return "-"
        }
        guard value.count >= 4 else { return "****" }
        return "****\(value.suffix(4))"
    }

    /// VIN 掩码：复用 `VehicleVinMask`（前 3 + `****` + 后 4）
    static func maskVin(_ value: String?) -> String? {
        guard let value, !value.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else { return nil }
        return VehicleVinMask.mask(value) ?? "****"
    }

    /// 脱敏请求参数
    static func redacted(parameters: [String: Any]?) -> String {
        guard let parameters = parameters else { return "nil" }
        return sanitized(String(describing: parameters))
    }

    /// 脱敏请求头
    static func redacted(headers: Any?) -> String {
        guard let headers = headers else { return "nil" }
        return sanitized(String(describing: headers))
    }

    /// 脱敏响应体
    static func redacted(responseBody: String) -> String {
        return sanitized(responseBody)
    }

    /// 输出脱敏日志
    static func log(_ items: Any...) {
        #if DEBUG
        let message = items.map { item -> String in
            if let text = item as? String {
                return sanitized(text)
            }
            return sanitized(String(describing: item))
        }.joined(separator: " ")
        print(message)
        #endif
    }

    // MARK: - Private

    private static func replace(pattern: String, template: String, in text: String) -> String {
        guard let regex = try? NSRegularExpression(pattern: pattern, options: []) else {
            return text
        }
        let range = NSRange(text.startIndex..<text.endIndex, in: text)
        return regex.stringByReplacingMatches(in: text, options: [], range: range, withTemplate: template)
    }

    private static func replaceMainlandMobile(in text: String) -> String {
        guard let regex = try? NSRegularExpression(pattern: mainlandMobilePattern, options: []) else {
            return text
        }
        let range = NSRange(text.startIndex..<text.endIndex, in: text)
        let matches = regex.matches(in: text, options: [], range: range)
        guard !matches.isEmpty else { return text }

        var result = text
        for match in matches.reversed() {
            guard let matchRange = Range(match.range, in: result) else { continue }
            result.replaceSubrange(matchRange, with: MobileNumber.masked(String(result[matchRange])))
        }
        return result
    }

    /// 裸露的 17 位 VIN 统一掩码（仅保留前 3 后 4）
    private static func maskBareVin(in text: String) -> String {
        guard let regex = try? NSRegularExpression(pattern: vinPattern, options: []) else {
            return text
        }
        let range = NSRange(text.startIndex..<text.endIndex, in: text)
        let matches = regex.matches(in: text, options: [], range: range)
        guard !matches.isEmpty else { return text }

        var result = text
        for match in matches.reversed() {
            guard let matchRange = Range(match.range, in: result) else { continue }
            let vin = String(result[matchRange])
            result.replaceSubrange(matchRange, with: VehicleVinMask.mask(vin) ?? "****")
        }
        return result
    }
}
