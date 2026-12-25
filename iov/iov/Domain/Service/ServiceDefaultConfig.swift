//
//  ServiceDefaultConfig.swift
//  iov
//
//  Created by CR IOS-APP-DSN-CR-044 on 2026/12/25.
//

import Foundation

/// 服务 Tab 内置默认编排（与 CMS 初始发布配置一致；全部入口 `target=NONE`，无假业务数据）。
///
/// - 双层兜底：CMS 发布校验必填 `roadside_assistance` + 客户端 `ServiceDefaultConfig` 常驻；
/// - 全部图标使用 `RESOURCE_KEY` 白名单业务键，不下发 SF Symbol 名；
/// - 文案复用既有本地化 key，中英文两套 Localizable.strings 保持一致。
enum ServiceDefaultConfig {

    /// 强兜底常驻入口（网络失败 / 空配置 / 后台误删时仍可达）
    static let requiredFallbackEntryKey = "roadside_assistance"

    /// 与 CMS 初始发布一致的默认页面
    static let page: ServicePageViewState = makePage()

    static func makePage() -> ServicePageViewState {
        let convenient = ServiceComponentViewState(
            id: "default_service_grid_convenient",
            sortNo: 10,
            titleKey: "convenient_service",
            content: .grid(columns: 4, items: [
                defaultItem(entryKey: "pickup_delivery", titleKey: "pick_up_and_drop_off", sortNo: 10),
                defaultItem(entryKey: "data_service", titleKey: "data_service", sortNo: 20),
                defaultItem(entryKey: "roadside_assistance", titleKey: "roadside_assistance", sortNo: 30),
                defaultItem(entryKey: "edit", titleKey: "edit", sortNo: 40)
            ]),
            rawType: "SERVICE_GRID",
            isDynamicData: false
        )

        let vehicleService = ServiceComponentViewState(
            id: "default_service_grid_vehicle_service",
            sortNo: 20,
            titleKey: "vehicle_service",
            content: .grid(columns: 4, items: [
                defaultItem(entryKey: "service_booking", titleKey: "service_booking", sortNo: 10),
                defaultItem(entryKey: "roadside_assistance", titleKey: "roadside_assistance", sortNo: 20),
                defaultItem(entryKey: "pickup_service", titleKey: "pick_up_service", sortNo: 30),
                defaultItem(entryKey: "vehicle_damage_report", titleKey: "vehicle_damage_report", sortNo: 40),
                defaultItem(entryKey: "maintenance_report", titleKey: "maintenance_report", sortNo: 50)
            ]),
            rawType: "SERVICE_GRID",
            isDynamicData: false
        )

        let vehicleTools = ServiceComponentViewState(
            id: "default_service_grid_vehicle_tools",
            sortNo: 30,
            titleKey: "vehicle_tools",
            content: .grid(columns: 4, items: [
                defaultItem(entryKey: "user_manual", titleKey: "user_manual", sortNo: 10),
                defaultItem(entryKey: "warranty_policy", titleKey: "warranty_policy", sortNo: 20),
                defaultItem(entryKey: "indicator_lights_explanation", titleKey: "indicator_lights_explanation", sortNo: 30),
                defaultItem(entryKey: "about_vehicle", titleKey: "about_vehicle", sortNo: 40)
            ]),
            rawType: "SERVICE_GRID",
            isDynamicData: false
        )

        return ServicePageViewState(
            schemaVersion: 1,
            pageCode: "SERVICE",
            releaseId: "service-default-config",
            publishedAt: nil,
            components: [convenient, vehicleService, vehicleTools],
            hasDynamicDataComponent: false
        )
    }

    private static func defaultItem(entryKey: String, titleKey: String, sortNo: Int) -> ServiceItemViewState {
        return ServiceItemViewState(
            id: "default_\(entryKey)_\(sortNo)",
            entryKey: entryKey,
            sortNo: sortNo,
            titleKey: titleKey,
            subtitleKey: nil,
            icon: .resourceKey(entryKey),
            target: .none,
            badge: nil,
            loginRequired: false,
            imageURL: nil
        )
    }

    /// 强兜底合并：若页面缺失 `roadside_assistance` 入口，则附加默认常驻入口（不伪造业务数据）。
    static func ensuringFallbackEntry(in page: ServicePageViewState) -> ServicePageViewState {
        let hasFallback = page.components.contains { component in
            if case let .grid(_, items) = component.content {
                return items.contains { $0.entryKey == requiredFallbackEntryKey }
            }
            return false
        }
        if hasFallback { return page }

        var components = page.components
        if let index = components.firstIndex(where: { component in
            if case .grid = component.content { return true }
            return false
        }), case let .grid(columns, items) = components[index].content {
            let nextSort = (items.map(\.sortNo).max() ?? 0) + 1
            var merged = items
            merged.append(defaultItem(entryKey: requiredFallbackEntryKey,
                                      titleKey: "roadside_assistance",
                                      sortNo: nextSort))
            let original = components[index]
            components[index] = ServiceComponentViewState(id: original.id,
                                                          sortNo: original.sortNo,
                                                          titleKey: original.titleKey,
                                                          content: .grid(columns: columns, items: merged),
                                                          rawType: original.rawType,
                                                          isDynamicData: original.isDynamicData)
        } else {
            let nextSort = (components.map(\.sortNo).max() ?? 0) + 1
            components.append(ServiceComponentViewState(
                id: "default_service_grid_fallback",
                sortNo: nextSort,
                titleKey: "vehicle_service",
                content: .grid(columns: 4,
                               items: [defaultItem(entryKey: requiredFallbackEntryKey,
                                                   titleKey: "roadside_assistance",
                                                   sortNo: 10)]),
                rawType: "SERVICE_GRID",
                isDynamicData: false
            ))
        }

        return ServicePageViewState(schemaVersion: page.schemaVersion,
                                    pageCode: page.pageCode,
                                    releaseId: page.releaseId,
                                    publishedAt: page.publishedAt,
                                    components: components,
                                    hasDynamicDataComponent: page.hasDynamicDataComponent)
    }
}
