//
//  CommunityLocationPickerTests.swift
//  iovTests
//
//  Created by CR IOS-APP-DSN-CR-039 on 2026/12/23.
//

import XCTest
import CoreLocation
@testable import iov

/// §47.5 / §47.7 / §47.8 / §47.9：选点回传映射、权限分类、展示与跳转接入、资源与文案纪律。
final class CommunityLocationPickerTests: XCTestCase {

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

    // MARK: - 选点回传映射

    func testMakeLocationFromPickerProducesEmptyPoiIdAndGCJ02() throws {
        let location = try XCTUnwrap(CommunityLocationPickerSupport.makeLocation(
            name: "  星巴克  ",
            address: "  北京市朝阳区建国路 88 号  ",
            latitude: 39.9087,
            longitude: 116.3975
        ))
        XCTAssertEqual(location.poiId, "", "MapKit 无原生 poiId，提交空串")
        XCTAssertEqual(location.name, "星巴克")
        XCTAssertEqual(location.address, "北京市朝阳区建国路 88 号")
        XCTAssertEqual(location.longitude ?? 0, 116.3975, accuracy: 0.000001)
        XCTAssertEqual(location.latitude ?? 0, 39.9087, accuracy: 0.000001)
        XCTAssertEqual(location.coordType, "GCJ-02")
        XCTAssertEqual(CommunityPostLocation.appleMapsCoordType, "GCJ-02")
    }

    func testMakeLocationRejectsEmptyNameAndAddressOrInvalidCoordinate() {
        XCTAssertNil(CommunityLocationPickerSupport.makeLocation(name: "  ", address: "\n",
                                                                 latitude: 39.9, longitude: 116.4))
        XCTAssertNil(CommunityLocationPickerSupport.makeLocation(name: "地点", address: "地址",
                                                                 latitude: 95, longitude: 116.4))
        XCTAssertNil(CommunityLocationPickerSupport.makeLocation(name: "地点", address: "地址",
                                                                 latitude: 39.9, longitude: 181))
        XCTAssertNil(CommunityLocationPickerSupport.makeLocation(name: "地点", address: "地址",
                                                                 latitude: .nan, longitude: 116.4))
    }

    func testMakeSearchResultFallsBackToAddressWhenNameMissing() throws {
        let result = try XCTUnwrap(CommunityLocationPickerSupport.makeSearchResult(name: "",
                                                                                  address: "只有地址",
                                                                                  latitude: 39.9,
                                                                                  longitude: 116.4))
        XCTAssertEqual(result.name, "")
        XCTAssertEqual(result.address, "只有地址")
        XCTAssertNil(CommunityLocationPickerSupport.makeSearchResult(name: "", address: "",
                                                                     latitude: 39.9, longitude: 116.4))
    }

    func testComposedAddressJoinsChinesePartsAndDeduplicates() {
        let address = CommunityLocationPickerSupport.composedAddress(parts: [
            "北京市", "北京市", "朝阳区", "建国路", nil, "  ", "88号"
        ])
        XCTAssertEqual(address, "北京市朝阳区建国路88号")
    }

    func testComposedAddressJoinsNonChinesePartsWithComma() {
        let address = CommunityLocationPickerSupport.composedAddress(parts: ["San Francisco", "CA", "Market St"])
        XCTAssertEqual(address, "San Francisco, CA, Market St")
        XCTAssertEqual(CommunityLocationPickerSupport.composedAddress(parts: [nil, " ", ""]), "")
    }

    // MARK: - 定位权限分类（未授权不崩溃）

