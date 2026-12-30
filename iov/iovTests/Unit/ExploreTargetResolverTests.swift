//
//  ExploreTargetResolverTests.swift
//  iovTests
//
//  Created by CR IOS-APP-DSN-CR-012 on 2026/11/26.
//

import XCTest
@testable import iov

/// TC-012-5：目标矩阵与默认拒绝。
final class ExploreTargetResolverTests: XCTestCase {

    private let resolver = ExploreTargetResolver()

    func testArticleAndCardRequireBothIdentifiers() {
        let article = ArticleRevisionRef(articleId: "a1", revisionId: "r1")
        XCTAssertEqual(resolver.resolve(.article(article)), .success(.article(article)))

        let emptyArticle = ArticleRevisionRef(articleId: " ", revisionId: "r1")
        XCTAssertEqual(resolver.resolve(.article(emptyArticle)), .failure(.unavailable))

        let card = CardRevisionRef(cardId: "c1", revisionId: "cr1")
        XCTAssertEqual(resolver.resolve(.card(card)), .success(.card(card)))
        XCTAssertEqual(resolver.resolve(.card(CardRevisionRef(cardId: "c1", revisionId: ""))),
                       .failure(.unavailable))
    }

    func testH5OnlyAcceptsAbsoluteHTTPSWithoutCredentials() throws {
        let https = try XCTUnwrap(URL(string: "https://example.com/path"))
        guard case let .success(.web(url)) = resolver.resolve(.h5(https)) else {
            return XCTFail("expected web route")
        }
        XCTAssertEqual(url, https)

        let uppercaseScheme = try XCTUnwrap(URL(string: "HTTPS://example.com/path"))
        guard case .success(.web) = resolver.resolve(.h5(uppercaseScheme)) else {
            return XCTFail("uppercase HTTPS scheme must be accepted")
        }

        for raw in ["http://example.com", "file:///tmp/a", "tel:123", "https:///path", "https://user:pass@example.com"] {
            let url = try XCTUnwrap(URL(string: raw))
            XCTAssertEqual(resolver.resolve(.h5(url)), .failure(.insecureURL), raw)
        }
    }

    func testInvalidTargetIsRejected() {
        XCTAssertEqual(resolver.resolve(.invalid), .failure(.unavailable))
    }

    func testNativeTargetsAreRejectedByProductionRegistry() {
        XCTAssertFalse(ExploreNativeRouteRegistry.production.isEmpty)
        // 未登记的 routeCode 仍默认拒绝
        XCTAssertEqual(resolver.resolve(.native(routeCode: "order.unknown", params: ["orderNo": "O1"])),
                       .failure(.unsupportedNativeRoute))
    }

    func testGlobalNativeRegistryAllowsExploreToJumpToServiceAfterSalesRoute() {
        let route = resolver.resolve(.native(routeCode: "service.aftersales.storeList",
                                             params: ["dealershipCode": "DC001"]))
        XCTAssertEqual(route, .success(.native(AppNativeDestination(
            routeCode: "service.aftersales.storeList",
            params: ["dealershipCode": "DC001"]
        ))))
    }

    func testProductionRegistryResolvesTestDriveAppointmentCreateWithoutParameters() {
        XCTAssertEqual(resolver.resolve(.native(routeCode: "marketing.testdrive.appointment.create", params: [:])),
                       .success(.native(.testDriveAppointmentCreate)))
        // routeCode 大小写 / 首尾空白兼容
        XCTAssertEqual(resolver.resolve(.native(routeCode: "MARKETING.TESTDRIVE.APPOINTMENT.CREATE", params: [:])),
                       .success(.native(.testDriveAppointmentCreate)))
        XCTAssertEqual(resolver.resolve(.native(routeCode: "  Marketing.TestDrive.Appointment.Create  ", params: [:])),
                       .success(.native(.testDriveAppointmentCreate)))
        // allowedParamKeys 为空集合：任何参数键都拒绝
        for params in [["tab": "order"], ["": "x"], ["appointmentNo": "cta_1"], ["orderNo": "O1"]] {
            XCTAssertEqual(resolver.resolve(.native(routeCode: "marketing.testdrive.appointment.create", params: params)),
                           .failure(.invalidNativeParameters), params.description)
        }
        // 已登记但缺参的 routeCode 按参数非法拒绝
        XCTAssertEqual(resolver.resolve(.native(routeCode: "marketing.testdrive.appointment", params: [:])),
                       .failure(.invalidNativeParameters))
        // 未登记 routeCode 拒绝
        XCTAssertEqual(resolver.resolve(.native(routeCode: "marketing.testdrive.appointment.create.v2", params: [:])),
                       .failure(.unsupportedNativeRoute))
        XCTAssertEqual(resolver.resolve(.native(routeCode: "  ", params: [:])),
                       .failure(.unsupportedNativeRoute))
        // 既有 marketing.index 行为不变
        XCTAssertEqual(resolver.resolve(.native(routeCode: "marketing.index", params: [:])),
                       .success(.native(.marketingIndex)))
    }

    func testProductionRegistryResolvesMarketingIndexWithoutParameters() {
        XCTAssertEqual(resolver.resolve(.native(routeCode: "marketing.index", params: [:])),
                       .success(.native(.marketingIndex)))
        // routeCode 大小写不敏感
        XCTAssertEqual(resolver.resolve(.native(routeCode: "MARKETING.INDEX", params: [:])),
                       .success(.native(.marketingIndex)))
        XCTAssertEqual(resolver.resolve(.native(routeCode: "  Marketing.Index  ", params: [:])),
                       .success(.native(.marketingIndex)))
        // allowedParamKeys 为空集合：任何参数都被拒绝
        XCTAssertEqual(resolver.resolve(.native(routeCode: "marketing.index", params: ["tab": "order"])),
                       .failure(.invalidNativeParameters))
        // 未登记 routeCode 拒绝
        XCTAssertEqual(resolver.resolve(.native(routeCode: "marketing.detail", params: [:])),
                       .failure(.unsupportedNativeRoute))
    }

    func testRegisteredNativeRouteValidatesAllowedKeysAndRequiredValues() {
        let registration = ExploreNativeRouteRegistration(routeCode: "order.detail",
                                                         allowedParamKeys: ["orderNo"]) { params in
            guard let orderNo = params["orderNo"], !orderNo.isEmpty else { return nil }
            return .orderDetail(orderNo: orderNo)
        }
        let registry = ExploreNativeRouteRegistry(registrations: [registration])
        let customResolver = ExploreTargetResolver(nativeRegistry: registry)

        XCTAssertEqual(customResolver.resolve(.native(routeCode: "ORDER.DETAIL", params: ["orderNo": "O1"])),
                       .success(.native(.orderDetail(orderNo: "O1"))))
        XCTAssertEqual(customResolver.resolve(.native(routeCode: "order.detail", params: ["vin": "V1"])),
                       .failure(.invalidNativeParameters))
        XCTAssertEqual(customResolver.resolve(.native(routeCode: "order.detail", params: [:])),
                       .failure(.invalidNativeParameters))
        XCTAssertEqual(customResolver.resolve(.native(routeCode: "unknown", params: [:])),
                       .failure(.unsupportedNativeRoute))
    }
}
