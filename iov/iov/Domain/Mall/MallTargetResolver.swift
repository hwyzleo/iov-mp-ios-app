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
    case native(routeCode: String, params: String?)
}

enum MallTargetResolutionError: Error, Equatable {
    /// 目标缺失 / 类型未知 / 关键字段为空
    case unavailable
    /// H5 目标不是绝对 https
    case insecureURL
    /// NATIVE 路由编码未登记（默认拒绝）
    case unknownRoute
}

/// NATIVE 路由注册表（IOS-APP-DSN-CR-018 §26.2）。
///
/// 纪律：只把明确登记的路由编码映射到既有原生页面；未登记一律拒绝。
/// 当前线上运营配置为空 → 生产注册表为空，任何 NATIVE 目标默认不可用。
struct MallNativeRouteRegistry: Equatable {

    struct Route: Equatable {
        let routeCode: String
        /// 允许的参数键（空集合表示必须无参数）
        let allowedParamKeys: Set<String>
    }

    private let routesByCode: [String: Route]

    init(routes: [Route]) {
        var map: [String: Route] = [:]
        for route in routes {
            map[route.routeCode] = route
        }
        routesByCode = map
    }

    static let production = MallNativeRouteRegistry(routes: [])

    /// 解析 NATIVE 目标；未登记或参数键越界一律失败
    func resolve(routeCode: String, params: String?) -> Result<MallRouteCommand, MallTargetResolutionError> {
        guard let route = routesByCode[routeCode] else {
            return .failure(.unknownRoute)
        }
        let keys = Self.paramKeys(in: params)
        if !keys.isSubset(of: route.allowedParamKeys) {
            return .failure(.unknownRoute)
        }
        return .success(.native(routeCode: route.routeCode, params: params))
    }

    /// 解析 `a=1&b=2` 或 JSON 形态的参数键（只做键校验，不解释值语义）
    static func paramKeys(in params: String?) -> Set<String> {
        guard let params = params?.trimmingCharacters(in: .whitespacesAndNewlines), !params.isEmpty else {
            return []
        }
        if params.hasPrefix("{"), let data = params.data(using: .utf8),
           let object = try? JSONSerialization.jsonObject(with: data) as? [String: Any] {
            return Set(object.keys)
        }
        var keys: Set<String> = []
        for pair in params.split(separator: "&") {
            let key = pair.split(separator: "=").first.map(String.init) ?? String(pair)
            let trimmed = key.trimmingCharacters(in: .whitespacesAndNewlines)
            if !trimmed.isEmpty { keys.insert(trimmed) }
        }
        return keys
    }
}

/// 纯逻辑目标解析器。
struct MallTargetResolver {

    private let nativeRegistry: MallNativeRouteRegistry

    init(nativeRegistry: MallNativeRouteRegistry = .production) {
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
            guard !Self.trimmed(routeCode).isEmpty else { return .failure(.unknownRoute) }
            return nativeRegistry.resolve(routeCode: Self.trimmed(routeCode), params: params)
        case .invalid:
            return .failure(.unavailable)
        }
    }

    private static func trimmed(_ value: String) -> String {
        value.trimmingCharacters(in: .whitespacesAndNewlines)
    }
}
