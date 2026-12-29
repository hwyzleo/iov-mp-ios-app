//
//  ExploreNativeRouteRegistry.swift
//  iov
//
//  Created by CR IOS-APP-DSN-CR-012 on 2026/11/26.
//

import Foundation

/// 客户端已实现的既有原生页面命令。
/// 新增 NATIVE 映射时必须同时登记到 `ExploreNativeRouteRegistry` 并补充测试。
enum ExploreNativeDestination: Equatable {
    case orderDetail(orderNo: String)
    /// 购车首页（推荐页 NATIVE 目标，CR-029 §37.3）
    case marketingIndex
    /// 预约试驾创建表单（探索域 NATIVE 目标，CR-047 §55.1）
    case testDriveAppointmentCreate
}

enum ExploreTargetResolutionError: Error, Equatable {
    case unavailable
    case insecureURL
    case unsupportedNativeRoute
    case invalidNativeParameters
}

struct ExploreNativeRouteRegistration {
    let routeCode: String
    let allowedParamKeys: Set<String>
    let makeDestination: ([String: String]) -> ExploreNativeDestination?

    init(routeCode: String,
         allowedParamKeys: Set<String>,
         makeDestination: @escaping ([String: String]) -> ExploreNativeDestination?) {
        self.routeCode = routeCode
        self.allowedParamKeys = Set(allowedParamKeys.map { $0.lowercased() })
        self.makeDestination = makeDestination
    }
}

/// CMS 的 NATIVE 目标只提供 `routeCode + params`；客户端必须显式登记，
/// 未登记的 routeCode / 未允许的参数键一律拒绝（设计 §4.3、§8）。
struct ExploreNativeRouteRegistry {

    /// 生产注册表：只登记已实现并经评审的路由编码，其余 NATIVE 目标默认拒绝。
    /// - `marketing.index`：购车首页（CR-029 §37.3，无参数）。
    /// - `marketing.testdrive.appointment.create`：预约试驾创建表单（CR-047 §55.1，无参数）。
    /// - `order.detail`：订单详情，待 CMS 确认后启用（见 IOS-APP-路由编码）。
    static let production = ExploreNativeRouteRegistry(registrations: [
        ExploreNativeRouteRegistration(routeCode: "marketing.index",
                                       allowedParamKeys: []) { _ in
            return .marketingIndex
        },
        ExploreNativeRouteRegistration(routeCode: "marketing.testdrive.appointment.create",
                                       allowedParamKeys: []) { _ in
            return .testDriveAppointmentCreate
        }
    ])

    private let registrations: [String: ExploreNativeRouteRegistration]

    init(registrations: [ExploreNativeRouteRegistration]) {
        var map: [String: ExploreNativeRouteRegistration] = [:]
        for registration in registrations {
            let code = registration.routeCode.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
            guard !code.isEmpty else { continue }
            map[code] = registration
        }
        self.registrations = map
    }

    var isEmpty: Bool { registrations.isEmpty }

    func resolve(routeCode: String, params: [String: String]) -> Result<ExploreNativeDestination, ExploreTargetResolutionError> {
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
