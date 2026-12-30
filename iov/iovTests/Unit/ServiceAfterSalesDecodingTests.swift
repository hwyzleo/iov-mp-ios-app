//
//  ServiceAfterSalesDecodingTests.swift
//  iovTests
//
//  Created by CR IOS-APP-DSN-CR-048 on 2026/12/30.
//

import XCTest
@testable import iov

/// CR-048：SERVICE_AFTER_SALES 组件 / 门店 DTO 解码、目标解析、缓存策略与跨端夹具。
final class ServiceAfterSalesDecodingTests: XCTestCase {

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

    // MARK: - 组件契约夹具

    func testDecodeAfterSalesComponentFlatFieldsAndDispatch() throws {
        let payload = servicePageJSON(releaseId: "sr_after_sales", components: [
            serviceAfterSalesComponentJSON(
                "sc_after_sales",
                sortNo: 25,
                radiusMeters: 8000,
                imageUrl: "https://cdn.example.com/as.png",
                imageTarget: afterSalesTargetJSON("H5", url: "https://example.com/img"),
                storeTarget: afterSalesTargetJSON("NATIVE",
                                                  routeCode: "service.aftersales.store",
                                                  params: ["dealershipCode": "configured"]),
                bookingTarget: afterSalesTargetJSON("NATIVE",
                                                    routeCode: "service.aftersales.booking",
                                                    params: ["dealershipCode": "configured"]),
                moreTarget: afterSalesTargetJSON("NATIVE",
                                                 routeCode: "service.aftersales.storeList")
            ),
            serviceComponentJSON("sc_grid",
                                 type: "SERVICE_GRID",
                                 sortNo: 30,
                                 items: [serviceItemJSON(itemId: "si_1", entryKey: "roadside_assistance")])
        ])

        let dto = try XCTUnwrap(try decodeServiceEnvelope(payload).data)
        XCTAssertEqual(dto.components.count, 2)
        let raw = dto.components[0]
        XCTAssertEqual(raw.type, "SERVICE_AFTER_SALES")
        XCTAssertNil(raw.titleKey)
        XCTAssertEqual(raw.radiusMeters, 8000)
        XCTAssertEqual(raw.imageUrl, "https://cdn.example.com/as.png")
        XCTAssertEqual(raw.imageTarget?.type, "H5")
        XCTAssertEqual(raw.storeTarget?.routeCode, "service.aftersales.store")
        XCTAssertEqual(raw.bookingTarget?.params["dealershipCode"], "configured")
        XCTAssertEqual(raw.moreTarget?.routeCode, "service.aftersales.storeList")
        XCTAssertTrue(raw.items.isEmpty, "SERVICE_AFTER_SALES 零条目")

        let mapped = try ServiceViewStateMapper.mapPage(dto).get()
        XCTAssertEqual(mapped.components.map(\.id), ["sc_after_sales", "sc_grid"])
        let component = mapped.components[0]
        XCTAssertNil(component.titleKey, "无 titleKey 标题行")
        guard case let .afterSales(config) = component.content else {
            return XCTFail("SERVICE_AFTER_SALES 必须分派为 .afterSales")
        }
        XCTAssertEqual(config.radiusMeters, 8000)
        XCTAssertEqual(config.radiusQueryValue, "8000")
        XCTAssertEqual(config.imageURL?.absoluteString, "https://cdn.example.com/as.png")
        XCTAssertEqual(config.imageTarget, .h5(URL(string: "https://example.com/img")!))
        XCTAssertEqual(config.storeTarget,
                       .native(routeCode: "service.aftersales.store",
                               params: ["dealershipCode": "configured"]))
        XCTAssertEqual(config.bookingTarget?.routeCodeOnly, "service.aftersales.booking")
        XCTAssertEqual(config.moreTarget?.routeCodeOnly, "service.aftersales.storeList")
        XCTAssertTrue(component.isDynamicData)
        XCTAssertTrue(component.hasRenderableContent)
        XCTAssertTrue(mapped.hasDynamicDataComponent)
    }

