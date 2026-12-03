//
//  RemoteControlSnapshotTests.swift
//  iovTests
//
//  Created by CR IOS-APP-DSN-CR-014 on 2026/11/30.
//
//  TC-014-3 字段展示 / TC-014-35 能力入口以 capabilities 为准 /
//  TC-014-33 未提供字段的源码级断言
//

import XCTest
@testable import iov

final class RemoteControlSnapshotTests: XCTestCase {

    private let now = Date(timeIntervalSince1970: 1_800_000_000)

    // MARK: - TC-014-3 字段展示

    func testNonValidQualityUsesQualityCopyNotValue() {
        // STALE：云端超 TTL，可展示旧值但不得当作有效（IOS-APP-DSN-CR-016 D-016-5）
        let stalePayload = RemoteControlFixtures.field(code: "WINDOW_FRONT_LEFT_POSITION", value: 42,
                                                       valueType: "INT", unit: "PERCENT", quality: "STALE",
                                                       collectedAt: "2026-11-30T07:50:05Z")
        let staleField = try! RemoteControlFixtures.decode(VehicleSnapshotFieldDTO.self, stalePayload)
        let staleView = try! XCTUnwrap(SnapshotFieldPresenter.make(field: staleField,
                                                                   capability: RemoteControlCapabilityFallback.capability,
                                                                   now: now))
        XCTAssertEqual(staleView.qualityKey, "remote_field_quality_stale")
        XCTAssertEqual(staleView.valueDisplay, .text("42%"), "STALE 允许展示旧值")
        XCTAssertFalse(staleView.isValueKnown, "STALE 不得当作有效值")
        XCTAssertNotNil(staleView.numericValue, "展示用数值可为 STALE，但不得用于推算未上报字段")

        for (raw, key) in [("INVALID", "remote_field_quality_invalid"),
                           ("UNSUPPORTED", "remote_field_quality_unsupported"),
                           ("UNKNOWN", "remote_field_quality_unknown")] {
            let payload = RemoteControlFixtures.field(code: "WINDOW_FRONT_LEFT_POSITION", value: 42,
                                                      valueType: "INT", unit: "PERCENT", quality: raw,
                                                      collectedAt: "2026-11-30T07:50:05Z")
            let field = try! RemoteControlFixtures.decode(VehicleSnapshotFieldDTO.self, payload)
            let view = try! XCTUnwrap(SnapshotFieldPresenter.make(field: field,
                                                                  capability: RemoteControlCapabilityFallback.capability,
                                                                  now: now))
            XCTAssertEqual(view.qualityKey, key, raw)
            XCTAssertEqual(view.valueDisplay, .localizedKey(SnapshotFieldPresenter.valueUnknownKey),
                           "\(raw) 不得展示数值")
            XCTAssertFalse(view.isValueKnown)
            XCTAssertNil(view.numericValue)
        }
    }

    func testValidWithoutValueShowsUnknown() {
        let payload = RemoteControlFixtures.field(code: "CLIMATE_CABIN_TEMP", value: NSNull(),
                                                  valueType: "DECIMAL", unit: "CELSIUS", quality: "VALID",
                                                  collectedAt: "2026-11-30T07:50:05Z")
        let field = try! RemoteControlFixtures.decode(VehicleSnapshotFieldDTO.self, payload)
        let capability = RemoteCapability(supportedOperations: [],
                                          supportedFields: ["CLIMATE_CABIN_TEMP"],
                                          unsupportedFields: [],
                                          version: "test-p2",
                                          isFromCloud: true)
        let view = try! XCTUnwrap(SnapshotFieldPresenter.make(field: field,
                                                              capability: capability,
                                                              now: now))
        XCTAssertEqual(view.valueDisplay, .localizedKey(SnapshotFieldPresenter.valueUnknownKey))
        XCTAssertFalse(view.isValueKnown)
    }

    func testValidButExpiredIsMarkedExpired() {
        var payload = RemoteControlFixtures.field(code: "LOCK_STATE", value: "LOCKED", valueType: "ENUM",
                                                  unit: nil, quality: "VALID",
                                                  collectedAt: "2026-11-30T07:50:05Z")
        payload["expiresAt"] = "2026-11-30T07:55:05Z"
        let field = try! RemoteControlFixtures.decode(VehicleSnapshotFieldDTO.self, payload)
        let view = try! XCTUnwrap(SnapshotFieldPresenter.make(field: field,
                                                              capability: RemoteControlCapabilityFallback.capability,
                                                              now: now))
        XCTAssertTrue(view.isExpired, "过 expiresAt 必须标注过期")
        XCTAssertEqual(view.valueDisplay, .localizedKey("remote_field_value_locked"), "值可展示")
        XCTAssertFalse(view.isValueKnown, "过期值不得当作有效")
    }

