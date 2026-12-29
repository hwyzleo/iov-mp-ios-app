//
//  ServiceEnergyDecodingTests.swift
//  iovTests
//
//  Created by CR IOS-APP-DSN-CR-045 on 2026/12/28.
//

import XCTest
@testable import iov

/// CR-045：SERVICE_ENERGY DTO 解码、缺省补齐、未知组件容错、半径换算、动态页缓存策略与跨端契约夹具。
final class ServiceEnergyDecodingTests: XCTestCase {

    override func setUp() {
        super.setUp()
        StubURLProtocol.reset()
        AuthEnvironment.shared.sessionRepository.clearSession()
    }

    override func tearDown() {
        StubURLProtocol.reset()
        AuthEnvironment.shared.sessionRepository.clearSession()
        super.tearDown()
    }

    // MARK: - 组件契约解码与映射

    func testDecodeServiceEnergyComponentContractFixture() throws {
        let payload = servicePageJSON(releaseId: "sr_energy", components: [
            serviceEnergyComponentJSON("sc_energy",
                                       sortNo: 15,
                                       titleKey: "service_energy_title",
                                       visible: true,
                                       radiusMeters: 8000,
                                       onlyAvailable: true,
                                       sourceScope: "SIMULATED"),
            serviceComponentJSON("sc_grid",
                                 type: "SERVICE_GRID",
                                 sortNo: 20,
                                 titleKey: "convenient_service",
                                 columns: 4,
                                 items: [serviceItemJSON(itemId: "si_1", entryKey: "roadside_assistance")])
        ])

        let dto = try XCTUnwrap(try decodeServiceEnvelope(payload).data)
        XCTAssertEqual(dto.components.count, 2)
        let rawEnergy = dto.components[0]
        XCTAssertEqual(rawEnergy.type, "SERVICE_ENERGY")
        XCTAssertEqual(rawEnergy.radiusMeters, 8000)
        XCTAssertEqual(rawEnergy.onlyAvailable, true)
        XCTAssertEqual(rawEnergy.sourceScope, "SIMULATED")
        XCTAssertTrue(rawEnergy.items.isEmpty, "SERVICE_ENERGY 零条目")
        XCTAssertTrue(rawEnergy.componentId == "sc_energy")

        let mapped = try ServiceViewStateMapper.mapPage(dto).get()
        XCTAssertEqual(mapped.components.map(\.id), ["sc_energy", "sc_grid"])
        let energy = mapped.components[0]
        XCTAssertEqual(energy.titleKey, "service_energy_title")
        guard case let .energy(config) = energy.content else {
            return XCTFail("SERVICE_ENERGY 必须分派为 .energy")
        }
        XCTAssertEqual(config.radiusMeters, 8000)
        XCTAssertEqual(config.onlyAvailable, true)
        XCTAssertEqual(config.sourceScope, .simulated)
        XCTAssertEqual(config.radiusKilometers, 8.0, accuracy: 0.0001)
        XCTAssertEqual(energy.rawType, "SERVICE_ENERGY")
        XCTAssertTrue(energy.isDynamicData)
        XCTAssertTrue(energy.hasRenderableContent)
        XCTAssertTrue(mapped.hasDynamicDataComponent)
        XCTAssertTrue(mapped.hasRenderableComponent, "仅含能源组件的页面不得被判为空配置")
    }

