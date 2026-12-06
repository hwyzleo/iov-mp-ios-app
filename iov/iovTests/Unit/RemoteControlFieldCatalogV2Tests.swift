//
//  RemoteControlFieldCatalogV2Tests.swift
//  iovTests
//
//  Created by CR IOS-APP-DSN-CR-016 on 2026/12/2.
//
//  爱车页车况字段扩展与去本地假数据（TC-016-1～6）：
//  - 29 个 P0 字段（IOV-TSP-DSN-CR-026）标题与格式化
//  - 位置未授权原因码、数值 0 有效
//  - 源码级反证：不得再出现 mock 车辆数据 / 旧车辆信息接口
//

import XCTest
@testable import iov

final class RemoteControlFieldCatalogV2Tests: XCTestCase {

    private static let projectRoot: URL = {
        URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
    }()

    private static let appRoot = projectRoot.appendingPathComponent("iov")

    private let now = Date(timeIntervalSince1970: 1_785_000_000) // 早于 fixture expiresAt

    // MARK: - 工具

    private func source(_ relativePath: String) throws -> String {
        return try String(contentsOf: Self.appRoot.appendingPathComponent(relativePath), encoding: .utf8)
    }

    private func codeOnly(_ text: String) -> String {
        return text
            .split(separator: "\n", omittingEmptySubsequences: false)
            .filter { line in
                let trimmed = line.trimmingCharacters(in: .whitespaces)
                return !trimmed.hasPrefix("//") && !trimmed.hasPrefix("/*") && !trimmed.hasPrefix("*")
            }
            .joined(separator: "\n")
    }

    private func makeField(_ code: String,
                           value: Any,
                           valueType: String,
                           unit: String?,
                           quality: String = "VALID",
                           reasonCode: String? = nil) throws -> SnapshotFieldViewState? {
        let payload = RemoteControlFixtures.field(code: code,
                                                 value: value,
                                                 valueType: valueType,
                                                 unit: unit,
                                                 quality: quality,
                                                 collectedAt: "2026-12-02T09:00:00Z",
                                                 reasonCode: reasonCode)
        let field = try RemoteControlFixtures.decode(VehicleSnapshotFieldDTO.self, payload)
        return SnapshotFieldPresenter.make(field: field,
                                           capability: RemoteControlCapabilityFallback.capability,
                                           now: now)
    }

    private func text(_ display: FieldValueDisplay?) -> String? {
        guard case let .text(value)? = display else { return nil }
        return value
    }

    private func key(_ display: FieldValueDisplay?) -> String? {
        guard case let .localizedKey(value)? = display else { return nil }
        return value
    }

    // MARK: - TC-016-1 目录与标题

    func testCatalogCoversAll29P0Fields() {
        let expected: Set<String> = [
            "LOCK_STATE",
            "WINDOW_FRONT_LEFT_POSITION", "WINDOW_FRONT_RIGHT_POSITION",
            "WINDOW_REAR_LEFT_POSITION", "WINDOW_REAR_RIGHT_POSITION",
            "BATTERY_SOC", "FUEL_LEVEL_PERCENT", "TOTAL_RANGE", "EV_RANGE",
            "DOOR_FRONT_LEFT_LOCK_STATE", "DOOR_FRONT_RIGHT_LOCK_STATE",
            "DOOR_REAR_LEFT_LOCK_STATE", "DOOR_REAR_RIGHT_LOCK_STATE",
            "DRIVING_STATE", "GEAR_STATE", "POWER_MODE", "CHARGING_STATE",
            "ODOMETER", "CHARGE_PORT_DOOR_STATE", "FUEL_DOOR_STATE",
            "TIRE_PRESSURE_FRONT_LEFT", "TIRE_PRESSURE_FRONT_RIGHT",
            "TIRE_PRESSURE_REAR_LEFT", "TIRE_PRESSURE_REAR_RIGHT",
            "LOCATION_LATITUDE", "LOCATION_LONGITUDE", "LOCATION_ALTITUDE",
            "VEHICLE_HEADING", "VEHICLE_SPEED"
        ]
        XCTAssertEqual(RemoteControlFieldCatalog.all, expected)
        XCTAssertEqual(RemoteControlFieldCatalog.all.count, 29)

        // P2 三项不得进入本地目录
        for p2 in ["CLIMATE_STATE", "CLIMATE_TARGET_TEMP", "CLIMATE_CABIN_TEMP"] {
            XCTAssertFalse(RemoteControlFieldCatalog.all.contains(p2), p2)
        }
    }

    func testEveryP0FieldHasTitle() {
        for code in RemoteControlFieldCatalog.all {
            XCTAssertNotNil(SnapshotFieldPresenter.titleKey(for: code), "缺少标题映射：\(code)")
        }
    }

