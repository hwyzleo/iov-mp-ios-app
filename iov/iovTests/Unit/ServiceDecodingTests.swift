//
//  ServiceDecodingTests.swift
//  iovTests
//
//  Created by CR IOS-APP-DSN-CR-044 on 2026/12/25.
//

import XCTest
@testable import iov

/// CR-044：服务页 DTO 解码（元素级容错 / conditions 忽略 / target / icon）与映射分派。
final class ServiceDecodingTests: XCTestCase {

    // MARK: - 完整契约解码

    func testDecodeFullPageWithComponentsItemsTargetsAndIgnoredConditions() throws {
        let payload = servicePageJSON(releaseId: "sr_full", components: [
            serviceComponentJSON("sc_grid",
                                 type: "SERVICE_GRID",
                                 sortNo: 20,
                                 titleKey: "vehicle_service",
                                 columns: 4,
                                 items: [
                                    serviceItemJSON(itemId: "si_2",
                                                    entryKey: "roadside_assistance",
                                                    sortNo: 20,
                                                    titleKey: "roadside_assistance",
                                                    icon: ["kind": "RESOURCE_KEY", "value": "roadside_assistance"],
                                                    target: ["type": "NONE"],
                                                    badge: "NEW",
                                                    loginRequired: true,
                                                    conditions: ["always": true]),
                                    serviceItemJSON(itemId: "si_1",
                                                    entryKey: "service_booking",
                                                    sortNo: 10,
                                                    titleKey: "service_booking",
                                                    icon: ["kind": "IMAGE_URL", "value": "https://cdn.example.com/icon.png"],
                                                    target: ["type": "NATIVE",
                                                             "routeCode": "service.booking",
                                                             "params": ["id": "1"]])
                                 ],
                                 conditions: ["user": "vip"]),
            serviceComponentJSON("sc_banner",
                                 type: "SERVICE_BANNER",
                                 sortNo: 10,
                                 intervalSeconds: 6,
                                 items: [
                                    serviceItemJSON(itemId: "bi_1",
                                                    entryKey: "banner_1",
                                                    sortNo: 10,
                                                    titleKey: "service_coming_soon",
                                                    target: ["type": "H5", "url": "https://example.com/page"],
                                                    imageUrl: "https://cdn.example.com/banner.png")
                                 ]),
            serviceComponentJSON("sc_notice",
                                 type: "SERVICE_NOTICE",
                                 sortNo: 30,
                                 titleKey: "service_coming_soon",
                                 bodyKey: "service_empty",
                                 items: [["itemId": "ignored"]]),
            serviceComponentJSON("sc_unknown", type: "SERVICE_FUTURE", sortNo: 40, items: []),
            serviceComponentJSON("sc_hidden", type: "SERVICE_GRID", sortNo: 5, visible: false, items: []),
            "bad-component-element",
            123
        ])

        let envelope = try decodeServiceEnvelope(payload)
        let dto = try XCTUnwrap(envelope.data)
        XCTAssertEqual(dto.schemaVersion, 1)
        XCTAssertEqual(dto.pageCode, "SERVICE")
        XCTAssertEqual(dto.releaseId, "sr_full")
        XCTAssertEqual(dto.components.count, 5, "非法数组元素按元素级容错丢弃")

        let mapped = try ServiceViewStateMapper.mapPage(dto).get()
        XCTAssertEqual(mapped.releaseId, "sr_full")
        XCTAssertEqual(mapped.pageCode, "SERVICE")
        XCTAssertNotNil(mapped.publishedAt)
        XCTAssertFalse(mapped.hasDynamicDataComponent)
        XCTAssertEqual(mapped.components.map(\.id), ["sc_banner", "sc_grid", "sc_notice"],
                       "按 sortNo 排序；未知/隐藏组件忽略")

        guard case let .banner(interval, bannerItems) = mapped.components[0].content else {
            return XCTFail("Banner 组件应分派为 SERVICE_BANNER")
        }
        XCTAssertEqual(interval, 6)
        XCTAssertEqual(bannerItems.count, 1)
        XCTAssertEqual(bannerItems.first?.titleKey, "service_coming_soon")
        XCTAssertEqual(bannerItems.first?.imageURL?.absoluteString, "https://cdn.example.com/banner.png")
        XCTAssertEqual(bannerItems.first?.target, .h5(URL(string: "https://example.com/page")!))

        guard case let .grid(columns, gridItems) = mapped.components[1].content else {
            return XCTFail("宫格组件应分派为 SERVICE_GRID")
        }
        XCTAssertEqual(columns, 4)
        XCTAssertEqual(gridItems.map(\.id), ["si_1", "si_2"], "items 按 sortNo 排序")
        XCTAssertEqual(gridItems[0].target,
                       .native(routeCode: "service.booking", params: ["id": "1"]))
        XCTAssertEqual(gridItems[0].icon, .imageURL(URL(string: "https://cdn.example.com/icon.png")!))
        XCTAssertEqual(gridItems[1].target, .none)
        XCTAssertEqual(gridItems[1].icon, .resourceKey("roadside_assistance"))
        XCTAssertEqual(gridItems[1].badge, "NEW")
        XCTAssertTrue(gridItems[1].loginRequired)

        guard case let .notice(bodyKey) = mapped.components[2].content else {
            return XCTFail("公告组件应分派为 SERVICE_NOTICE")
        }
        XCTAssertEqual(bodyKey, "service_empty")
        XCTAssertEqual(mapped.components[2].titleKey, "service_coming_soon")

        // conditions 不参与客户端判定：即使携带不匹配条件也不得过滤组件/条目
        XCTAssertEqual(mapped.components[1].hasRenderableContent, true)
    }

