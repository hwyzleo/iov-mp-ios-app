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

// MARK: - NATIVE 路由注册表

/// 服务域原生目标（本期无已登记落地页，预留结构）
struct ServiceNativeDestination: Equatable {
    let routeCode: String
    let params: [String: String]
}

enum ServiceTargetResolutionError: Error, Equatable {
    case unsupportedNativeRoute
    case invalidNativeParameters
    case insecureURL
    case invalidTarget
}

struct ServiceNativeRouteRegistration {
    let routeCode: String
    let allowedParamKeys: Set<String>
    let makeDestination: ([String: String]) -> ServiceNativeDestination?

    init(routeCode: String,
         allowedParamKeys: Set<String>,
         makeDestination: @escaping ([String: String]) -> ServiceNativeDestination?) {
        self.routeCode = routeCode
        self.allowedParamKeys = Set(allowedParamKeys.map { $0.lowercased() })
        self.makeDestination = makeDestination
    }
}

/// 服务域 NATIVE 白名单注册表（IOS-APP-DSN-CR-044 §4）。
///
/// 本期没有服务域原生落地页 / routeCode，生产注册表为空：
/// 任何 NATIVE 目标（无论 routeCode 与参数）均未登记并一律拒绝，不跳空页。
struct ServiceNativeRouteRegistry {

    static let production = ServiceNativeRouteRegistry(registrations: [])

    private let registrations: [String: ServiceNativeRouteRegistration]

    init(registrations: [ServiceNativeRouteRegistration]) {
        var map: [String: ServiceNativeRouteRegistration] = [:]
        for registration in registrations {
            let code = registration.routeCode.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            guard !code.isEmpty else { continue }
            map[code] = registration
        }
        self.registrations = map
    }

    var isEmpty: Bool { registrations.isEmpty }

    func resolve(routeCode: String, params: [String: String]) -> Result<ServiceNativeDestination, ServiceTargetResolutionError> {
        let code = routeCode.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !code.isEmpty, let registration = registrations[code] else {
            return .failure(.unsupportedNativeRoute)
        }
        for key in params.keys {
            guard registration.allowedParamKeys.contains(key.lowercased()) else {
                return .failure(.invalidNativeParameters)
            }
        }
        guard let destination = registration.makeDestination(params) else {
            return .failure(.invalidNativeParameters)
        }
        return .success(destination)
    }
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
            case let .failure(error):
                return .failure(error)
            }
        case .none:
            return .success(.comingSoon)
        case .unknown, .invalid:
            return .failure(.invalidTarget)
        }
    }
}
