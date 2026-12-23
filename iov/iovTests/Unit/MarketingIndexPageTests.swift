//
//  MarketingIndexPageTests.swift
//  iovTests
//
//  Created by CR IOS-APP-DSN-CR-038 on 2026/12/23.
//

import XCTest
@testable import iov

/// 购车首页职责收敛（IOS-APP-DSN-CR-038）与心愿单取数 id 的回归。
///
/// 缺陷背景：购车首页 `MarketingIndexPage` 曾按 `hasOrder` 在「订单/心愿单卡片」与「车型展示」间切换，
/// 导致探索推荐「订购新车」（`marketing.index`）落到订单卡片。本 CR 收敛为：购车首页只做「购车」。
final class MarketingIndexPageTests: XCTestCase {

    private static let projectRoot: URL = {
        URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()   // Unit
            .deletingLastPathComponent()   // iovTests
            .deletingLastPathComponent()   // 工程根
    }()

    private func source(_ relativePath: String) throws -> String {
        let url = Self.projectRoot.appendingPathComponent(relativePath)
        return try String(contentsOf: url, encoding: .utf8)
    }

    // MARK: - 心愿单取数 id

    func testRouteOrderNoTakesPrecedence() {
        XCTAssertEqual(MarketingWishlistLookup.id(routeOrderNo: "WL123", currentVehicleId: "VSO2611180001"), "WL123")
    }

    func testBlankRouteFallsBackToCurrentVehicle() {
        XCTAssertEqual(MarketingWishlistLookup.id(routeOrderNo: "", currentVehicleId: "WL123"), "WL123")
        XCTAssertEqual(MarketingWishlistLookup.id(routeOrderNo: "   ", currentVehicleId: " WL123 "), "WL123")
        XCTAssertEqual(MarketingWishlistLookup.id(routeOrderNo: "\n", currentVehicleId: "WL123"), "WL123")
    }

    func testMissingIdsProduceNoRequest() {
        XCTAssertNil(MarketingWishlistLookup.id(routeOrderNo: "", currentVehicleId: nil))
        XCTAssertNil(MarketingWishlistLookup.id(routeOrderNo: "  ", currentVehicleId: "  "))
        XCTAssertNil(MarketingWishlistLookup.id(routeOrderNo: "", currentVehicleId: ""))
    }

    // MARK: - 购车首页职责收敛（源码纪律）

    func testContentAlwaysRendersNoOrder() throws {
        let page = try source("iov/Module/Marketing/Page/MarketingIndexPage.swift")
        XCTAssertTrue(page.contains("MarketingIndexPage.NoOrder(container: container)"),
                      "购车首页必须恒渲染车型展示页")
        XCTAssertFalse(page.contains("hasOrder"), "购车首页不得再按 hasOrder 切换订单卡片")
    }

    func testIntentFallsThroughToBuyPage() throws {
        let intent = try source("iov/Module/Marketing/Intent/MarketingIndexIntent.swift")
        XCTAssertTrue(intent.contains("fetchSaleModelList()"), "购车首页必须落到车型列表")
        XCTAssertFalse(intent.contains("displayMyVehicle"), "购车首页不得再渲染订单/车辆卡片")
        XCTAssertFalse(intent.contains("onTapBuyNewVehicle"), "「订购新车」卡片动作已移除")
        XCTAssertFalse(intent.contains("onTapOrderDetail"), "订单卡片动作已移除")
    }

    func testWishlistEntryExists() throws {
        let page = try source("iov/Module/Marketing/Page/MarketingIndexPage_NoOrder.swift")
        XCTAssertTrue(page.contains("hasWishlist()"), "购车首页必须提供「我的心愿单」入口显隐")
        XCTAssertTrue(page.contains("onTapWishlist()"), "「我的心愿单」入口必须接 Intent")
    }

    // MARK: - 本地化

    func testLocalizationKeysExistInBothLanguages() throws {
        let zh = try source("zh-Hans.lproj/Localizable.strings")
        let en = try source("en.lproj/Localizable.strings")
        for key in ["wishlist_unavailable", "order_now", "my_wishlist", "vehicle_order_empty", "vehicle_order_error"] {
            XCTAssertTrue(zh.contains("\"\(key)\""), "zh-Hans 缺少 \(key)")
            XCTAssertTrue(en.contains("\"\(key)\""), "en 缺少 \(key)")
        }
    }
}