    // MARK: - 元素级容错 / 缺省

    func testDTOElementLevelToleranceAndInvalidFallbacks() throws {
        let payload = servicePageJSON(releaseId: "sr_tol",
                                      schemaVersion: "99",
                                      publishedAt: "not-a-date",
                                      components: [
            serviceComponentJSON("bad1",
                                 type: "SERVICE_GRID",
                                 sortNo: "abc",
                                 titleKey: 123,
                                 columns: "bad",
                                 visible: "not-bool",
                                 items: [
                                    serviceItemJSON(itemId: "i1",
                                                    entryKey: "roadside_assistance",
                                                    sortNo: 10,
                                                    titleKey: 42,
                                                    icon: ["kind": "IMAGE_URL", "value": "http://insecure.example.com/a.png"],
                                                    target: ["type": "H5", "url": "http://example.com"]),
                                    serviceItemJSON(itemId: "i2",
                                                    entryKey: "service_booking",
                                                    sortNo: 20,
                                                    icon: ["kind": "SF_SYMBOL", "value": "car.fill"],
                                                    target: ["type": "UNKNOWN", "foo": 1]),
                                    serviceItemJSON(itemId: nil, entryKey: "drop_me"),
                                    "bad-item",
                                    42,
                                    serviceItemJSON(itemId: "i3",
                                                    entryKey: "data_service",
                                                    sortNo: 30,
                                                    imageUrl: "https://cdn.example.com/x.png")
                                 ]),
            serviceComponentJSON("banner_bad",
                                 type: "SERVICE_BANNER",
                                 intervalSeconds: 99,
                                 items: [
                                    serviceItemJSON(itemId: "bi_bad", entryKey: "b1",
                                                    imageUrl: "http://insecure/banner.png"),
                                    serviceItemJSON(itemId: "bi_good", entryKey: "b2",
                                                    imageUrl: "https://cdn.example.com/banner.png"),
                                    serviceItemJSON(itemId: "bi_none", entryKey: "b3")
                                 ])
        ])

        let dto = try XCTUnwrap(try decodeServiceEnvelope(payload).data)
        let mapped = try ServiceViewStateMapper.mapPage(dto).get()

        XCTAssertEqual(mapped.schemaVersion, 99, "未知 schemaVersion 不崩溃且透传")
        XCTAssertNil(mapped.publishedAt, "非法时间降级为 nil 不失败")

        guard case let .grid(columns, items) = mapped.components[0].content else {
            return XCTFail("宫格组件")
        }
        XCTAssertEqual(columns, 4, "非法 columns 回退 4")
        XCTAssertNil(mapped.components[0].titleKey)
        XCTAssertEqual(items.map(\.id), ["i1", "i2", "i3"])
        XCTAssertNil(items[0].titleKey, "非字符串 titleKey 忽略")
        XCTAssertEqual(items[0].icon, .none, "非法 IMAGE_URL 图标降级为无图标")
        XCTAssertEqual(items[0].target, .invalid, "非 https H5 目标拒绝")
        XCTAssertEqual(items[1].icon, .none, "SF Symbol 名不作为 RESOURCE_KEY 接受")
        XCTAssertEqual(items[1].target, .unknown, "未知 target.type 走 unknown")

        guard case let .banner(interval, bannerItems) = mapped.components[1].content else {
            return XCTFail("Banner 组件")
        }
        XCTAssertEqual(interval, 5, "非法 intervalSeconds 回退 5")
        XCTAssertEqual(bannerItems.map(\.id), ["bi_good"], "非法 / 缺失 imageUrl 隐藏该帧")
    }