    func testDefaultsAndInvalidValueFallback() throws {
        // 缺省补齐：radiusMeters=5000 / onlyAvailable=false / sourceScope=ALL
        let missing = try decodeService(ServicePageDTO.self, servicePageJSON(
            releaseId: "sr_defaults",
            components: [
                serviceEnergyComponentJSON("energy_missing",
                                           radiusMeters: nil,
                                           onlyAvailable: nil,
                                           sourceScope: nil)
            ]
        ))
        let mappedMissing = try ServiceViewStateMapper.mapPage(missing).get()
        guard case let .energy(defaultConfig) = mappedMissing.components[0].content else {
            return XCTFail("energy")
        }
        XCTAssertEqual(defaultConfig.radiusMeters, 5000)
        XCTAssertFalse(defaultConfig.onlyAvailable)
        XCTAssertEqual(defaultConfig.sourceScope, .all)
        XCTAssertEqual(defaultConfig.radiusKilometers, 5.0, accuracy: 0.0001)

        // 非法值回退：半径越界 / 非数值 / 枚举非法 / 布尔非法 / 非白名单 titleKey
        let invalid = try decodeService(ServicePageDTO.self, servicePageJSON(
            releaseId: "sr_invalid",
            components: [
                serviceEnergyComponentJSON("energy_invalid",
                                           titleKey: "service_energy_empty",
                                           radiusMeters: 50,
                                           onlyAvailable: "not-bool",
                                           sourceScope: "BAD"),
                serviceEnergyComponentJSON("energy_invalid_high",
                                           titleKey: nil,
                                           radiusMeters: 60000,
                                           onlyAvailable: 1,
                                           sourceScope: "real"),
                serviceEnergyComponentJSON("energy_invalid_type",
                                           titleKey: "service_energy_title",
                                           radiusMeters: "abc",
                                           onlyAvailable: "true",
                                           sourceScope: 123)
            ]
        ))
        let mappedInvalid = try ServiceViewStateMapper.mapPage(invalid).get()
        XCTAssertEqual(mappedInvalid.components.count, 3)

        guard case let .energy(c0) = mappedInvalid.components[0].content else { return XCTFail() }
        XCTAssertEqual(c0.radiusMeters, 5000, "半径 <100 非法回退 5000")
        XCTAssertFalse(c0.onlyAvailable, "非法布尔回退 false")
        XCTAssertEqual(c0.sourceScope, .all, "非法枚举回退 ALL")
        XCTAssertNil(mappedInvalid.components[0].titleKey, "非白名单 titleKey 不可作为标题")

        guard case let .energy(c1) = mappedInvalid.components[1].content else { return XCTFail() }
        XCTAssertEqual(c1.radiusMeters, 5000, "半径 >50000 非法回退 5000")
        XCTAssertTrue(c1.onlyAvailable, "0/1 布尔容错")
        XCTAssertEqual(c1.sourceScope, .real, "枚举大小写不敏感")
        XCTAssertNil(mappedInvalid.components[1].titleKey, "可空=不显示标题行")

        guard case let .energy(c2) = mappedInvalid.components[2].content else { return XCTFail() }
        XCTAssertEqual(c2.radiusMeters, 5000, "非数值半径回退 5000")
        XCTAssertTrue(c2.onlyAvailable)
        XCTAssertEqual(c2.sourceScope, .all)
        XCTAssertEqual(mappedInvalid.components[2].titleKey, "service_energy_title")
    }

    func testRadiusConversionBoundaries() {
        let low = ServiceEnergyConfig(radiusMeters: 100, onlyAvailable: false, sourceScope: .all)
        XCTAssertEqual(low.radiusKilometers, 0.1, accuracy: 0.000001)
        XCTAssertEqual(low.radiusQueryValue, "0.1")

        let standard = ServiceEnergyConfig(radiusMeters: 5000, onlyAvailable: false, sourceScope: .all)
        XCTAssertEqual(standard.radiusKilometers, 5.0, accuracy: 0.000001)
        XCTAssertEqual(standard.radiusQueryValue, "5")

        let high = ServiceEnergyConfig(radiusMeters: 50000, onlyAvailable: false, sourceScope: .all)
        XCTAssertEqual(high.radiusKilometers, 50.0, accuracy: 0.000001)
        XCTAssertEqual(high.radiusQueryValue, "50")

        XCTAssertEqual(ServiceEnergyConfig(radiusMeters: 99).radiusMeters, 5000)
        XCTAssertEqual(ServiceEnergyConfig(radiusMeters: 50001).radiusMeters, 5000)
        XCTAssertEqual(ServiceEnergyConfig(radiusMeters: 100).radiusMeters, 100)
        XCTAssertEqual(ServiceEnergyConfig(radiusMeters: 50000).radiusMeters, 50000)
    }

    func testUnknownComponentToleranceKeepsKnownComponents() throws {
        let payload = servicePageJSON(releaseId: "sr_unknown", components: [
            serviceComponentJSON("unknown_future", type: "SERVICE_FUTURE", sortNo: 1, items: []),
            serviceEnergyComponentJSON("energy_1", sortNo: 10),
            serviceComponentJSON("unknown_old_energy_alias", type: "SERVICE_ENERGY_V2", sortNo: 20, items: []),
            serviceComponentJSON("grid_1",
                                 type: "SERVICE_GRID",
                                 sortNo: 30,
                                 items: [serviceItemJSON(itemId: "i1", entryKey: "roadside_assistance")])
        ])
        let dto = try decodeService(ServicePageDTO.self, payload)
        let mapped = try ServiceViewStateMapper.mapPage(dto).get()
        XCTAssertEqual(mapped.components.map(\.id), ["energy_1", "grid_1"],
                       "未知组件（含未来变体）忽略，能源与已知宫格正常展示")
        XCTAssertTrue(mapped.components.contains { if case .energy = $0.content { return true }; return false })
        XCTAssertTrue(mapped.components.contains { if case .grid = $0.content { return true }; return false })
    }