    func testDefaultsAndInvalidValueFallback() throws {
        let payload = servicePageJSON(releaseId: "sr_defaults", components: [
            serviceAfterSalesComponentJSON("as_default",
                                           radiusMeters: nil,
                                           imageUrl: nil,
                                           imageTarget: afterSalesTargetJSON("NONE"),
                                           storeTarget: afterSalesTargetJSON("UNKNOWN"),
                                           bookingTarget: afterSalesTargetJSON("H5", url: "http://insecure.example.com/a"),
                                           moreTarget: nil),
            serviceAfterSalesComponentJSON("as_low", radiusMeters: 99),
            serviceAfterSalesComponentJSON("as_high", radiusMeters: 50001),
            serviceAfterSalesComponentJSON("as_text", radiusMeters: "abc"),
            serviceAfterSalesComponentJSON("as_title_ignored", titleKey: "service_after_sales_error"),
            serviceAfterSalesComponentJSON("as_hidden", visible: false)
        ])
        let mapped = try ServiceViewStateMapper.mapPage(try decodeService(ServicePageDTO.self, payload)).get()
        XCTAssertEqual(mapped.components.map(\.id),
                       ["as_default", "as_low", "as_high", "as_text", "as_title_ignored"],
                       "visible=false 忽略；非法配置容错不丢弃组件")

        guard case let .afterSales(defaultConfig) = mapped.components[0].content else { return XCTFail() }
        XCTAssertEqual(defaultConfig.radiusMeters, 5000)
        XCTAssertNil(defaultConfig.imageURL)
        XCTAssertNil(defaultConfig.imageTarget)
        XCTAssertNil(defaultConfig.storeTarget)
        XCTAssertNil(defaultConfig.bookingTarget)
        XCTAssertNil(defaultConfig.moreTarget)

        for index in [1, 2, 3] {
            guard case let .afterSales(config) = mapped.components[index].content else { return XCTFail() }
            XCTAssertEqual(config.radiusMeters, 5000, "非法半径回退 5000")
        }
        XCTAssertNil(mapped.components[4].titleKey, "售后组件固定无 titleKey 标题行")
    }

    func testUnknownComponentAndLegacyCMSWithoutAfterSalesStillRenderOtherComponents() throws {
        let payload = servicePageJSON(releaseId: "sr_legacy", components: [
            serviceComponentJSON("unknown_future", type: "SERVICE_FUTURE", sortNo: 1),
            serviceComponentJSON("grid_1",
                                 type: "SERVICE_GRID",
                                 sortNo: 20,
                                 items: [serviceItemJSON(itemId: "i1", entryKey: "roadside_assistance")])
        ])
        let mapped = try ServiceViewStateMapper.mapPage(try decodeService(ServicePageDTO.self, payload)).get()
        XCTAssertEqual(mapped.components.map(\.id), ["grid_1"])
        XCTAssertFalse(mapped.hasDynamicDataComponent)
        XCTAssertTrue(mapped.hasRenderableComponent)
    }

    // MARK: - 半径 / 目标

    func testRadiusBoundsAndQueryValueUseMetersDirectly() {
        XCTAssertEqual(ServiceAfterSalesConfig().radiusMeters, 5000)
        XCTAssertEqual(ServiceAfterSalesConfig(radiusMeters: 100).radiusMeters, 100)
        XCTAssertEqual(ServiceAfterSalesConfig(radiusMeters: 50000).radiusMeters, 50000)
        XCTAssertEqual(ServiceAfterSalesConfig(radiusMeters: 99).radiusMeters, 5000)
        XCTAssertEqual(ServiceAfterSalesConfig(radiusMeters: 50001).radiusMeters, 5000)
        XCTAssertEqual(ServiceAfterSalesConfig(radiusMeters: 5000).radiusQueryValue, "5000")
        XCTAssertEqual(ServiceAfterSalesConfig(radiusMeters: 100).radiusQueryValue, "100")
        XCTAssertEqual(ServiceAfterSalesConfig(radiusMeters: 50000).radiusQueryValue, "50000")
    }