    func testUnregisteredFieldShowsRawCodeWithoutGuessing() throws {
        let payload = RemoteControlFixtures.field(code: "SOME_FUTURE_FIELD", value: 1, valueType: "INT",
                                                  unit: nil, quality: "VALID",
                                                  collectedAt: "2026-11-30T07:50:05Z")
        let field = try RemoteControlFixtures.decode(VehicleSnapshotFieldDTO.self, payload)
        // CR-014 §7.2 判定顺序①：`shouldRenderField == .hidden` → 不渲染；
        // 「未登记 fieldCode 显示原 fieldCode」只适用于云端 capabilities.supportedFields 已列入、
        // 本地尚无映射的**前向兼容**字段（服务端新增字段只改云端目录，§5.5 第 4 条）。
        // 因此本用例必须用「云端 capability 已包含该字段」的场景，而不能用本地 FALLBACK
        // （FALLBACK 固定 8 个字段码，未知码必然 .hidden）。
        let cloudCapability = RemoteCapability(supportedOperations: Set(RemoteOperationType.allCases),
                                               supportedFields: ["SOME_FUTURE_FIELD"],
                                               unsupportedFields: [],
                                               version: "vss-fields-2",
                                               isFromCloud: true)
        let view = try XCTUnwrap(SnapshotFieldPresenter.make(field: field,
                                                              capability: cloudCapability,
                                                              now: now))
        XCTAssertNil(view.titleKey, "未登记字段显示原 fieldCode")
        XCTAssertEqual(view.unsupportedTitleKey, "remote_field_unsupported_title")
        XCTAssertEqual(view.fieldCode, "SOME_FUTURE_FIELD")
        XCTAssertEqual(view.valueDisplay, .localizedKey(SnapshotFieldPresenter.valueUnknownKey),
                       "不得猜测语义，也不格式化")
        XCTAssertEqual(view.qualityKey, "remote_field_quality_valid", "quality 照常展示")
    }

    func testFieldReasonCodesMapToCopyWithoutRawCode() {
        let pairs = [
            ("NOT_YET_REPORTED", "remote_field_reason_not_yet_reported"),
            ("STALE_BEYOND_TTL", "remote_field_reason_stale_beyond_ttl"),
            ("INVALID", "remote_field_reason_invalid"),
            ("TIME_SKEW", "remote_field_reason_time_skew"),
            ("MISSING_COLLECTED_AT", "remote_field_reason_missing_collected_at"),
            ("OUT_OF_ORDER", "remote_field_reason_out_of_order"),
            ("NOT_SUPPORTED", "remote_field_reason_not_supported"),
            ("SOMETHING_ELSE", "remote_field_reason_invalid")
        ]
        for (raw, key) in pairs {
            XCTAssertEqual(SnapshotFieldPresenter.reasonKey(for: raw), key, raw)
        }
        XCTAssertNil(SnapshotFieldPresenter.reasonKey(for: nil))
    }

    func testSnapshotOverallStateAndEmptyHandling() {
        let dto = try! RemoteControlFixtures.decode(VehicleStatusSnapshotDTO.self,
                                                    RemoteControlFixtures.snapshotPayload())
        let view = SnapshotFieldPresenter.make(snapshot: dto,
                                               capability: RemoteCapabilityGate.resolve(snapshot: dto),
                                               now: now)
        XCTAssertEqual(view.overallQuality, .partial)
        XCTAssertEqual(view.overallQualityKey, "remote_snapshot_overall_partial")
        XCTAssertFalse(view.isRealtime)
        XCTAssertEqual(view.notRealtimeKey, "remote_snapshot_not_realtime")
        XCTAssertTrue(view.showsOldestField, "PARTIAL 必须提示最早字段采集时间")
        XCTAssertEqual(view.fields.count, 8)
        XCTAssertFalse(view.isEmpty)

        let empty = SnapshotFieldPresenter.make(snapshot: nil,
                                                capability: RemoteControlCapabilityFallback.capability,
                                                now: now)
        XCTAssertTrue(empty.isEmpty)
        XCTAssertEqual(empty.fields.count, 0)
        XCTAssertEqual(empty.overallQualityKey, "remote_snapshot_overall_unknown")
    }

    func testSnapshotVersionDeduplication() {
        XCTAssertFalse(SnapshotFieldPresenter.shouldReplace(previous: "v-1", next: "v-1"))
        XCTAssertTrue(SnapshotFieldPresenter.shouldReplace(previous: "v-1", next: "v-2"))
        XCTAssertTrue(SnapshotFieldPresenter.shouldReplace(previous: nil, next: "v-1"))
    }

    // MARK: - TC-014-35 能力门禁