    func testHiddenEnergyComponentIsIgnoredWhileOtherComponentsRemain() throws {
        let payload = servicePageJSON(releaseId: "sr_hidden_energy", components: [
            serviceEnergyComponentJSON("energy_hidden", sortNo: 5, visible: false),
            serviceEnergyComponentJSON("energy_visible", sortNo: 10, visible: true),
            serviceComponentJSON("grid_1", type: "SERVICE_GRID", sortNo: 20,
                                 items: [serviceItemJSON(itemId: "i1", entryKey: "roadside_assistance")])
        ])
        let mapped = try ServiceViewStateMapper.mapPage(try decodeService(ServicePageDTO.self, payload)).get()
        XCTAssertEqual(mapped.components.map(\.id), ["energy_visible", "grid_1"],
                       "visible=false 的能源组件不渲染，其余已知组件正常展示")
    }

    func testDynamicCachePolicyDisablesETagForEnergyPageAndKeepsStaticPage() throws {
        XCTAssertTrue(ServiceCachePolicy.isDynamicDataComponent(type: "SERVICE_ENERGY"))
        XCTAssertTrue(ServiceCachePolicy.isDynamicDataComponent(type: " service_energy "))

        let energyPage = makeEnergyPageState(releaseId: "sr_energy")
        XCTAssertFalse(ServiceCachePolicy.allowsConditionalGET(for: energyPage))
        XCTAssertNil(ServiceCachePolicy.etag(for: energyPage))

        let staticPage = makeServicePageState(releaseId: "sr_static")
        XCTAssertTrue(ServiceCachePolicy.allowsConditionalGET(for: staticPage))
        XCTAssertEqual(ServiceCachePolicy.etag(for: staticPage), "\"sr_static\"")

        let cache = ServicePageCache()
        let context = makeServiceContext(isLoggedIn: true, userId: "user-1")
        cache.store(energyPage, for: context)
        let entry = cache.entry(for: context)
        XCTAssertNil(entry?.etag, "动态页不得派生 ETag")
        XCTAssertNil(ServiceCachePolicy.conditionalTag(for: entry))

        cache.store(staticPage, for: context)
        XCTAssertEqual(cache.entry(for: context)?.etag, "\"sr_static\"")
        XCTAssertEqual(ServiceCachePolicy.conditionalTag(for: cache.entry(for: context)), "\"sr_static\"")

        let energyRaw = try decodeService(ServicePageDTO.self, servicePageJSON(releaseId: "sr_raw_dynamic",
                                                                              components: [serviceEnergyComponentJSON("e1")]))
        let energyMapped = try ServiceViewStateMapper.mapPage(energyRaw).get()
        XCTAssertTrue(energyMapped.hasDynamicDataComponent)
        XCTAssertFalse(ServiceCachePolicy.allowsConditionalGET(for: energyMapped))
    }

    func testRealServiceEnergyPageDoesNotSendIfNoneMatchWhileStaticPageKeeps304() {
        let cache = ServicePageCache()
        let context = makeServiceContext(isLoggedIn: true, userId: "user-1")
        cache.store(makeEnergyPageState(releaseId: "sr_energy_cached"), for: context)

        let service = RealServiceService(api: ServiceAPI(client: makeStubbedAPIClient()),
                                         cache: cache,
                                         contextProvider: { context },
                                         sessionExpiryHandler: {})
        StubURLProtocol.handler = { _ in
            .json(serviceEnvelope(data: servicePageJSON(releaseId: "sr_energy_new", components: [
                serviceEnergyComponentJSON("energy_1")
            ])))
        }
        var captured: Result<ServicePageLoadOutcome, ServiceFailure>?
        service.loadCurrentPage { result in captured = result }
        waitUntil(timeout: 3, description: "energy page load") { captured != nil }
        guard case let .success(outcome) = captured else { return XCTFail("应成功加载动态页") }
        XCTAssertFalse(outcome.isNotModified)
        XCTAssertEqual(outcome.page.releaseId, "sr_energy_new")
        XCTAssertNil(StubURLProtocol.requests.first?.value(forHTTPHeaderField: "If-None-Match"),
                     "含 SERVICE_ENERGY 的缓存页不得发送 If-None-Match")
        XCTAssertTrue(ServiceCachePolicy.isDynamicDataComponent(type: outcome.page.components.first?.rawType))
    }