    // MARK: - TC-016-2 数值格式化

    func testEnergyAndMileageFormatting() throws {
        XCTAssertEqual(text(try makeField("BATTERY_SOC", value: 98, valueType: "INT", unit: "PERCENT")?.valueDisplay), "98%")
        XCTAssertEqual(text(try makeField("FUEL_LEVEL_PERCENT", value: 80, valueType: "INT", unit: "PERCENT")?.valueDisplay), "80%")
        XCTAssertEqual(text(try makeField("TOTAL_RANGE", value: 874.0, valueType: "DECIMAL", unit: "KILOMETER")?.valueDisplay), "874.0 km")
        XCTAssertEqual(text(try makeField("EV_RANGE", value: 566.0, valueType: "DECIMAL", unit: "KILOMETER")?.valueDisplay), "566.0 km")
        XCTAssertEqual(text(try makeField("ODOMETER", value: 12345.6, valueType: "DECIMAL", unit: "KILOMETER")?.valueDisplay), "12345.6 km")
        XCTAssertEqual(text(try makeField("VEHICLE_SPEED", value: 12.3, valueType: "DECIMAL", unit: "KILOMETER_PER_HOUR")?.valueDisplay), "12.3 km/h")
    }

    func testTireAndLocationFormatting() throws {
        XCTAssertEqual(text(try makeField("TIRE_PRESSURE_FRONT_LEFT", value: 230, valueType: "INT", unit: "KPA")?.valueDisplay), "230 kPa")
        XCTAssertEqual(text(try makeField("TIRE_PRESSURE_REAR_RIGHT", value: 0, valueType: "INT", unit: "KPA")?.valueDisplay), "0 kPa")
        XCTAssertEqual(text(try makeField("LOCATION_LATITUDE", value: 31.230416, valueType: "DECIMAL", unit: "DEGREE")?.valueDisplay), "31.230416°")
        XCTAssertEqual(text(try makeField("LOCATION_LONGITUDE", value: -121.473701, valueType: "DECIMAL", unit: "DEGREE")?.valueDisplay), "-121.473701°")
        XCTAssertEqual(text(try makeField("LOCATION_ALTITUDE", value: -5.2, valueType: "DECIMAL", unit: "METER")?.valueDisplay), "-5.2 m")
        XCTAssertEqual(text(try makeField("VEHICLE_HEADING", value: 359.9, valueType: "DECIMAL", unit: "DEGREE")?.valueDisplay), "359.9°")
    }

    func testNumericValueExposedForLayout() throws {
        let field = try makeField("TOTAL_RANGE", value: 874.0, valueType: "DECIMAL", unit: "KILOMETER")
        XCTAssertEqual(field?.numericValue, 874.0)
        let soc = try makeField("BATTERY_SOC", value: 0, valueType: "INT", unit: "PERCENT")
        XCTAssertEqual(soc?.numericValue, 0, "数值 0 是有效值，不得当作未知")
        XCTAssertEqual(text(soc?.valueDisplay), "0%")
    }

    func testOutOfRangeValuesAreUnknown() throws {
        XCTAssertNil(SnapshotFieldPresenter.format(field: try RemoteControlFixtures.decode(
            VehicleSnapshotFieldDTO.self,
            RemoteControlFixtures.field(code: "BATTERY_SOC", value: 120, valueType: "INT",
                                        unit: "PERCENT", quality: "VALID",
                                        collectedAt: "2026-12-02T09:00:00Z"))))
        XCTAssertNil(SnapshotFieldPresenter.format(field: try RemoteControlFixtures.decode(
            VehicleSnapshotFieldDTO.self,
            RemoteControlFixtures.field(code: "VEHICLE_HEADING", value: 360.0, valueType: "DECIMAL",
                                        unit: "DEGREE", quality: "VALID",
                                        collectedAt: "2026-12-02T09:00:00Z"))))
    }

    // MARK: - TC-016-3 枚举