    func testMissingComponentsDefaultsEmptyAndMissingReleaseIdFails() throws {
        let minimal = try decodeService(ServicePageDTO.self, ["releaseId": "sr_min"])
        XCTAssertEqual(minimal.components, [])
        let mapped = try ServiceViewStateMapper.mapPage(minimal).get()
        XCTAssertEqual(mapped.components, [])
        XCTAssertFalse(mapped.hasRenderableComponent)

        let missingRelease = try decodeService(ServicePageDTO.self, ["pageCode": "SERVICE"])
        XCTAssertEqual(ServiceViewStateMapper.mapPage(missingRelease).serviceFailureValue, .invalidResponse)
    }

    // MARK: - 分派与回退

    func testComponentDispatchFallbacksAndStableOrdering() throws {
        XCTAssertEqual(ServiceViewStateMapper.resolveColumns(nil), 4)
        XCTAssertEqual(ServiceViewStateMapper.resolveColumns(2), 2)
        XCTAssertEqual(ServiceViewStateMapper.resolveColumns(3), 3)
        XCTAssertEqual(ServiceViewStateMapper.resolveColumns(4), 4)
        XCTAssertEqual(ServiceViewStateMapper.resolveColumns(1), 4)
        XCTAssertEqual(ServiceViewStateMapper.resolveColumns(5), 4)

        XCTAssertEqual(ServiceViewStateMapper.resolveBannerInterval(nil), 5)
        XCTAssertEqual(ServiceViewStateMapper.resolveBannerInterval(3), 3)
        XCTAssertEqual(ServiceViewStateMapper.resolveBannerInterval(10), 10)
        XCTAssertEqual(ServiceViewStateMapper.resolveBannerInterval(2), 5)
        XCTAssertEqual(ServiceViewStateMapper.resolveBannerInterval(11), 5)

        // 组件缺省 sortNo 按原始顺序稳定；items 缺省 sortNo 同样稳定
        let payload = servicePageJSON(releaseId: "sr_sort", components: [
            serviceComponentJSON("c_missing_first",
                                 type: "SERVICE_GRID",
                                 sortNo: nil,
                                 columns: 3,
                                 items: [
                                    serviceItemJSON(itemId: "no_sort_1", entryKey: "roadside_assistance", sortNo: nil),
                                    serviceItemJSON(itemId: "no_sort_2", entryKey: "data_service", sortNo: nil)
                                 ]),
            serviceComponentJSON("c_explicit",
                                 type: "SERVICE_GRID",
                                 sortNo: 5,
                                 columns: 2,
                                 items: [
                                    serviceItemJSON(itemId: "sort_20", entryKey: "edit", sortNo: 20),
                                    serviceItemJSON(itemId: "sort_10", entryKey: "data_service", sortNo: 10)
                                 ]),
            serviceComponentJSON("c_missing_second",
                                 type: "SERVICE_NOTICE",
                                 sortNo: nil,
                                 titleKey: "service_coming_soon",
                                 bodyKey: "service_empty")
        ])
        let dto = try XCTUnwrap(try decodeServiceEnvelope(payload).data)
        let mapped = try ServiceViewStateMapper.mapPage(dto).get()
        XCTAssertEqual(mapped.components.map(\.id),
                       ["c_missing_first", "c_missing_second", "c_explicit"])

        guard case let .grid(_, defaultSortedItems) = mapped.components[0].content else {
            return XCTFail("宫格")
        }
        XCTAssertEqual(defaultSortedItems.map(\.id), ["no_sort_1", "no_sort_2"])

        guard case let .grid(columns, items) = mapped.components[2].content else {
            return XCTFail("宫格 2")
        }
        XCTAssertEqual(columns, 2)
        XCTAssertEqual(items.map(\.id), ["sort_10", "sort_20"])
    }

    // MARK: - 图标 / 文案 / 默认配置

