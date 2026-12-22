//
//  TspManager.swift
//  iov
//
//  Created by hwyz_leo on 2024/9/1.
//
//  IOS-APP-DSN-CR-036：请求执行 / token 刷新编排已迁移至 `APIClient`；
//  本文件仅保留 TSP 公共请求头、响应包络类型与统一解码 / 日期工具。
//

import Foundation
import Alamofire
import UIKit

// TSP 公共请求头（不含凭证）
var tspBaseHeaders: HTTPHeaders {
    let appVersion = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? ""

    return [
        "X-Device-Id": getDeviceId(),
        "X-Platform": "ios",
        "X-Os-Version": UIDevice.current.systemVersion,
        "X-App-Version": appVersion,
        "X-Client-Id": AppConfig.tspClientId,
        "X-Client-Type": "MOBILE"
    ]
}

// TSP 请求头（凭证仅从 Keychain 会话读取）
var tspHeaders: HTTPHeaders {
    let token = AuthEnvironment.shared.sessionRepository.currentAccessToken()

    var headers = tspBaseHeaders
    if !token.isEmpty {
        headers["Authorization"] = "Bearer \(token)"
    }

    return headers
}

/// TSP 解码 / 日期工具
class TspManager {

    /// 条件 GET 结果（200 带 ETag / 304 无响应体）
    enum ConditionalGetOutcome<T: Codable> {
        case notModified(etag: String?)
        case loaded(TspResponse<T>, etag: String?)
    }

    /// 一次带元信息请求的结果：业务包络 + HTTP 元信息（状态码 / 响应头）
    struct MetadataEnvelope<T: Codable> {
        var response: TspResponse<T>
        var metadata: HTTPResponseMetadata
    }

    // json -> model
    static func parseData<T: Decodable>(_ data: Data, logResponseBody: Bool = true) -> Result<T, Error> {
        let decoder = makeDecoder()

        if logResponseBody {
            let dataStr = String(data: data, encoding: .utf8) ?? "<unreadable response>"
            SafeLog.log("response tsp:", SafeLog.redacted(responseBody: dataStr))
        }

        if let rawResponse = try? decoder.decode(TspResponse<AnyCodable>.self, from: data),
           rawResponse.code == AuthServerCode.sessionExpired {
            DispatchQueue.main.async {
                AuthEnvironment.shared.handleSessionExpired()
            }
        }

        do {
            return .success(try decoder.decode(T.self, from: data))
        } catch {
            // 外层结构解码失败也要能看到原因，避免又变成“请求异常”而无迹可循
            SafeLog.log("❌ 响应解码失败:", String(describing: error))
            let error = NSError(domain: "NetworkAPIError", code: 0,
                                userInfo: [NSLocalizedDescriptionKey: "Can not parse data"])
            return .failure(error)
        }
    }

    /// 统一响应解码器
    ///
    /// 日期策略需要兼容后端实际返回格式：
    /// - ISO-8601 字符串，如 `2026-11-12T07:24:49.000+00:00`（带毫秒，带时区偏移）
    /// - 毫秒 / 秒时间戳
    /// - Foundation 默认的“2001 基准秒”（保持与原 `.deferredToDate` 行为兼容）
    static func makeDecoder() -> JSONDecoder {
        let decoder = JSONDecoder()
        decoder.dateDecodingStrategy = .custom { decoder in
            let container = try decoder.singleValueContainer()

            if let text = try? container.decode(String.self) {
                if let date = parseDate(from: text) {
                    return date
                }
                throw DecodingError.dataCorruptedError(in: container,
                                                       debugDescription: "无法解析的日期字符串: \(text)")
            }

            let value = try container.decode(Double.self)
            if let date = date(fromEpochNumber: value) {
                return date
            }
            return Date(timeIntervalSinceReferenceDate: value)     // Foundation 默认行为
        }
        return decoder
    }

    /// 数值时间戳归一：13 位 epoch 毫秒 / 10 位 epoch 秒；其它位数不猜测（返回 nil）
    static func date(fromEpochNumber value: Double) -> Date? {
        if value >= 1_000_000_000_000 {
            return Date(timeIntervalSince1970: value / 1000)   // 毫秒时间戳
        }
        if value >= 1_000_000_000 {
            return Date(timeIntervalSince1970: value)          // 秒时间戳
        }
        return nil
    }

    /// 统一时间解析入口：数字字符串 / epoch 毫秒·秒 / ISO-8601 / 常见日期格式
    ///
    /// 后端时间契约已统一为 ISO-8601，且 `Instant` 会带 0~9 位小数秒
    /// （如 `2026-11-13T06:25:40.506874710Z`），这里必须优先用
    /// `.withFractionalSeconds` 解析，否则会整段解析失败。
    static func parseTimestamp(from text: String) -> Date? {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        if let value = Double(trimmed), let date = date(fromEpochNumber: value) {
            return date
        }
        return parseDate(from: trimmed)
    }

    /// 解析字符串日期（ISO-8601 / 常见日期格式），供自定义日期策略与 `FlexibleTimestamp` 复用
    static func parseDate(from text: String) -> Date? {
        // ISO8601DateFormatter / DateFormatter 非线程安全，这里按需创建（日期字段很少，开销可忽略）
        let fractional = ISO8601DateFormatter()
        fractional.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        if let date = fractional.date(from: text) { return date }

        let plain = ISO8601DateFormatter()
        plain.formatOptions = [.withInternetDateTime]
        if let date = plain.date(from: text) { return date }

        for format in ["yyyy-MM-dd HH:mm:ss", "yyyy-MM-dd'T'HH:mm:ss", "yyyy/MM/dd HH:mm:ss"] {
            let formatter = DateFormatter()
            formatter.locale = Locale(identifier: "en_US_POSIX")
            formatter.timeZone = TimeZone(identifier: "UTC")
            formatter.dateFormat = format
            if let date = formatter.date(from: text) { return date }
        }
        return nil
    }

    // model -> dic
    static func model2Dic<T: Encodable>(_ model: T) -> [String: Any]? {
        guard let data = try? JSONEncoder().encode(model) else {
            return nil
        }
        guard let dict = try? JSONSerialization.jsonObject(with: data, options: .mutableLeaves) as? [String: Any] else {
            return nil
        }
        return dict
    }

}