    func testEnumFormatting() throws {
        XCTAssertEqual(key(try makeField("DOOR_FRONT_LEFT_LOCK_STATE", value: "LOCKED", valueType: "ENUM", unit: nil)?.valueDisplay),
                       SnapshotFieldPresenter.valueLockedKey)
        XCTAssertEqual(key(try makeField("DOOR_FRONT_LEFT_LOCK_STATE", value: "UNLOCKED", valueType: "ENUM", unit: nil)?.valueDisplay),
                       SnapshotFieldPresenter.valueUnlockedKey)
        XCTAssertEqual(key(try makeField("DRIVING_STATE", value: "STATIONARY", valueType: "ENUM", unit: nil)?.valueDisplay),
                       "remote_enum_driving_stationary")
        XCTAssertEqual(key(try makeField("DRIVING_STATE", value: "DRIVING", valueType: "ENUM", unit: nil)?.valueDisplay),
                       "remote_enum_driving_driving")
        for gear in ["P", "R", "N", "D", "S"] {
            XCTAssertEqual(text(try makeField("GEAR_STATE", value: gear, valueType: "ENUM", unit: nil)?.valueDisplay), gear)
        }
        XCTAssertEqual(key(try makeField("POWER_MODE", value: "READY", valueType: "ENUM", unit: nil)?.valueDisplay),
                       "remote_enum_power_ready")
        XCTAssertEqual(key(try makeField("CHARGING_STATE", value: "CHARGING", valueType: "ENUM", unit: nil)?.valueDisplay),
                       "remote_enum_charging_charging")
        XCTAssertEqual(key(try makeField("CHARGE_PORT_DOOR_STATE", value: "OPEN", valueType: "ENUM", unit: nil)?.valueDisplay),
                       "remote_enum_open")
        XCTAssertEqual(key(try makeField("FUEL_DOOR_STATE", value: "CLOSED", valueType: "ENUM", unit: nil)?.valueDisplay),
                       "remote_enum_closed")
    }

    func testUnrecognizedEnumIsUnknown() throws {
        let field = try makeField("GEAR_STATE", value: "X", valueType: "ENUM", unit: nil)
        XCTAssertEqual(field?.isValueKnown, false)
        XCTAssertEqual(key(field?.valueDisplay), SnapshotFieldPresenter.valueUnknownKey)
    }

    // MARK: - TC-016-4 位置隐私与未知语义

    func testPrivacyNotGrantedReason() {
        XCTAssertEqual(SnapshotFieldPresenter.reasonKey(for: "PRIVACY_NOT_GRANTED"),
                       "remote_field_reason_privacy_not_granted")
    }

    func testNotYetReportedStaysUnknown() throws {
        let field = try makeField("BATTERY_SOC", value: NSNull(), valueType: "INT", unit: "PERCENT",
                                  quality: "UNKNOWN", reasonCode: "NOT_YET_REPORTED")
        XCTAssertEqual(field?.isValueKnown, false)
        XCTAssertEqual(key(field?.valueDisplay), SnapshotFieldPresenter.valueUnknownKey)
        XCTAssertNil(field?.numericValue)
        XCTAssertEqual(field?.reasonKey, "remote_field_reason_not_yet_reported")
    }

    // MARK: - TC-016-5 源码反证（去假数据）

    func testNoMockVehicleDataOrLegacyVehicleIndexRemain() throws {
        let banned = ["drivingRange", "electricDrivingRange", "electricPercentage",
                      "fuelDrivingRange", "fuelPercentage", "mockVehicle(", "mockVehicleIndex(",
                      "getVehicleIndex", "VehicleIndex", "WLTC"]
        guard let enumerator = FileManager.default.enumerator(at: Self.appRoot,
                                                             includingPropertiesForKeys: nil) else {
            return XCTFail("无法遍历源码目录")
        }
        for case let url as URL in enumerator where url.pathExtension == "swift" {
            let code = codeOnly(try String(contentsOf: url, encoding: .utf8))
            for legacy in banned {
                XCTAssertFalse(code.contains(legacy),
                               "\(url.lastPathComponent) 不得残留假车况/旧车辆信息链路：\(legacy)")
            }
        }
    }

    func testVehiclePageUsesSnapshotForEnergyValues() throws {
        let page = codeOnly(try source("Module/Vehicle/Page/VehiclePage.swift"))
        // 2026-12-06 用户口径：能源区不再展示「燃油续航按总续航减纯电续航计算」小字
        // （`remote_energy_fuel_range_derived` 仅停止渲染，派生规则不变，仍由下方断言守护）
        for required in ["RemoteControlFieldCatalog.totalRange",
                         "RemoteControlFieldCatalog.evRange",
                         "RemoteControlFieldCatalog.batterySoc",
                         "RemoteControlFieldCatalog.fuelLevelPercent"] {
            XCTAssertTrue(page.contains(required), "缺少快照字段消费：\(required)")
        }
        // 燃油续航只能由两个云端字段相减派生，不得引入其它估算
        XCTAssertTrue(page.contains("let derived = total - ev"),
                      "燃油续航必须为 TOTAL_RANGE - EV_RANGE 且两者均有效")
    }