    func testCapabilityComesFromCloudAndDisablesUnsupportedOperation() {
        let payload: [String: Any] = [
            "vin": "LSGJA52U1NH000001",
            "overallQuality": "FRESH",
            "capabilities": [
                "version": "v1",
                "supportedOperations": ["LOCK", "UNLOCK", "STATE_REFRESH"],
                "supportedFields": ["LOCK_STATE"],
                "unsupportedFields": []
            ],
            "fields": []
        ]
        let dto = try! RemoteControlFixtures.decode(VehicleStatusSnapshotDTO.self, payload)
        let capability = RemoteCapabilityGate.resolve(snapshot: dto)

        XCTAssertTrue(capability.isFromCloud)
        XCTAssertTrue(RemoteCapabilityGate.isOperationEnabled(.lock, in: capability))
        XCTAssertFalse(RemoteCapabilityGate.isOperationEnabled(.windowOpen, in: capability),
                       "supportedOperations 缺 WINDOW_OPEN → 车窗入口不可点")
        XCTAssertEqual(RemoteCapabilityGate.shouldRenderField("LOCK_STATE", in: capability), .visible)
        XCTAssertEqual(RemoteCapabilityGate.shouldRenderField("CLIMATE_CABIN_TEMP", in: capability), .hidden,
                       "supportedFields 缺字段 → 不渲染该行")
    }

    func testUnsupportedFieldsAlwaysHidden() {
        let payload: [String: Any] = [
            "capabilities": [
                "version": "v1",
                "supportedOperations": ["LOCK"],
                "supportedFields": ["LOCK_STATE", "CLIMATE_CABIN_TEMP"],
                "unsupportedFields": ["CLIMATE_CABIN_TEMP"]
            ],
            "fields": []
        ]
        let dto = try! RemoteControlFixtures.decode(VehicleStatusSnapshotDTO.self, payload)
        let capability = RemoteCapabilityGate.resolve(snapshot: dto)
        XCTAssertEqual(RemoteCapabilityGate.shouldRenderField("CLIMATE_CABIN_TEMP", in: capability), .hidden,
                       "unsupportedFields 命中一律不渲染")
        XCTAssertEqual(RemoteCapabilityGate.shouldRenderField("LOCK_STATE", in: capability), .visible)
    }

    func testMissingCapabilitiesFallsBackLocally() {
        let dto = try! RemoteControlFixtures.decode(VehicleStatusSnapshotDTO.self,
                                                    ["vin": "LSGJA52U1NH000001", "fields": []])
        let capability = RemoteCapabilityGate.resolve(snapshot: dto)
        XCTAssertFalse(capability.isFromCloud, "capabilities 缺失才走本地 FALLBACK")
        XCTAssertEqual(capability.supportedOperations.count, RemoteOperationType.allCases.count)
        XCTAssertEqual(capability.supportedFields, RemoteControlFieldCatalog.all)

        // 服务端 401203 才是最终裁判：本地白名单不得成为第二事实源
        XCTAssertEqual(RemoteControlFieldCatalog.all.count, 29, "本地白名单与 TSP CR-026 的 29 个 P0 字段一致")
    }

    func testUnrecognizedCloudOperationIsNotEnabled() {
        let payload: [String: Any] = [
            "capabilities": [
                "version": "v1",
                "supportedOperations": ["SOMETHING_FUTURE", "LOCK"],
                "supportedFields": [],
                "unsupportedFields": []
            ],
            "fields": []
        ]
        let dto = try! RemoteControlFixtures.decode(VehicleStatusSnapshotDTO.self, payload)
        let capability = RemoteCapabilityGate.resolve(snapshot: dto)
        XCTAssertEqual(capability.supportedOperations, [.lock], "未识别 operationType 不得加入白名单")
    }

    // MARK: - TC-014-33 未提供字段（源码级 + 行为级）

    func testAbsentFieldCodesAreNeverRequestedOrRendered() throws {
        // 这些字段码不在本期目录：不得出现在本地目录、也不得被格式化
        // CR-014 §7.2 明列：「不在目录的四项（车外温度 / 空气质量 / 胎压 / 胎温）：
        // SnapshotFieldPresenter 无映射、无格式化器、无占位数值；supportedFields 不含它们 →
        // **不渲染**（C-014-4 裁决）」。FALLBACK 的 supportedFields 恰为本期 8 个字段码，
        // 因此 `make(...)` 必须返回 nil（旧期望 `try! XCTUnwrap` 要求非 nil，与 C-014-4 相反，
        // 也与本用例名称 NeverRequestedOrRendered 自相矛盾）。
        let absent = ["TIRE_TEMPERATURE", "AMBIENT_TEMP", "AIR_QUALITY"]
        for code in absent {
            XCTAssertFalse(RemoteControlFieldCatalog.all.contains(code), code)
            XCTAssertNil(SnapshotFieldPresenter.titleKey(for: code), code)
            let payload = RemoteControlFixtures.field(code: code, value: 2.0, valueType: "DECIMAL",
                                                      unit: nil, quality: "VALID",
                                                      collectedAt: "2026-11-30T07:50:05Z")
            let field = try RemoteControlFixtures.decode(VehicleSnapshotFieldDTO.self, payload)
            XCTAssertNil(SnapshotFieldPresenter.make(field: field,
                                                     capability: RemoteControlCapabilityFallback.capability,
                                                     now: now),
                         "目录外字段不得渲染，更不得生成任何数值：\(code)")
        }
    }
}
