//
//  MarketingIndexCardModeTests.swift
//  iovTests
//
//  Created by bugfix on 2026/12/10.
//

import XCTest
@testable import iov

/// 购车首页卡片语义（心愿单 vs 订单/已交付车辆）与心愿单取数 id 的回归。
///
/// 缺陷背景：`MarketingIndexPage.Order` 曾用 `currentVehicleType == .ORDER ? 订单 : 心愿单` 二分，
/// 导致 `.ACTIVATED`（650/900 已交付/已完成）被判成心愿单 —— 标题显示「我的心愿单」，
/// 点卡片/点「立即订购」用当前选中车辆（订单号）请求 `/wishlist/{id}`，
/// 服务端返回 201011「心愿单不存在」，页面只显示「请求异常」。
final class MarketingIndexCardModeTests: XCTestCase {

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

    // MARK: - 卡片语义

    func testWishlistTypeResolvesToWishlistMode() {
        XCTAssertEqual(MarketingIndexCardMode.resolve(.WISHLIST), .wishlist)
        XCTAssertTrue(MarketingIndexCardMode.resolve(.WISHLIST).isWishlist)
    }

    func testOrderAndActivatedVehiclesResolveToOrderMode() {
        // 关键回归：已交付/已完成车辆不得再被当成心愿单
        XCTAssertEqual(MarketingIndexCardMode.resolve(.ACTIVATED), .order)
        XCTAssertEqual(MarketingIndexCardMode.resolve(.ORDER), .order)
        XCTAssertFalse(MarketingIndexCardMode.resolve(.ACTIVATED).isWishlist)
        XCTAssertFalse(MarketingIndexCardMode.resolve(.ORDER).isWishlist)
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

    // MARK: - 源码纪律（防止回退到旧二分与旧取数方式）

    func testCardBranchesUseCardModeNotOrderEqualityHack() throws {
        let page = try source("iov/Module/Marketing/Page/MarketingIndexPage_Order.swift")
        XCTAssertTrue(page.contains("MarketingIndexCardMode.resolve(currentVehicleType)"),
                      "卡片语义必须来自 MarketingIndexCardMode")
        XCTAssertFalse(page.contains("currentVehicleType == .ORDER"),
                       "不得再用「== .ORDER」二分兜底（.ACTIVATED 会被误判成心愿单）")
        XCTAssertTrue(page.contains("buy_new_vehicle"), "订单/车辆态必须提供「订购新车」入口")
        XCTAssertTrue(page.contains("onTapBuyNewVehicle()"), "「订购新车」必须回到购车页面")
    }

    func testWishlistActionsDoNotUseGlobalCurrentVehicleId() throws {
        let intent = try source("iov/Module/Marketing/Intent/MarketingIndexIntent.swift")
        XCTAssertFalse(intent.contains("getWishlist(wishlistId: VehicleManager.shared.getCurrentVehicleId()"),
                       "不得用全局当前车辆 id 请求心愿单（会拿订单号去查心愿单）")
        XCTAssertTrue(intent.contains("displayedWishlistId()"), "心愿单请求必须走展示车辆的 id 校验")
        XCTAssertTrue(intent.contains("fallbackToBuyPage("),
                      "心愿单不可用时必须落到购车页面（不允许停在通用错误页）")
    }

    func testOrderDetailWishlistLookupPrefersRouteId() throws {
        let intent = try source("iov/Module/Marketing/Intent/VehicleOrderDetailIntent.swift")
        XCTAssertTrue(intent.contains("MarketingWishlistLookup.id(routeOrderNo: orderNo"),
                      "心愿单详情必须优先使用路由传入的 id")
        XCTAssertTrue(intent.contains("wishlist_unavailable"),
                      "心愿单不存在时必须给出可读提示（透出服务端语义）")
    }

    func testLocalizationKeysExistInBothLanguages() throws {
        let zh = try source("zh-Hans.lproj/Localizable.strings")
        let en = try source("en.lproj/Localizable.strings")
        for key in ["buy_new_vehicle", "wishlist_unavailable", "order_now", "my_wishlist"] {
            XCTAssertTrue(zh.contains("\"\(key)\""), "zh-Hans 缺少 \(key)")
            XCTAssertTrue(en.contains("\"\(key)\""), "en 缺少 \(key)")
        }
    }
}
