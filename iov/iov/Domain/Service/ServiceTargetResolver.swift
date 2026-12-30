//
//  ServiceTargetResolver.swift
//  iov
//
//  Created by CR IOS-APP-DSN-CR-044 on 2026/12/25.
//

import Foundation

// MARK: - H5 白名单策略

/// H5 / 图片 URL 安全策略（对齐 `ExploreWebPolicy` 机制，fail-closed）。
enum ServiceWebPolicy {

    /// 可选域名白名单扩展点：为空时按机制仅校验绝对 https + 非空 host + 不带凭证；
    /// 后续如需收紧域名，只在此集中登记即可。
    static let allowedHosts: Set<String> = []

    static func isAllowedH5URL(_ url: URL) -> Bool {
        guard isAbsoluteHTTPS(url) else { return false }
        return url.user == nil && url.password == nil
    }

    static func isAbsoluteHTTPS(_ url: URL) -> Bool {
        guard url.scheme?.lowercased() == "https" else { return false }
        guard let host = url.host, !host.isEmpty else { return false }
        if !allowedHosts.isEmpty, !allowedHosts.contains(host.lowercased()) {
            return false
        }
        return true
    }

    /// 校验字符串形式的图片 URL；空白 / 非法 / 非 https / 带凭证一律返回 nil
    static func allowedImageURL(from string: String?) -> URL? {
        guard let trimmed = string?.trimmingCharacters(in: .whitespacesAndNewlines),
              !trimmed.isEmpty,
              !trimmed.contains(where: { $0.isWhitespace }),
              let url = URL(string: trimmed),
              isAllowedH5URL(url) else {
            return nil
        }
        return url
    }
}

// MARK: - NATIVE 路由兼容别名

enum ServiceTargetResolutionError: Error, Equatable {
    case unsupportedNativeRoute
    case invalidNativeParameters
    case insecureURL
    case invalidTarget
}

// NATIVE 路由白名单已统一收敛到 `AppNativeRouteRegistry`（APP 全局唯一来源）。
typealias ServiceNativeDestination = AppNativeDestination
typealias ServiceNativeRouteRegistry = AppNativeRouteRegistry
typealias ServiceNativeRouteRegistration = AppNativeRouteRegistration

func serviceNativeParamValue(named name: String, in params: [String: String]) -> String? {
    nativeParamValue(named: name, in: params)
}

// MARK: - 目标解析

enum ServiceRouteCommand: Equatable {
    case web(URL)
    case native(ServiceNativeDestination)
    /// NONE：明确占位（本地化「敬请期待」轻提示，不跳转、不伪造成功）
    case comingSoon
}

/// 纯逻辑目标解析器：只有明确合法且已完成白名单校验的目标才生成路由命令。
struct ServiceTargetResolver {

    private let nativeRegistry: ServiceNativeRouteRegistry

    init(nativeRegistry: ServiceNativeRouteRegistry = .production) {
        self.nativeRegistry = nativeRegistry
    }

    func resolve(_ target: ServiceTargetViewState) -> Result<ServiceRouteCommand, ServiceTargetResolutionError> {
        switch target {
        case let .h5(url):
            guard ServiceWebPolicy.isAllowedH5URL(url) else {
                return .failure(.insecureURL)
            }
            return .success(.web(url))
        case let .native(routeCode, params):
            guard !routeCode.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
                return .failure(.invalidNativeParameters)
            }
            switch nativeRegistry.resolve(routeCode: routeCode, params: params) {
            case let .success(destination):
                return .success(.native(destination))
            case .failure(.unsupportedRoute):
                return .failure(.unsupportedNativeRoute)
            case .failure(.invalidParameters):
                return .failure(.invalidNativeParameters)
            }
        case .none:
            return .success(.comingSoon)
        case .unknown, .invalid:
            return .failure(.invalidTarget)
        }
    }
}