    /// STALE（云端超 TTL）：可展示旧值，但必须带「已过期」质量与原因，且不得当作有效值
    func testStaleValueIsDisplayedWithExpiredQuality() throws {
        let field = try makeField("TOTAL_RANGE", value: 874.0, valueType: "DECIMAL", unit: "KILOMETER",
                                  quality: "STALE", reasonCode: "STALE_BEYOND_TTL")
        XCTAssertEqual(text(field?.valueDisplay), "874.0 km")
        XCTAssertEqual(field?.qualityKey, "remote_field_quality_stale")
        XCTAssertEqual(field?.reasonKey, "remote_field_reason_stale_beyond_ttl")
        XCTAssertEqual(field?.isValueKnown, false, "STALE 不得当作有效值")
        XCTAssertEqual(field?.numericValue, 874.0, "可用于展示排版，但不得用于推算未上报字段")
    }

    /// 2026-12-02 UI 调整：已绑定不再顶部重复提示；车控按钮下的车况明细列表移除
    func testBoundBannerAndSnapshotListAreRemoved() throws {
        let views = codeOnly(try source("Module/Vehicle/Page/VehicleBindingViews.swift"))
        if let range = views.range(of: "case .bound, .boundLoginPending:") {
            let after = views[range.upperBound...].prefix(160)
            XCTAssertTrue(after.contains("EmptyView()"),
                          "已绑定时顶部状态条必须为空视图，不得再提示")
            XCTAssertFalse(after.contains("checkmark.shield"),
                           "已绑定不得再渲染绑定成功图标/提示")
        } else {
            XCTFail("未找到已绑定显示分支")
        }
        let page = codeOnly(try source("Module/Vehicle/Page/VehiclePage.swift"))
        XCTAssertFalse(page.contains("VehicleSnapshotSection("),
                       "车控按钮下的车况明细列表已按需求移除")
    }

    /// 2026-12-02 UI 调整：车控入口图标反映“可执行动作”（已落锁→解锁图标；有窗未关→关窗图标）
    func testControlButtonIconsReflectAvailableAction() throws {
        let page = codeOnly(try source("Module/Vehicle/Page/VehiclePage.swift"))
        XCTAssertTrue(page.contains("lock.open.fill"), "已落锁时锁入口应显示解锁图标")
        XCTAssertTrue(page.contains("lock.fill"), "未上锁时锁入口应显示上锁图标")
        XCTAssertTrue(page.contains("window.vertical.closed"), "有窗未关时应显示关窗图标")
        XCTAssertTrue(page.contains("window.vertical.open"), "窗全关时应显示开窗图标")
        XCTAssertTrue(page.contains("return windowAnyOpen ? \"关窗\" : \"开窗\""),
                      "车窗文案应反映可执行动作")
        // 2026-12-04（CR-019）：车控入口收敛为 VehicleControlPanel，回落逻辑随之迁移
        let controlPanel = codeOnly(try source("Module/Vehicle/Page/VehicleControlPanel.swift"))
        XCTAssertTrue(controlPanel.contains("UIImage(systemName: entry.icon)"),
                      "SF Symbol 不可用时必须回落到资源图")
        XCTAssertTrue(controlPanel.contains("Image(entry.fallbackAsset)"),
                      "SF Symbol 不可用时必须渲染资源图")
        // STALE 锁态也必须能推导动作方向（否则 MPT/车端值超 60s 后永远显示“上锁”）
        XCTAssertTrue(page.contains("field.quality == .valid || field.quality == .stale"),
                      "锁态动作方向应同时接受 VALID 与 STALE")
        XCTAssertTrue(page.contains("remote_field_quality_stale"),
                      "锁态过期时摘要必须标注已过期")
    }

    // MARK: - TC-016-6 文案

    func testNewLocalizationKeysExistOnBothLanguages() throws {
        let zh = try String(contentsOf: Self.projectRoot
            .appendingPathComponent("zh-Hans.lproj/Localizable.strings"), encoding: .utf8)
        let en = try String(contentsOf: Self.projectRoot
            .appendingPathComponent("en.lproj/Localizable.strings"), encoding: .utf8)
        let keys = [
            "remote_field_battery_soc", "remote_field_fuel_level", "remote_field_total_range",
            "remote_field_ev_range", "remote_field_door_front_left_lock", "remote_field_driving_state",
            "remote_field_gear_state", "remote_field_power_mode", "remote_field_charging_state",
            "remote_field_odometer", "remote_field_charge_port_door", "remote_field_fuel_door",
            "remote_field_tire_pressure_front_left", "remote_field_tire_pressure_rear_right",
            "remote_field_location_latitude", "remote_field_location_altitude",
            "remote_field_heading", "remote_field_vehicle_speed",
            "remote_field_reason_privacy_not_granted", "remote_energy_fuel_range_derived"
        ]
        for key in keys {
            XCTAssertTrue(zh.contains("\"\(key)\""), "zh-Hans 缺少 \(key)")
            XCTAssertTrue(en.contains("\"\(key)\""), "en 缺少 \(key)")
        }
    }
}