    func testTargetParserAndInjectorRules() {
        XCTAssertNil(ServiceAfterSalesTargetParser.clickableTarget(from: nil))
        XCTAssertNil(ServiceAfterSalesTargetParser.clickableTarget(from: ServiceTargetDTO(type: "NONE")))
        XCTAssertNil(ServiceAfterSalesTargetParser.clickableTarget(from: ServiceTargetDTO(type: "FUTURE")))
        XCTAssertNil(ServiceAfterSalesTargetParser.clickableTarget(from: ServiceTargetDTO(type: "H5", url: "http://example.com")))
        XCTAssertEqual(ServiceAfterSalesTargetParser.clickableTarget(
            from: ServiceTargetDTO(type: "H5", url: "https://example.com/a")),
                       .h5(URL(string: "https://example.com/a")!))

        let native = ServiceTargetViewState.native(routeCode: "service.aftersales.store",
                                                   params: ["dealershipCode": "configured",
                                                            "foo": "bar"])
        XCTAssertEqual(ServiceAfterSalesTargetInjector.injectDealershipCode(" DC001 ", into: native),
                       .native(routeCode: "service.aftersales.store",
                               params: ["dealershipCode": "DC001", "foo": "bar"]),
                       "有门店覆盖同名 dealershipCode 并保留其它参数")
        XCTAssertEqual(ServiceAfterSalesTargetInjector.injectDealershipCode(nil, into: native), native)
        XCTAssertEqual(ServiceAfterSalesTargetInjector.injectDealershipCode("  ", into: native), native)

        let h5 = ServiceTargetViewState.h5(URL(string: "https://example.com/a?x=1")!)
        XCTAssertEqual(ServiceAfterSalesTargetInjector.injectDealershipCode("DC001", into: h5), h5,
                       "H5 不追加门店参数")

        XCTAssertNil(ServiceAfterSalesTargetInjector.target(nil, store: makeAfterSalesStore()))
        XCTAssertEqual(ServiceAfterSalesTargetInjector.target(native, store: nil), native,
                       "无门店时不注入门店标识")
    }

    // MARK: - 门店 DTO 容错

    func testStoreDTODecodingTolerantFields() throws {
        let full = try decodeService(ServiceAfterSalesStoreDTO.self, afterSalesStoreJSON(
            displayLabel: "营业中",
            distanceMeters: 1234
        ))
        XCTAssertEqual(full.dealershipCode, "DC001")
        XCTAssertEqual(full.name, "示例售后门店")
        XCTAssertEqual(full.distanceMeters, 1234)
        XCTAssertEqual(full.capabilityCodes, ["MAINTENANCE", "REPAIR"])
        XCTAssertEqual(full.displayLabel, "营业中")
        XCTAssertEqual(full.canInitiateBooking, true)

        // Long / 字符串 / 浮点距离容错
        XCTAssertEqual(try decodeService(ServiceAfterSalesStoreDTO.self, afterSalesStoreJSON(distanceMeters: 1234.0)).distanceMeters, 1234)
        XCTAssertEqual(try decodeService(ServiceAfterSalesStoreDTO.self, afterSalesStoreJSON(distanceMeters: "4321")).distanceMeters, 4321)

        // 缺失 / 非法字段不崩溃
        let minimal = try decodeService(ServiceAfterSalesStoreDTO.self, [
            "dealershipCode": "DC002",
            "distanceMeters": NSNull(),
            "canInitiateBooking": "not-bool",
            "capabilityCodes": ["A", 1, NSNull(), "B"],
            "lon": "bad",
            "lat": 31
        ])
        XCTAssertEqual(minimal.dealershipCode, "DC002")
        XCTAssertNil(minimal.distanceMeters)
        XCTAssertNil(minimal.displayLabel, "displayLabel 缺失不编造")
        XCTAssertNil(minimal.canInitiateBooking, "未知 booking 状态保持 nil")
        XCTAssertEqual(minimal.capabilityCodes, ["A", "B"])
        XCTAssertNil(minimal.lon)
        XCTAssertEqual(minimal.lat, 31)

        let empty = try decodeService(ServiceAfterSalesStoreDTO.self, [String: Any]())
        XCTAssertNil(empty.dealershipCode)
        XCTAssertNil(empty.name)
        XCTAssertNil(empty.distanceMeters)

        let mapped = ServiceAfterSalesMapper.mapStore(minimal)
        XCTAssertNil(mapped.displayLabel)
        XCTAssertNil(mapped.distanceMeters)
        XCTAssertFalse(mapped.isBookingAvailable, "nil 视为不可预约")
    }