    func testPermissionClassificationAndMessages() {
        XCTAssertEqual(CommunityLocationPermission.from(.notDetermined), .notDetermined)
        XCTAssertNil(CommunityLocationPermission.notDetermined.messageKey)

        XCTAssertEqual(CommunityLocationPermission.from(.authorizedWhenInUse), .authorized)
        XCTAssertEqual(CommunityLocationPermission.from(.authorizedAlways), .authorized)
        XCTAssertNil(CommunityLocationPermission.authorized.messageKey)

        XCTAssertEqual(CommunityLocationPermission.from(.denied), .denied)
        XCTAssertEqual(CommunityLocationPermission.denied.messageKey, "community_location_permission_denied")
        XCTAssertEqual(CommunityLocationPermission.from(.restricted), .restricted)
        XCTAssertEqual(CommunityLocationPermission.restricted.messageKey, "community_location_permission_denied")
        XCTAssertEqual(CommunityLocationPermission.unavailable.messageKey, "community_location_unavailable")
    }

    func testAutoLocateDecisionMatrix() {
        // 已有初始选中位置（编辑预填）不自动定位
        XCTAssertEqual(CommunityLocationPickerSupport.autoLocateAction(locationServicesEnabled: true,
                                                                      permission: .authorized,
                                                                      hasSelection: true), .none)
        // 未决定权限：自动请求一次
        XCTAssertEqual(CommunityLocationPickerSupport.autoLocateAction(locationServicesEnabled: true,
                                                                      permission: .notDetermined,
                                                                      hasSelection: false), .requestAuthorization)
        // 已授权：直接定位并居中手机附近位置
        XCTAssertEqual(CommunityLocationPickerSupport.autoLocateAction(locationServicesEnabled: true,
                                                                      permission: .authorized,
                                                                      hasSelection: false), .startLocating)
        // 拒绝 / 受限：仅提示，不崩溃，仍可搜索 / 拖图
        XCTAssertEqual(CommunityLocationPickerSupport.autoLocateAction(locationServicesEnabled: true,
                                                                      permission: .denied,
                                                                      hasSelection: false),
                       .showHint("community_location_permission_denied"))
        XCTAssertEqual(CommunityLocationPickerSupport.autoLocateAction(locationServicesEnabled: true,
                                                                      permission: .restricted,
                                                                      hasSelection: false),
                       .showHint("community_location_permission_denied"))
        // 定位服务不可用
        XCTAssertEqual(CommunityLocationPickerSupport.autoLocateAction(locationServicesEnabled: false,
                                                                      permission: .authorized,
                                                                      hasSelection: false),
                       .showHint("community_location_unavailable"))
    }

    // MARK: - 展示与地图跳转

    func testDetailHeaderCardAndSummaryRowHostLocationRow() throws {
        let header = try source("iov/Module/Community/Sub/Post/View/CommunityPostDetailHeader.swift")
        XCTAssertTrue(header.contains("CommunityPostLocationRow(location:"))
        XCTAssertTrue(header.contains("!location.normalized.name.isEmpty"), "无地点名称不渲染")

        let card = try source("iov/Module/Community/Page/CommunityPage_Community.swift")
        XCTAssertTrue(card.contains("CommunityPostLocationRow(location:"))

        let summary = try source("iov/Component/Community/CommunityPostSummaryRow.swift")
        XCTAssertTrue(summary.contains("CommunityPostLocationRow(location:"))
    }

    func testLocationRowOpensSystemMapsByCoordinate() throws {
        let row = try source("iov/Component/Community/CommunityPostLocationRow.swift")
        XCTAssertTrue(row.contains("CommunityPostLocationMapTarget(location:"))
        XCTAssertTrue(row.contains("MKPlacemark(coordinate:"))
        XCTAssertTrue(row.contains("MKMapItem(placemark:"))
        XCTAssertTrue(row.contains("openInMaps(launchOptions:"))
        XCTAssertTrue(row.contains("!value.name.isEmpty"), "无地点名称不渲染")
        XCTAssertTrue(row.contains("Text(value.name)"), "只展示地点名称")
        XCTAssertFalse(row.contains("value.address"), "不展示具体地址")
    }

    // MARK: - 选点页与 Compose 接线（源码级）

