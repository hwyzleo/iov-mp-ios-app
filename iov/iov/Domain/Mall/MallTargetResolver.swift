//
//  MallTargetResolver.swift
//  iov
//
//  Created by CR IOS-APP-DSN-CR-018 on 2026/12/03.
//

import Foundation

/// 商城类型化路由命令：View 只消费命令，不自行决定业务跳转。
enum MallRouteCommand: Equatable {
    case product(String)
    case topic(String)
    case web(URL)
    case native(AppNativeDestination)
}

enum MallTargetResolutionError: Error, Equatable {
    /// 目标缺失 / 类型未知 / 关键字段为空
    case unavailable
    /// H5 目标不是绝对 https
    case insecureURL
    /// NATIVE 路由编码未登记（默认拒绝）
    case unknownRoute
}

/// 纯逻辑目标解析器。
struct MallTargetResolver {

    private let nativeRegistry: AppNativeRouteRegistry

    init(nativeRegistry: AppNativeRouteRegistry = .production) {
        self.nativeRegistry = nativeRegistry
    }

    func resolve(_ target: MallTargetViewState) -> Result<MallRouteCommand, MallTargetResolutionError> {
        switch target {
        case let .product(productId):
            guard !Self.trimmed(productId).isEmpty else { return .failure(.unavailable) }
            return .success(.product(Self.trimmed(productId)))
        case let .topic(topicId):
            guard !Self.trimmed(topicId).isEmpty else { return .failure(.unavailable) }
            return .success(.topic(Self.trimmed(topicId)))
        case let .h5(url):
            guard url.scheme?.lowercased() == "https", let host = url.host, !host.isEmpty else {
                return .failure(.insecureURL)
            }
            return .success(.web(url))
        case let .native(routeCode, params):
            guard !Self.trimmed(routeCode).isEmpty else {
                return .failure(.unknownRoute)
            }
            switch nativeRegistry.resolve(routeCode: Self.trimmed(routeCode),
                                          params: Self.parseParams(params)) {
            case let .success(destination):
                return .success(.native(destination))
            case .failure(.unsupportedRoute), .failure(.invalidParameters):
                return .failure(.unknownRoute)
            }
        case .invalid:
            return .failure(.unavailable)
        }
    }

    /// 解析 `a=1&b=2` 或 JSON 形态的参数。
    static func parseParams(_ params: String?) -> [String: String] {
        guard let params = params?.trimmingCharacters(in: .whitespacesAndNewlines), !params.isEmpty else {
            return [:]
        }
        if params.hasPrefix("{"), let data = params.data(using: .utf8),
           let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any] {
            var result: [String: String] = [:]
            for (key, value) in object {
                let trimmedKey = key.trimmingCharacters(in: .whitespacesAndNewlines)
                guard !trimmedKey.isEmpty else { continue }
                if let string = value as? String {
                    result[trimmedKey] = string
                } else if let number = value as? NSNumber {
                    result[trimmedKey] = number.stringValue
                }
            }
            return result
        }
        var result: [String: String] = [:]
        for pair in params.split(separator: "&") {
            let parts = pair.split(separator: "=", maxSplits: 1, omittingEmptySubsequences: false)
            let trimmedKey = (parts.first.map(String.init) ?? "")
                .trimmingCharacters(in: .whitespacesAndNewlines)
            guard !trimmedKey.isEmpty else { continue }
            let value = parts.count > 1
                ? String(parts[1]).trimmingCharacters(in: .whitespacesAndNewlines)
                : ""
            result[trimmedKey] = value
        }
        return result
    }

    private static func trimmed(_ value: String) -> String {
        value.trimmingCharacters(in: .whitespacesAndNewlines)
    }
}