    func testIconWhitelistMappingAndLocalizationFallbacks() {
        let expectedKeys: Set<String> = [
            "pickup_delivery", "data_service", "roadside_assistance", "edit",
            "service_booking", "pickup_service", "vehicle_damage_report",
            "maintenance_report", "user_manual", "warranty_policy",
            "indicator_lights_explanation", "about_vehicle"
        ]
        XCTAssertEqual(ServiceIconCatalog.whitelistedResourceKeys, expectedKeys)
        for key in expectedKeys {
            XCTAssertNotNil(ServiceIconCatalog.symbolName(for: key), "白名单 key 必须有内部映射: \(key)")
            XCTAssertEqual(ServiceViewStateMapper.mapIcon(ServiceIconDTO(kind: "RESOURCE_KEY", value: key)),
                           .resourceKey(key))
        }
        XCTAssertNil(ServiceIconCatalog.symbolName(for: "unknown_key"))
        XCTAssertNil(ServiceIconCatalog.symbolName(for: "car.fill"), "SF Symbol 名不得作为资源 key")
        XCTAssertEqual(ServiceViewStateMapper.mapIcon(ServiceIconDTO(kind: "RESOURCE_KEY", value: "car.fill")), .none)
        XCTAssertEqual(ServiceViewStateMapper.mapIcon(ServiceIconDTO(kind: "RESOURCE_KEY", value: "unknown_key")), .none)
        XCTAssertEqual(ServiceViewStateMapper.mapIcon(ServiceIconDTO(kind: "IMAGE_URL", value: "https://cdn.example.com/a.png")),
                       .imageURL(URL(string: "https://cdn.example.com/a.png")!))
        XCTAssertEqual(ServiceViewStateMapper.mapIcon(ServiceIconDTO(kind: "IMAGE_URL", value: "http://cdn.example.com/a.png")), .none)
        XCTAssertEqual(ServiceViewStateMapper.mapIcon(ServiceIconDTO(kind: "IMAGE_URL", value: "https://user:pass@cdn.example.com/a.png")), .none)

        XCTAssertEqual(ServiceL10n.text(for: "convenient_service", fallbackKey: "service_error_unknown"),
                       NSLocalizedString("convenient_service", comment: ""))
        let unknownFallback = ServiceL10n.text(for: "service_key_that_does_not_exist", fallbackKey: "service_error_unknown")
        XCTAssertFalse(unknownFallback.isEmpty)
        XCTAssertNotEqual(unknownFallback, "service_key_that_does_not_exist")
        XCTAssertNotEqual(unknownFallback, "service_error_unknown")
        let invalidFallback = ServiceL10n.text(for: "Bad Raw Key!", fallbackKey: "service_error_unknown")
        XCTAssertNotEqual(invalidFallback, "Bad Raw Key!")
        XCTAssertNotEqual(invalidFallback, "service_error_unknown")
    }

    func testDefaultConfigMatchesBaseLineAndKeepsRoadsideFallback() {
        let page = ServiceDefaultConfig.page
        XCTAssertEqual(page.components.count, 3)
        XCTAssertEqual(page.components.map(\.titleKey), ["convenient_service", "vehicle_service", "vehicle_tools"])
        XCTAssertEqual(page.components.map(\.sortNo), [10, 20, 30])
        XCTAssertFalse(page.hasDynamicDataComponent)

        var entryKeys: [String] = []
        var titleKeys: [String] = []
        for component in page.components {
            guard case let .grid(columns, items) = component.content else {
                return XCTFail("默认配置应为 SERVICE_GRID")
            }
            XCTAssertEqual(columns, 4)
            for item in items {
                entryKeys.append(item.entryKey)
                titleKeys.append(item.titleKey ?? "")
                XCTAssertEqual(item.target, .none, "默认配置全部 target=NONE")
                XCTAssertEqual(item.icon, .resourceKey(item.entryKey), "默认配置 icon.value=entryKey")
                XCTAssertFalse(item.loginRequired)
            }
        }
        XCTAssertEqual(entryKeys, [
            "pickup_delivery", "data_service", "roadside_assistance", "edit",
            "service_booking", "roadside_assistance", "pickup_service",
            "vehicle_damage_report", "maintenance_report",
            "user_manual", "warranty_policy", "indicator_lights_explanation", "about_vehicle"
        ])
        XCTAssertEqual(titleKeys, [
            "pick_up_and_drop_off", "data_service", "roadside_assistance", "edit",
            "service_booking", "roadside_assistance", "pick_up_service",
            "vehicle_damage_report", "maintenance_report",
            "user_manual", "warranty_policy", "indicator_lights_explanation", "about_vehicle"
        ])

        // 后台误删 roadside_assistance：客户端合并常驻兜底入口
        let stripped = makeServicePageState(components: [
            makeServiceGridComponent(items: [makeServiceItem(entryKey: "data_service", titleKey: "data_service")])
        ])
        let merged = ServiceDefaultConfig.ensuringFallbackEntry(in: stripped)
        let mergedItems = merged.components.flatMap { component -> [ServiceItemViewState] in
            if case let .grid(_, items) = component.content { return items }
            return []
        }
        XCTAssertTrue(mergedItems.contains { $0.entryKey == "roadside_assistance" })

        // 已有 roadside_assistance 时不重复添加
        let already = makeServicePageState(components: [
            makeServiceGridComponent(items: [makeServiceItem(entryKey: "roadside_assistance")])
        ])
        XCTAssertEqual(ServiceDefaultConfig.ensuringFallbackEntry(in: already), already)
    }
}

private extension Result {
    var serviceFailureValue: Failure? {
        if case let .failure(error) = self { return error }
        return nil
    }
}