    // MARK: - 可配置跳转位（mapTarget / stationTarget / moreTarget）

    func testEnergyTargetFieldsDecodeAndMapToConfig() throws {
        let mapPayload = energyTargetJSON("NATIVE",
                                          routeCode: "service.energy.map",
                                          params: ["source": "energy", "zoom": "12"])
        let stationURL = "https://example.com/station?stationId=configured&tab=detail"
        let stationPayload = energyTargetJSON("H5", url: stationURL)
        let payload = servicePageJSON(releaseId: "sr_targets", components: [
            serviceEnergyComponentJSON("energy_targets",
                                       mapTarget: mapPayload,
                                       stationTarget: stationPayload,
                                       moreTarget: energyTargetJSON("NONE"))
        ])

        let dto = try decodeService(ServicePageDTO.self, payload)
        let raw = dto.components[0]
        XCTAssertEqual(raw.mapTarget?.type, "NATIVE")
        XCTAssertEqual(raw.mapTarget?.routeCode, "service.energy.map")
        XCTAssertEqual(raw.mapTarget?.params["source"], "energy")
        XCTAssertEqual(raw.stationTarget?.type, "H5")
        XCTAssertEqual(raw.stationTarget?.url, stationURL)
        XCTAssertEqual(raw.moreTarget?.type, "NONE")

        let mapped = try ServiceViewStateMapper.mapPage(dto).get()
        guard case let .energy(config) = mapped.components[0].content else {
            return XCTFail("应为能源组件")
        }
        XCTAssertEqual(config.mapTarget,
                       .native(routeCode: "service.energy.map",
                               params: ["source": "energy", "zoom": "12"]))
        XCTAssertEqual(config.stationTarget, .h5(URL(string: stationURL)!))
        XCTAssertNil(config.moreTarget, "type=NONE 视为不可点")
    }

    func testEnergyTargetsMissingInvalidAndLegacyPayloadsFallBackToNotClickable() throws {
        let payload = servicePageJSON(releaseId: "sr_target_fallback", components: [
            // 旧 CRM / CMS 无字段：保持不可点
            serviceEnergyComponentJSON("energy_legacy"),
            // 显式 NONE / null
            serviceEnergyComponentJSON("energy_none",
                                       mapTarget: energyTargetJSON("NONE"),
                                       stationTarget: energyTargetJSON("NONE"),
                                       moreTarget: NSNull()),
            // 类型 / 协议非法：不得令整页失败，逐项目回退不可点
            serviceEnergyComponentJSON("energy_invalid",
                                       mapTarget: "not-an-object",
                                       stationTarget: energyTargetJSON("H5", url: "http://example.com/insecure"),
                                       moreTarget: energyTargetJSON("NATIVE", routeCode: "   ")),
            serviceEnergyComponentJSON("energy_invalid_credentials",
                                       mapTarget: energyTargetJSON("H5", url: "https://user:pass@example.com/x"),
                                       stationTarget: energyTargetJSON("DEEPLINK", url: "https://example.com/x")),
            serviceEnergyComponentJSON("energy_missing_route",
                                       moreTarget: energyTargetJSON("NATIVE", params: ["stationId": "1"]))
        ])

        let dto = try decodeService(ServicePageDTO.self, payload)
        let mapped = try ServiceViewStateMapper.mapPage(dto).get()
        XCTAssertEqual(mapped.components.count, 5, "非法 target 不影响组件与页面映射")

        for component in mapped.components {
            guard case let .energy(config) = component.content else {
                return XCTFail("应为能源组件: \(component.id)")
            }
            XCTAssertNil(config.mapTarget, "\(component.id) mapTarget 应不可点")
            XCTAssertNil(config.stationTarget, "\(component.id) stationTarget 应不可点")
            XCTAssertNil(config.moreTarget, "\(component.id) moreTarget 应不可点")
        }
    }

