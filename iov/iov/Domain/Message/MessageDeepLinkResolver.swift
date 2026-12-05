//
//  MessageDeepLinkResolver.swift
//  iov
//
//  Created by CR IOS-APP-DSN-CR-022 on 2026/12/05.
//

import Foundation

/// deepLink 白名单校验（IOS-APP-DSN-CR-022 §30.4，纯函数、可单测）。
///
/// 只接受 `https` 与 `iovapp://`；空值、其它 scheme、畸形链接一律返回 nil，
/// 调用方静默不跳转、不崩溃。这里不解析业务参数（`bizParams` 本期只透传）。
enum MessageDeepLinkResolver {

    /// 白名单 scheme（小写比较）
    static let allowedSchemes: Set<String> = ["https", "iovapp"]

    /// 通过白名单的跳转地址；不允许跳转时返回 nil
    static func resolve(_ raw: String?) -> URL? {
        guard let raw = raw?.trimmingCharacters(in: .whitespacesAndNewlines), !raw.isEmpty else {
            return nil
        }
        // 先挡掉控制字符 / 空格，避免 `URL(string:)` 放宽解析出奇怪地址
        guard raw.rangeOfCharacter(from: .whitespacesAndNewlines) == nil else {
            return nil
        }
        guard let url = URL(string: raw), let scheme = url.scheme?.lowercased() else {
            return nil
        }
        guard allowedSchemes.contains(scheme) else { return nil }

        switch scheme {
        case "https":
            // https 必须有主机名，`https://` / `https:///path` 一律拒绝
            guard let host = url.host, !host.isEmpty else { return nil }
            return url
        case "iovapp":
            // iovapp:// 允许 host 或 path 承载目标，两者都空视为无意义链接
            let host = url.host ?? ""
            let path = url.path.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
            guard !host.isEmpty || !path.isEmpty else { return nil }
            return url
        default:
            return nil
        }
    }
}
