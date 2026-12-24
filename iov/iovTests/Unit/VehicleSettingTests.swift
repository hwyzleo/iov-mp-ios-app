//
//  VehicleSettingTests.swift
//  iovTests
//
//  Created by hwyz_leo on 2026/12/24.
//

import XCTest
@testable import iov

/// 车辆设置页车架号/车辆名称读取当前车辆，禁止写死示例值；视觉对齐统一主题与本地化（IOS-APP-DSN-CR-014 / CR-019）。
final class VehicleSettingTests: XCTestCase {

    private static let projectRoot: URL = {
        URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()   // Unit
            .deletingLastPathComponent()   // iovTests
            .deletingLastPathComponent()   // 工程根
    }()

    private static let pagePath = "iov/Module/Vehicle/Page/VehicleSettingPage.swift"

    private func pageSource() throws -> String {
        try String(contentsOf: Self.projectRoot.appendingPathComponent(Self.pagePath), encoding: .utf8)
    }

    private func localizationKeys(_ relativePath: String) throws -> [String: String] {
        let content = try String(contentsOf: Self.projectRoot.appendingPathComponent(relativePath), encoding: .utf8)
        var result: [String: String] = [:]
        for line in content.split(separator: "\n") {
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            guard trimmed.hasPrefix("\""), trimmed.contains("\" = \"") else { continue }
            let parts = trimmed.split(separator: "\"", maxSplits: 3, omittingEmptySubsequences: false)
            guard parts.count >= 4 else { continue }
            var value = String(parts[3])
            if value.hasSuffix(";") { value.removeLast() }
            if value.hasSuffix("\"") { value.removeLast() }
            result[String(parts[1])] = value
        }
        return result
    }

    // MARK: - 数据来源

    func testInfoUsesNormalizedVehicleNameAndVin() {
        let info = VehicleSettingInfo.make(vehicleName: "  开源汽车  ", vin: "  lsvaa123456789012  ")
        XCTAssertEqual(info.vehicleName, "开源汽车")
        XCTAssertEqual(info.vin, "LSVAA123456789012")
    }

    func testInfoTreatsBlankValuesAsMissing() {
        let blank = VehicleSettingInfo.make(vehicleName: "   \n", vin: "  ")
        XCTAssertNil(blank.vehicleName)
        XCTAssertNil(blank.vin)

        let nilInfo = VehicleSettingInfo.make(vehicleName: nil, vin: nil)
        XCTAssertNil(nilInfo.vehicleName)
        XCTAssertNil(nilInfo.vin)
    }

    func testEmptyVinDoesNotFallBackToAnyPlaceholder() {
        let info = VehicleSettingInfo.make(vehicleName: "OpenIOV", vin: "")
        XCTAssertNil(info.vin, "缺失 VIN 必须为 nil，不得伪造示例车架号")
    }

    // MARK: - 源码纪律

    func testPageReadsCurrentVehicleInsteadOfHardcodedValues() throws {
        let source = try pageSource()
        XCTAssertTrue(source.contains("VehicleManager.shared"), "必须订阅 VehicleManager")
        XCTAssertTrue(source.contains("getCurrentVehicle()?.displayName"), "车辆名称必须取当前车辆")
        XCTAssertTrue(source.contains("getCurrentVin()"), "车架号必须取当前车辆")
        XCTAssertTrue(source.contains("VehicleSettingInfo.make("), "展示值必须经归一化入口")

        for banned in ["VIN00000000000000", "开源汽车", "\"车辆名称\"", "\"车架号\"",
                       "\"实名认证\"", "\"车辆软件版本\"", "\"紧急联系人\""] {
            XCTAssertFalse(source.contains(banned), "车辆设置页不得写死示例值/中文字面量：\(banned)")
        }
    }

    func testPageHasNoDebugClearBackdoor() throws {
        let source = try pageSource()
        XCTAssertFalse(source.contains("clearCount"), "移除隐藏清库手势")
        XCTAssertFalse(source.contains("VehicleManager.shared.clear()"), "页面不得清除本地车辆数据")
    }

    func testPageUsesUnifiedThemeAndLocalization() throws {
        let source = try pageSource()
        XCTAssertTrue(source.contains("TopBackTitleBar(titleLocal: L10n.vehicle_setting_title)"),
                      "标题栏须与其他二级页一致")
        XCTAssertTrue(source.contains("AppTheme.colors.background"), "须使用统一背景 token")
        XCTAssertTrue(source.contains(".appCardStyle()"), "内容须落在统一一级容器卡片内")
        XCTAssertTrue(source.contains("AppTheme.colors.textPrimary"), "文字须使用主题文字阶梯")
        XCTAssertTrue(source.contains("AppTheme.colors.textSecondary"))
        XCTAssertTrue(source.contains("AppIcon(systemName:"), "图标须走 AppIcon 统一出口")
        XCTAssertFalse(source.contains("Color(hex:"), "页面不得写死色值")
        XCTAssertFalse(source.contains("cornerRadius("), "页面不得写死圆角")
        XCTAssertFalse(source.contains("Image(systemName:"), "图标须经 AppIcon")
        XCTAssertTrue(source.contains("CommunityToastView"), "复制 VIN 后复用统一轻提示")
    }

    // MARK: - 本地化

    func testLocalizationKeysExistInBothLanguages() throws {
        let zh = try localizationKeys("zh-Hans.lproj/Localizable.strings")
        let en = try localizationKeys("en.lproj/Localizable.strings")
        let required = [
            "vehicle_setting_title",
            "vehicle_setting_info_title",
            "vehicle_setting_name",
            "vehicle_setting_vin",
            "vehicle_setting_real_name",
            "vehicle_setting_software_version",
            "vehicle_setting_emergency_contact",
            "vehicle_setting_set",
            "vehicle_setting_unavailable",
            "vehicle_setting_copy_vin",
            "vehicle_setting_vin_copied"
        ]
        for key in required {
            XCTAssertFalse((zh[key] ?? "").isEmpty, "zh-Hans 缺失或为空: \(key)")
            XCTAssertFalse((en[key] ?? "").isEmpty, "en 缺失或为空: \(key)")
        }
        XCTAssertEqual(Set(zh.keys), Set(en.keys), "中英 key 集合必须一致")
    }
}
