//
//  ServiceViewStateMapper.swift
//  iov
//
//  Created by CR IOS-APP-DSN-CR-044 on 2026/12/25.
//

import Foundation

/// DTO → UI 状态的纯映射层。
///
/// - 未知组件 / 未知目标 / 未登记图标 / 非法条目均忽略或降级，不令整页失败；
/// - 条件字段不参与任何映射或客户端判定（服务端已求值，响应只含 `visible`）；
/// - 输出稳定排序（`sortNo` 升序，缺省 `sortNo` 按原始顺序稳定排列）。
enum ServiceViewStateMapper {

    static let supportedColumns: Set<Int> = [2, 3, 4]
    static let defaultColumns = 4
    static let defaultBannerInterval = 5
    static let bannerIntervalRange = 3...10

    // MARK: - 页面

    static func mapPage(_ dto: ServicePageDTO) -> Result<ServicePageViewState, ServiceFailure> {
        guard let releaseId = normalized(dto.releaseId) else {
            return .failure(.invalidResponse)
        }

        let rawComponents = dto.components
        let hasDynamic = rawComponents.contains { ServiceCachePolicy.isDynamicDataComponent(type: $0.type) }

        var mapped: [(sortNo: Int, index: Int, component: ServiceComponentViewState)] = []
        var seenComponentIds = Set<String>()
        for (index, raw) in rawComponents.enumerated() {
            guard let componentId = normalized(raw.componentId),
                  seenComponentIds.insert(componentId).inserted else {
                continue
            }
            // 服务端已求值：visible=false 不渲染
            guard raw.visible ?? true else { continue }

            let type = (raw.type ?? "").trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
            let sortNo = raw.sortNo ?? index
            let titleKey = normalized(raw.titleKey)
            let component: ServiceComponentViewState?

            switch type {
            case "SERVICE_GRID":
                let columns = resolveColumns(raw.columns)
                let items = mapItems(raw.items, requireImageURL: false)
                component = ServiceComponentViewState(id: componentId,
                                                      sortNo: sortNo,
                                                      titleKey: titleKey,
                                                      content: .grid(columns: columns, items: items),
                                                      rawType: raw.type,
                                                      isDynamicData: false)
            case "SERVICE_BANNER":
                let interval = resolveBannerInterval(raw.intervalSeconds)
                let items = mapItems(raw.items, requireImageURL: true)
                component = ServiceComponentViewState(id: componentId,
                                                      sortNo: sortNo,
                                                      titleKey: titleKey,
                                                      content: .banner(intervalSeconds: interval, items: items),
                                                      rawType: raw.type,
                                                      isDynamicData: false)
            case "SERVICE_NOTICE":
                component = ServiceComponentViewState(id: componentId,
                                                      sortNo: sortNo,
                                                      titleKey: titleKey,
                                                      content: .notice(bodyKey: normalized(raw.bodyKey)),
                                                      rawType: raw.type,
                                                      isDynamicData: false)
            case "SERVICE_AFTER_SALES":
                // MKT-CMS-DSN-CR-016 修订 / IOS-APP-DSN-CR-048 修订：组件层零条目、平铺配置；
                // titleKey 区分缺失/null（默认显示 service_after_sales_title）与显式空串（隐藏）。
                let config = ServiceAfterSalesConfig(
                    titleKey: ServiceAfterSalesConfig.resolveTitleKey(fromDTO: raw.titleKey),
                    radiusMeters: raw.radiusMeters,
                    imageUrl: raw.imageUrl,
                    imageTarget: ServiceAfterSalesTargetParser.clickableTarget(from: raw.imageTarget),
                    storeTarget: ServiceAfterSalesTargetParser.clickableTarget(from: raw.storeTarget),
                    bookingTarget: ServiceAfterSalesTargetParser.clickableTarget(from: raw.bookingTarget),
                    moreTarget: ServiceAfterSalesTargetParser.clickableTarget(from: raw.moreTarget)
                )
                component = ServiceComponentViewState(id: componentId,
                                                      sortNo: sortNo,
                                                      titleKey: nil,
                                                      content: .afterSales(config),
                                                      rawType: raw.type,
                                                      isDynamicData: true)
            case "SERVICE_ENERGY":
                // MKT-CMS-DSN-CR-014：组件层平铺配置；零条目（items 忽略），
                // 缺省补齐 radiusMeters=5000 / onlyAvailable=false / sourceScope=ALL，非法值回退；
                // titleKey 白名单仅 `service_energy_title`（可空=不显示标题行）。
                let config = ServiceEnergyConfig(
                    radiusMeters: raw.radiusMeters,
                    onlyAvailable: raw.onlyAvailable,
                    sourceScope: raw.sourceScope,
                    mapTarget: ServiceEnergyTargetParser.clickableTarget(from: raw.mapTarget),
                    stationTarget: ServiceEnergyTargetParser.clickableTarget(from: raw.stationTarget),
                    moreTarget: ServiceEnergyTargetParser.clickableTarget(from: raw.moreTarget)
                )
                component = ServiceComponentViewState(id: componentId,
                                                      sortNo: sortNo,
                                                      titleKey: resolveEnergyTitleKey(raw.titleKey),
                                                      content: .energy(config),
                                                      rawType: raw.type,
                                                      isDynamicData: true)
            default:
                // 未知组件类型忽略并继续渲染其余已知组件
                component = nil
            }

            if let component = component {
                mapped.append((sortNo, index, component))
            }
        }

        mapped.sort { lhs, rhs in
            if lhs.sortNo == rhs.sortNo { return lhs.index < rhs.index }
            return lhs.sortNo < rhs.sortNo
        }

        return .success(ServicePageViewState(
            schemaVersion: dto.schemaVersion,
            pageCode: normalized(dto.pageCode),
            releaseId: releaseId,
            publishedAt: parseTimestamp(dto.publishedAt),
            components: mapped.map(\.component),
            hasDynamicDataComponent: hasDynamic
        ))
    }

