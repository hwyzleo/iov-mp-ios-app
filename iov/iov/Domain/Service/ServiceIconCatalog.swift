//
//  ServiceIconCatalog.swift
//  iov
//
//  Created by CR IOS-APP-DSN-CR-044 on 2026/12/25.
//

import Foundation

/// 服务入口图标资源 key 白名单（与 MKT-CMS-DSN-CR-013 对齐，`icon.value == entryKey`）。
///
/// 配置层只允许下发稳定业务 key 或受控 https 图片 URL；SF Symbol 名仅作为客户端内部映射结果，
/// 不得出现在 CMS / 默认配置中。未知 key 降级为无图标（不显示原始 key）。
enum ServiceIconCatalog {

    /// 允许的 RESOURCE_KEY 集合（与 CMS 白名单一致）
    static let whitelistedResourceKeys: Set<String> = [
        "pickup_delivery",
        "data_service",
        "roadside_assistance",
        "edit",
        "service_booking",
        "pickup_service",
        "vehicle_damage_report",
        "maintenance_report",
        "user_manual",
        "warranty_policy",
        "indicator_lights_explanation",
        "about_vehicle"
    ]

    /// 内部 SF Symbol 映射（唯一允许出现 SF Symbol 名的地方之一）
    private static let symbolByResourceKey: [String: String] = [
        "pickup_delivery": "car.fill",
        "data_service": "antenna.radiowaves.left.and.right",
        "roadside_assistance": "lifepreserver.fill",
        "edit": "square.and.pencil",
        "service_booking": "calendar.badge.plus",
        "pickup_service": "car.side.front.open.fill",
        "vehicle_damage_report": "exclamationmark.shield",
        "maintenance_report": "doc.text.below.ecg",
        "user_manual": "book.closed.fill",
        "warranty_policy": "shield.righthalf.filled",
        "indicator_lights_explanation": "lightbulb.fill",
        "about_vehicle": "info.circle.fill"
    ]

    /// 是否为受控资源 key
    static func isWhitelistedResourceKey(_ key: String?) -> Bool {
        guard let key = key?.trimmingCharacters(in: .whitespacesAndNewlines) else { return false }
        return whitelistedResourceKeys.contains(key)
    }

    /// 资源 key → 内部 SF Symbol 名（未登记返回 nil）
    static func symbolName(for resourceKey: String?) -> String? {
        guard let key = resourceKey?.trimmingCharacters(in: .whitespacesAndNewlines) else { return nil }
        guard whitelistedResourceKeys.contains(key) else { return nil }
        return symbolByResourceKey[key]
    }
}