    func testPickerUsesNativeMapKitWithoutThirdPartySDK() throws {
        let picker = try source("iov/Module/Community/Sub/Compose/View/CommunityLocationPickerView.swift")
        XCTAssertTrue(picker.contains("MKLocalSearch"))
        XCTAssertTrue(picker.contains("MKMapView"))
        XCTAssertTrue(picker.contains("CLGeocoder"))
        XCTAssertTrue(picker.contains("CLLocationManager"))
        XCTAssertTrue(picker.contains("requestWhenInUseAuthorization"))
        XCTAssertTrue(picker.contains("community_location_geocode_failed"))
        XCTAssertTrue(picker.contains("autoLocateIfNeeded"), "进入选点页必须自动定位附近位置")
        XCTAssertFalse(picker.contains("AMap"), "不得引入高德 SDK")
        XCTAssertFalse(picker.contains("BMK"), "不得引入百度 SDK")
        XCTAssertFalse(picker.contains("APIKey"), "不得内置地图 SDK Key")

        let support = try source("iov/Module/Community/Sub/Compose/View/CommunityLocationPickerSupport.swift")
        XCTAssertTrue(support.contains("CommunityPostLocation.appleMapsCoordType"))
        XCTAssertTrue(support.contains("community_location_permission_denied"))
        XCTAssertTrue(support.contains("community_location_unavailable"))
    }

    func testComposeViewWiresLocationPickerAndIntentActions() throws {
        let compose = try source("iov/Module/Community/Sub/Compose/View/CommunityComposeView.swift")
        XCTAssertTrue(compose.contains("CommunityLocationPickerView(initialLocation:"))
        XCTAssertTrue(compose.contains("intent.onSelectLocation(location)"))
        XCTAssertTrue(compose.contains("intent.onClearLocation()"))
        XCTAssertTrue(compose.contains("state.mode.allowsLocation"))
        // 版式顺序：正文 → 图片 → 位置（位置在图片下面）
        let imageRange = try XCTUnwrap(compose.range(of: "if state.mode.allowsImages"))
        let locationRange = try XCTUnwrap(compose.range(of: "if state.mode.allowsLocation"))
        XCTAssertTrue(imageRange.lowerBound < locationRange.lowerBound, "位置应放在图片下面")

        let types = try source("iov/Domain/Community/CommunityComposeViewState.swift")
        XCTAssertTrue(types.contains("var allowsLocation: Bool"), "转发不适用地点")
    }

    // MARK: - 文案与权限说明

    func testLocationStringsAndL10nKeysExist() throws {
        let keys = [
            "community_location_section_title",
            "community_location_add",
            "community_location_clear",
            "community_location_title",
            "community_location_search_placeholder",
            "community_location_search",
            "community_location_current",
            "community_location_confirm",
            "community_location_loading",
            "community_location_empty",
            "community_location_search_empty",
            "community_location_search_failed",
            "community_location_permission_denied",
            "community_location_unavailable",
            "community_location_geocode_failed",
            "community_location_open_map"
        ]
        let zh = try source("zh-Hans.lproj/Localizable.strings")
        let en = try source("en.lproj/Localizable.strings")
        let l10n = try source("iov/Theme/L10n.swift")
        for key in keys {
            XCTAssertTrue(zh.contains("\"\(key)\""), "zh-Hans 缺失 \(key)")
            XCTAssertTrue(en.contains("\"\(key)\""), "en 缺失 \(key)")
            XCTAssertTrue(l10n.contains("LocalizedStringKey(\"\(key)\")"), "L10n 缺失 \(key)")
        }
    }

    func testLocationUsageDescriptionCoversPostLocation() throws {
        let zhPlistStrings = try source("zh-Hans.lproj/InfoPlist.strings")
        let enPlistStrings = try source("en.lproj/InfoPlist.strings")
        let infoPlist = try source("iov/Info.plist")
        XCTAssertTrue(zhPlistStrings.contains("发帖位置"))
        XCTAssertTrue(infoPlist.contains("发帖位置"))
        XCTAssertTrue(enPlistStrings.contains("post"))
    }
}
