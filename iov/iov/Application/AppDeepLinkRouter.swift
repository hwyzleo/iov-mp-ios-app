//
//  AppDeepLinkRouter.swift
//  iov
//
//  Created by iov on 2026/12/16.
//

import Foundation

/// 深链解析错误
enum AppDeepLinkError: Error, Equatable {
    /// 非 iovapp scheme
    case unsupportedScheme
    /// 未登记的 routeCode
    case unsupportedRoute
    /// 参数键越界 / 必填参数缺失或非法
    case invalidParameters
}

/// 深链统一入口：把 `iovapp://` URL 解析为类型化 `AppRoute`。
///
/// URL 形态：`iovapp://{routeCode}?{key}={value}&...`
/// - routeCode 统一小写点分（`{领域}.{页面}`），取自 host（也兼容 `iovapp:///routeCode` 的 path 形态）
/// - 参数取自 query，键大小写不敏感
/// - 路由白名单与参数约束复用 `AppNativeRouteRegistry`（APP 全局唯一来源）
/// - 未登记 routeCode / 参数键越界 / 必填参数缺失一律拒绝，绝不把字符串当任意 URL 或 selector 执行
///
/// 登录门禁不在此处处理：目标页面（消息中心 / 订单等）自行在进入时触发登录门禁。
struct AppDeepLinkRouter {
    static let scheme = "iovapp"

    /// 生产路由表：与 NATIVE 内容跳转共用同一注册表。
    static let production = AppDeepLinkRouter(nativeRegistry: .production)

    private let nativeRegistry: AppNativeRouteRegistry

    init(nativeRegistry: AppNativeRouteRegistry = .production) {
        self.nativeRegistry = nativeRegistry
    }

    /// 解析深链 URL → AppRoute。非 iovapp / 未登记 / 参数非法一律拒绝。
    func resolve(_ url: URL) -> Result<AppRoute, AppDeepLinkError> {
        guard url.scheme?.lowercased() == Self.scheme else {
            return .failure(.unsupportedScheme)
        }

        // routeCode：优先 host（iovapp://order.detail），否则 path（iovapp:///order.detail）
        let host = url.host?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let path = url.path.trimmingCharacters(in: CharacterSet(charactersIn: "/"))
        let rawCode = !host.isEmpty ? host : path
        let code = rawCode.lowercased()
        guard !code.isEmpty else {
            return .failure(.unsupportedRoute)
        }

        // 参数：query 解析，键统一 lowercased，空值忽略
        var params: [String: String] = [:]
        if let items = URLComponents(url: url, resolvingAgainstBaseURL: false)?.queryItems {
            for item in items {
                guard let value = item.value, !value.isEmpty else { continue }
                params[item.name.lowercased()] = value
            }
        }

        switch nativeRegistry.resolve(routeCode: code, params: params) {
        case let .success(destination):
            guard let route = destination.appRoute else {
                return .failure(.invalidParameters)
            }
            return .success(route)
        case .failure(.unsupportedRoute):
            return .failure(.unsupportedRoute)
        case .failure(.invalidParameters):
            return .failure(.invalidParameters)
        }
    }
}