    // MARK: - 缓存策略

    func testDynamicCachePolicyForAfterSalesPageAndStaticPageKeeps304() throws {
        XCTAssertTrue(ServiceCachePolicy.isDynamicDataComponent(type: "SERVICE_AFTER_SALES"))
        XCTAssertTrue(ServiceCachePolicy.isDynamicDataComponent(type: " service_after_sales "))

        let afterSalesPage = makeAfterSalesPageState(releaseId: "sr_as")
        XCTAssertFalse(ServiceCachePolicy.allowsConditionalGET(for: afterSalesPage))
        XCTAssertNil(ServiceCachePolicy.etag(for: afterSalesPage))

        let cache = ServicePageCache()
        let context = makeServiceContext(isLoggedIn: true, userId: "user-1")
        cache.store(afterSalesPage, for: context)
        let entry = cache.entry(for: context)
        XCTAssertNil(entry?.etag, "含售后组件页面不得派生 ETag")
        XCTAssertNil(ServiceCachePolicy.conditionalTag(for: entry))
        XCTAssertFalse(ServiceCachePolicy.canReuseNotModified(cached: entry,
                                                              context: context,
                                                              responseETag: "\"sr_as\""))

        let staticPage = makeServicePageState(releaseId: "sr_static")
        XCTAssertTrue(ServiceCachePolicy.allowsConditionalGET(for: staticPage))
        XCTAssertEqual(ServiceCachePolicy.etag(for: staticPage), "\"sr_static\"")
    }

    func testRealServiceAfterSalesPageNeverSendsIfNoneMatchWhileStaticKeeps304() {
        let cache = ServicePageCache()
        let context = makeServiceContext(isLoggedIn: true, userId: "user-1")
        cache.store(makeAfterSalesPageState(releaseId: "sr_as_cached"), for: context)

        let service = RealServiceService(api: ServiceAPI(client: makeStubbedAPIClient()),
                                         cache: cache,
                                         contextProvider: { context },
                                         sessionExpiryHandler: {})
        StubURLProtocol.handler = { _ in
            .json(serviceEnvelope(data: servicePageJSON(releaseId: "sr_as_new", components: [
                serviceAfterSalesComponentJSON("as_1")
            ])))
        }
        var captured: Result<ServicePageLoadOutcome, ServiceFailure>?
        service.loadCurrentPage { captured = $0 }
        waitUntil(timeout: 3, description: "after-sales page load") { captured != nil }
        guard case let .success(outcome) = captured else { return XCTFail("应成功加载动态页") }
        XCTAssertFalse(outcome.isNotModified)
        XCTAssertEqual(outcome.page.releaseId, "sr_as_new")
        XCTAssertNil(StubURLProtocol.requests.first?.value(forHTTPHeaderField: "If-None-Match"),
                     "含 SERVICE_AFTER_SALES 的缓存页不得发送 If-None-Match")
        XCTAssertNil(ServiceCachePolicy.etag(for: outcome.page))

        // 静态页 304 保持
        StubURLProtocol.reset()
        cache.store(makeServicePageState(releaseId: "sr_static"), for: context)
        StubURLProtocol.handler = { _ in
            StubURLProtocol.StubResponse(status: 304,
                                         body: Data(),
                                         headers: ["ETag": "\"sr_static\""])
        }
        var staticCaptured: Result<ServicePageLoadOutcome, ServiceFailure>?
        service.loadCurrentPage { staticCaptured = $0 }
        waitUntil(timeout: 3, description: "static page 304") { staticCaptured != nil }
        guard case let .success(staticOutcome) = staticCaptured else { return XCTFail("静态页 304 应成功复用") }
        XCTAssertTrue(staticOutcome.isNotModified)
        XCTAssertEqual(StubURLProtocol.requests.first?.value(forHTTPHeaderField: "If-None-Match"), "\"sr_static\"")
    }
}

private extension ServiceTargetViewState {
    var routeCodeOnly: String? {
        if case let .native(routeCode, _) = self { return routeCode }
        return nil
    }
}