    func testEnergyTargetParserDirectlyDropsNoneUnknownAndInvalid() throws {
        let noneDTO = try decodeService(ServiceTargetDTO.self, energyTargetJSON("NONE"))
        XCTAssertNil(ServiceEnergyTargetParser.clickableTarget(from: noneDTO))
        XCTAssertNil(ServiceEnergyTargetParser.clickableTarget(from: nil))

        let unknownDTO = try decodeService(ServiceTargetDTO.self, energyTargetJSON("UNKNOWN"))
        XCTAssertNil(ServiceEnergyTargetParser.clickableTarget(from: unknownDTO))

        let httpDTO = try decodeService(ServiceTargetDTO.self,
                                        energyTargetJSON("H5", url: "http://example.com/a"))
        XCTAssertNil(ServiceEnergyTargetParser.clickableTarget(from: httpDTO))

        let nativeDTO = try decodeService(ServiceTargetDTO.self,
                                          energyTargetJSON("NATIVE",
                                                           routeCode: "station.detail",
                                                           params: ["stationId": "1"]))
        XCTAssertEqual(ServiceEnergyTargetParser.clickableTarget(from: nativeDTO),
                       .native(routeCode: "station.detail", params: ["stationId": "1"]))
    }

    func testStationMapperPreservesDTOIdAsStationIdString() {
        let fromNumeric = ServiceEnergyMapper.mapStation(ServiceEnergyStationDTO(id: "42",
                                                                                stationCode: "ST001",
                                                                                stationName: "站点"))
        XCTAssertEqual(fromNumeric.id, "ST001", "既有视图标识保持不变")
        XCTAssertEqual(fromNumeric.stationId, "42", "stationId 取站点 id 字符串")

        let decoded = try? decodeService(ServiceEnergyStationDTO.self, energyStationJSON())
        XCTAssertEqual(decoded.flatMap { ServiceEnergyMapper.mapStation($0).stationId }, "1",
                       "数字 id 经 identifier 容错解码为字符串")

        let missingId = ServiceEnergyMapper.mapStation(ServiceEnergyStationDTO(stationCode: "ST002",
                                                                               stationName: "无 id 站点"))
        XCTAssertEqual(missingId.stationId, "ST002", "id 缺失时回退视图稳定标识")
    }

    // MARK: - 下游契约夹具解码

    func testNearbyPageContractFixtureDecodingAndPageLevelFields() throws {
        let payload = energyNearbyPayload(
            items: [energyStationJSON(stationCode: "ST001",
                                      stationName: "站点 A",
                                      address: "地址 A",
                                      distanceMeters: 1234,
                                      idleGunCount: 2,
                                      occupiedGunCount: 1,
                                      unknownGunCount: 3,
                                      simulated: true,
                                      price: [
                                        "electricityFee": 0.85,
                                        "serviceFee": 0.35,
                                        "parkingFee": "5 元/小时",
                                        "currency": "CNY",
                                        "unit": "CNY/kWh",
                                        "known": true,
                                        "sourceUpdateTime": "2026-12-28T10:05:00Z"
                                      ])],
            total: 1,
            radiusStationTotal: 7,
            page: 1,
            size: 1
        )
        let page = try decodeService(ServiceEnergyNearbyPageDTO.self, payload)
        XCTAssertEqual(page.total, 1)
        XCTAssertEqual(page.radiusStationTotal, 7)
        XCTAssertEqual(page.page, 1)
        XCTAssertEqual(page.size, 1)
        let item = try XCTUnwrap(page.items.first)
        XCTAssertEqual(item.stationCode, "ST001")
        XCTAssertEqual(item.distanceMeters, 1234)
        XCTAssertEqual(item.idleGunCount, 2)
        XCTAssertEqual(item.occupiedGunCount, 1)
        XCTAssertEqual(item.unknownGunCount, 3)
        XCTAssertEqual(item.simulated, true)
        XCTAssertEqual(item.price?.electricityFee, 0.85)
        XCTAssertEqual(item.price?.serviceFee, 0.35)
        XCTAssertEqual(item.price?.parkingFee, "5 元/小时")
        XCTAssertEqual(item.price?.known, true)
        XCTAssertEqual(item.price?.unit, "CNY/kWh")
    }

