//
//  VehicleSwitcherTests.swift
//  iovTests
//
//  Created by hwyz_leo on 2026/12/24.
//

import XCTest
@testable import iov

/// 爱车页顶栏车辆切换：展示当前车型、列出名下车辆、点击切换当前车辆。
final class VehicleSwitcherTests: XCTestCase {

    private static let projectRoot: URL = {
        URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()   // Unit
            .deletingLastPathComponent()   // iovTests
            .deletingLastPathComponent()   // 工程根
    }()

    private func source(_ relativePath: String) throws -> String {
        try String(contentsOf: Self.projectRoot.appendingPathComponent(relativePath), encoding: .utf8)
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

    // MARK: - 条目展示值

    func testSwitcherItemUsesNicknameThenVinFallback() {
        let po = VehiclePo()
        po.id = "V-1"
        po.type = .ACTIVATED
        po.displayName = "  寒川03  "
        po.vin = "  lsvaa123456789012  "

        let withNickname = VehicleSwitcherItem.make(vehicle: po, nickname: "  小白  ")
        XCTAssertEqual(withNickname.id, "V-1")
        XCTAssertEqual(withNickname.primaryTitle, "小白")
        XCTAssertEqual(withNickname.modelName, "寒川03")
        XCTAssertEqual(withNickname.vin, "LSVAA123456789012")

        let noNickname = VehicleSwitcherItem.make(vehicle: po, nickname: nil)
        XCTAssertEqual(noNickname.primaryTitle, "LSVAA123456789012", "未设置昵称时显示车架号")
        XCTAssertNil(noNickname.nickname)
    }

    func testSwitcherItemTreatsBlankNameAndInvalidVinAsMissing() {
        let po = VehiclePo()
        po.id = "V-2"
        po.type = .ACTIVATED
        po.displayName = "   \n"
        po.vin = "  "

        let item = VehicleSwitcherItem.make(vehicle: po, nickname: "   ")
        XCTAssertNil(item.modelName)
        XCTAssertNil(item.vin)
        XCTAssertNil(item.nickname)
        XCTAssertNil(item.primaryTitle)
    }

    // MARK: - 顶栏与弹层

    func testTopBarShowsNicknameOrDefaultAndIsSelector() throws {
        let source = try source("iov/Module/Vehicle/Page/VehiclePage_TopBar.swift")
        XCTAssertFalse(source.contains("\"开源汽车\""), "顶栏不得写死品牌名")
        XCTAssertTrue(source.contains("nicknameStore.nickname(for:"), "标题必须优先取当前车辆昵称")
        XCTAssertTrue(source.contains("primaryTitle"), "昵称未设置时必须回退车架号")
        XCTAssertTrue(source.contains("VehicleNicknameStore.shared"))
        XCTAssertTrue(source.contains("nicknameStore.refresh()"))
        XCTAssertTrue(source.contains("Button {"), "左侧标题必须是选择入口")
        XCTAssertTrue(source.contains("showVehiclePicker = true"))
        XCTAssertTrue(source.contains("VehiclePickerSheet("))
        XCTAssertTrue(source.contains(".sheet(isPresented: $showVehiclePicker)"), "点击后弹出车辆列表")
        XCTAssertTrue(source.contains("@ObservedObject private var vehicleManager = VehicleManager.shared"),
                      "标题需随车辆切换订阅刷新")
    }

    func testSwitcherSheetListsAllVehiclesAndHighlightsCurrent() throws {
        let source = try source("iov/Module/Vehicle/Page/VehiclePage_TopBar.swift")
        XCTAssertTrue(source.contains("ForEach(items)"), "必须列出名下车辆")
        XCTAssertTrue(source.contains("item.id == currentVehicleId"), "必须标识当前选中车辆")
        XCTAssertTrue(source.contains("checkmark.circle.fill"), "当前车辆显示选中态")
        XCTAssertTrue(source.contains("setCurrentVehicleId(id: id)"), "点击条目切换当前车辆")
        XCTAssertTrue(source.contains("onSelect(item.id)"))
        XCTAssertTrue(source.contains("dismiss()"), "选择后关闭弹层")
    }

    func testOnlyActivatedVehiclesAreSwitchable() throws {
        let source = try source("iov/Utils/VehicleManager.swift")
        XCTAssertTrue(source.contains("func getActivatedVehicles() -> [VehiclePo]"))
        XCTAssertTrue(source.contains(".filter { $0.type == .ACTIVATED }"),
                      "仅已交付/已完成车辆可切换，订单/心愿单不进车控页切换")
        XCTAssertTrue(source.contains(".sorted { $0.id < $1.id }"), "列表顺序需稳定")
    }

    func testSwitcherUsesUnifiedThemeAndLocalization() throws {
        let source = try source("iov/Module/Vehicle/Page/VehiclePage_TopBar.swift")
        XCTAssertTrue(source.contains("L10n.vehicle_switcher_title"))
        XCTAssertTrue(source.contains("L10n.vehicle_switcher_close"))
        XCTAssertTrue(source.contains("AppTheme.colors.background"))
        XCTAssertTrue(source.contains("AppTheme.colors.surface2"))
        XCTAssertTrue(source.contains("AppTheme.colors.brand"))
        XCTAssertTrue(source.contains("AppIcon(systemName:"))
        XCTAssertTrue(source.contains("AppTheme.layout.radiusCard"))
        XCTAssertFalse(source.contains("Color(hex:"), "不得写死色值")
        for literal in ["cornerRadius: 8", "cornerRadius: 16", "cornerRadius: 24"] {
            XCTAssertFalse(source.contains(literal), "不得写死圆角：\(literal)")
        }
    }

    func testSwitcherLocalizationKeysExistInBothLanguages() throws {
        let zh = try localizationKeys("zh-Hans.lproj/Localizable.strings")
        let en = try localizationKeys("en.lproj/Localizable.strings")
        let required = ["vehicle_switcher_title", "vehicle_switcher_close", "vehicle_unnamed"]
        for key in required {
            XCTAssertFalse((zh[key] ?? "").isEmpty, "zh-Hans 缺失或为空: \(key)")
            XCTAssertFalse((en[key] ?? "").isEmpty, "en 缺失或为空: \(key)")
        }
        XCTAssertEqual(Set(zh.keys), Set(en.keys), "中英 key 集合必须一致")
    }
}