    // MARK: - 组件配置回退

    /// 能源组件标题白名单：仅 `service_energy_title` 可配置（可空=不显示标题行）；
    /// 其余 fixed 文案 key 不可作为标题，非法值忽略。
    static func resolveEnergyTitleKey(_ raw: String?) -> String? {
        guard let key = normalized(raw), key == "service_energy_title" else { return nil }
        return key
    }

    static func resolveColumns(_ raw: Int?) -> Int {
        guard let raw = raw, supportedColumns.contains(raw) else {
            return defaultColumns
        }
        return raw
    }

    static func resolveBannerInterval(_ raw: Int?) -> Int {
        guard let raw = raw, bannerIntervalRange.contains(raw) else {
            return defaultBannerInterval
        }
        return raw
    }

    // MARK: - 条目

    private static func mapItems(_ rawItems: [ServiceItemDTO],
                                 requireImageURL: Bool) -> [ServiceItemViewState] {
        var mapped: [(sortNo: Int, index: Int, item: ServiceItemViewState)] = []
        var seenIds = Set<String>()
        for (index, raw) in rawItems.enumerated() {
            guard let itemId = normalized(raw.itemId),
                  seenIds.insert(itemId).inserted,
                  let entryKey = normalized(raw.entryKey) else {
                continue
            }
            let imageURL = ServiceWebPolicy.allowedImageURL(from: raw.imageUrl)
            if requireImageURL, imageURL == nil {
                // 非法 / 缺失轮播图隐藏该帧，不显示假图
                continue
            }
            let item = ServiceItemViewState(
                id: itemId,
                entryKey: entryKey,
                sortNo: raw.sortNo ?? index,
                titleKey: normalized(raw.titleKey),
                subtitleKey: normalized(raw.subtitleKey),
                icon: mapIcon(raw.icon),
                target: mapTarget(raw.target),
                badge: normalized(raw.badge),
                loginRequired: raw.loginRequired ?? false,
                imageURL: imageURL
            )
            mapped.append((item.sortNo, index, item))
        }

        mapped.sort { lhs, rhs in
            if lhs.sortNo == rhs.sortNo { return lhs.index < rhs.index }
            return lhs.sortNo < rhs.sortNo
        }
        return mapped.map(\.item)
    }

    // MARK: - 目标 / 图标

    static func mapTarget(_ dto: ServiceTargetDTO?) -> ServiceTargetViewState {
        guard let dto = dto else { return .invalid }
        let type = (dto.type ?? "").trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
        switch type {
        case "NONE":
            return .none
        case "H5":
            guard let url = ServiceWebPolicy.allowedImageURL(from: dto.url) else {
                return .invalid
            }
            return .h5(url)
        case "NATIVE":
            guard let routeCode = normalized(dto.routeCode) else {
                return .invalid
            }
            return .native(routeCode: routeCode, params: dto.params)
        default:
            // 未知 target.type 走 unknown：忽略不跳转
            return .unknown
        }
    }

    static func mapIcon(_ dto: ServiceIconDTO?) -> ServiceIconViewState {
        guard let dto = dto,
              let kind = dto.kind?.trimmingCharacters(in: .whitespacesAndNewlines).uppercased() else {
            return .none
        }
        switch kind {
        case "RESOURCE_KEY":
            guard ServiceIconCatalog.isWhitelistedResourceKey(dto.value),
                  let key = normalized(dto.value) else {
                return .none
            }
            return .resourceKey(key)
        case "IMAGE_URL":
            guard let url = ServiceWebPolicy.allowedImageURL(from: dto.value) else {
                return .none
            }
            return .imageURL(url)
        default:
            return .none
        }
    }

    // MARK: - 工具

    private static func normalized(_ value: String?) -> String? {
        guard let value = value?.trimmingCharacters(in: .whitespacesAndNewlines), !value.isEmpty else {
            return nil
        }
        return value
    }

    private static func parseTimestamp(_ text: String?) -> Date? {
        guard let text = normalized(text) else { return nil }
        return TspManager.parseTimestamp(from: text)
    }
}