    func testNearbyDTOMissingNullAndMalformedFieldsAreTolerated() throws {
        let payload: [String: Any] = [
            "items": [
                ["stationCode": "OK",
                 "stationName": "站点",
                 "distanceMeters": "999",
                 "idleGunCount": "2",
                 "price": NSNull(),
                 "simulated": "false"],
                "bad-item",
                ["stationCode": "OK2", "stationName": "站点2", "price": ["known": false, "electricityFee": NSNull()]]
            ],
            "total": "0",
            "radiusStationTotal": 4,
            "page": "not-int",
            "size": NSNull()
        ]
        let page = try decodeService(ServiceEnergyNearbyPageDTO.self, payload)
        XCTAssertEqual(page.items.count, 2, "非法元素丢弃，不整包失败")
        XCTAssertEqual(page.items[0].distanceMeters, 999)
        XCTAssertEqual(page.items[0].idleGunCount, 2)
        XCTAssertNil(page.items[0].price)
        XCTAssertEqual(page.items[0].simulated, false)
        XCTAssertNotNil(page.items[1].price)
        XCTAssertEqual(page.items[1].price?.known, false)
        XCTAssertNil(page.items[1].price?.electricityFee)
        XCTAssertEqual(page.total, 0)
        XCTAssertEqual(page.radiusStationTotal, 4)
        XCTAssertNil(page.page)
        XCTAssertNil(page.size)
    }

    func testTSPStatusLocationFixturesDecode() throws {
        let validData = serviceEnvelope(data: energyStatusSnapshotJSON())
        let valid = try TspManager.makeDecoder().decode(TspResponse<VehicleStatusSnapshotDTO>.self, from: validData)
        let snapshot = try XCTUnwrap(valid.data)
        let latField = try XCTUnwrap(snapshot.fields?.first { $0.fieldCode == "LOCATION_LATITUDE" })
        let lonField = try XCTUnwrap(snapshot.fields?.first { $0.fieldCode == "LOCATION_LONGITUDE" })
        XCTAssertEqual(latField.quality, "VALID")
        XCTAssertEqual(lonField.value?.value as? Double, 121.4737)
        XCTAssertNotNil(latField.collectedAt)
        XCTAssertNotNil(latField.expiresAt)

        // 未授权四字段：value=null / quality=UNKNOWN / collectedAt=null / expiresAt=null / reasonCode=PRIVACY_NOT_GRANTED
        let unauthorizedData = serviceEnvelope(data: energyStatusSnapshotJSON(
            latitude: nil,
            longitude: nil,
            quality: "UNKNOWN",
            collectedAt: nil,
            expiresAt: nil,
            reasonCode: "PRIVACY_NOT_GRANTED"
        ))
        let unauthorized = try TspManager.makeDecoder().decode(TspResponse<VehicleStatusSnapshotDTO>.self, from: unauthorizedData)
        let unauthorizedSnapshot = try XCTUnwrap(unauthorized.data)
        let unauthorizedField = try XCTUnwrap(unauthorizedSnapshot.fields?.first)
        XCTAssertNil(unauthorizedField.value)
        XCTAssertNil(unauthorizedField.collectedAt)
        XCTAssertNil(unauthorizedField.expiresAt)
        XCTAssertEqual(unauthorizedField.quality, "UNKNOWN")
        XCTAssertEqual(unauthorizedField.reasonCode, "PRIVACY_NOT_GRANTED")
        XCTAssertEqual(ServiceEnergyLocationPolicy.resolve(snapshot: unauthorizedSnapshot,
                                                          now: Date(timeIntervalSince1970: 1_800_000_000)),
                       .unauthorized)

        // STALE（云端 quality=STALE）
        let staleData = serviceEnvelope(data: energyStatusSnapshotJSON(quality: "STALE",
                                                                       collectedAt: "2026-12-28T09:00:00Z",
                                                                       expiresAt: "2026-12-28T10:00:00Z"))
        let stale = try TspManager.makeDecoder().decode(TspResponse<VehicleStatusSnapshotDTO>.self, from: staleData)
        let staleSnapshot = try XCTUnwrap(stale.data)
        let staleOutcome = ServiceEnergyLocationPolicy.resolve(snapshot: staleSnapshot,
                                                               now: Date(timeIntervalSince1970: 1_790_000_000))
        guard case let .stale(location) = staleOutcome else {
            return XCTFail("STALE 快照应判 stale")
        }
        XCTAssertEqual(location.quality, .stale)
        XCTAssertNotNil(location.collectedAt)
    }
}
