//
//  ExploreNativeRouteRegistry.swift
//  iov
//
//  Created by CR IOS-APP-DSN-CR-012 on 2026/11/26.
//

import Foundation

// NATIVE 路由白名单已统一收敛到 `AppNativeRouteRegistry`（APP 全局唯一来源）。
// 保留探索域旧类型名作为别名，避免调用点与历史测试无谓改动。
typealias ExploreNativeDestination = AppNativeDestination
typealias ExploreNativeRouteRegistry = AppNativeRouteRegistry
typealias ExploreNativeRouteRegistration = AppNativeRouteRegistration

enum ExploreTargetResolutionError: Error, Equatable {
    case unavailable
    case insecureURL
    case unsupportedNativeRoute
    case invalidNativeParameters
}
