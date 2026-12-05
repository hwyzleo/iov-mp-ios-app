//
//  VehicleBodyPreservationTests.swift
//  iovTests
//
//  Created by CR IOS-APP-DSN-CR-021 on 2026/12/5.
//
//  TC-021-6 数据层（IOS-APP-DSN-CR-021 §29.8）
//  - 列表刷新保留「最近一次可用车体图」（定位未变化），定位变化即清空；
//  - VehiclePo 定位字段 JSON 往返；
//  - Realm vehiclesConfig：schemaVersion 2 → 3 且 **禁止** deleteRealmIfMigrationNeeded 静默清库；
//  - Model 层失败策略：保留最近一次真实可用图，仅状态转 fallback；上下文切换清空。
//

import XCTest
import RealmSwift
@testable import iov

final class VehicleBodyPreservationTests: XCTestCase {

    // MARK: - 保留策略

    func testKeepsPreviousImageWhenLocatorUnchanged() {
        let locator = VehicleBodyLocator(configurationCode: "CFG-1")
        let previous = VehicleBodyPreservation.Previous(locator: locator,
                                                        bodyImageUrl: "https://img.example.com/a.png")

        XCTAssertEqual(VehicleBodyPreservation.bodyImageUrl(previous: previous, newLocator: locator),
                       "https://img.example.com/a.png")
    }

    func testClearsPreviousImageWhenLocatorChanges() {
        let previous = VehicleBodyPreservation.Previous(
            locator: VehicleBodyLocator(configurationCode: "CFG-1"),
            bodyImageUrl: "https://img.example.com/a.png"
        )
        let newLocator = VehicleBodyLocator(configurationCode: "CFG-2")

        XCTAssertNil(VehicleBodyPreservation.bodyImageUrl(previous: previous, newLocator: newLocator))
    }

    func testNilOrInvalidPreviousImageIsNotKept() {
        let locator = VehicleBodyLocator(configurationCode: "CFG-1")
        XCTAssertNil(VehicleBodyPreservation.bodyImageUrl(previous: nil, newLocator: locator))

        let invalid = VehicleBodyPreservation.Previous(locator: locator, bodyImageUrl: "/in-package/a.png")
        XCTAssertNil(VehicleBodyPreservation.bodyImageUrl(previous: invalid, newLocator: locator))
    }

    // MARK: - VehiclePo 定位字段往返

    func testVehiclePoOptionCodesRoundTrip() {
        let locator = VehicleBodyLocator(configurationCode: "CFG-1",
                                         modelCode: "MODEL-1",
                                         variantCode: "VAR-1",
                                         optionCodes: ["OC1", "OC2"],
                                         bodyColorOptionCode: "COLOR-1")
        let po = VehiclePo()
        po.configurationCode = locator.configurationCode ?? ""
        po.modelCode = locator.modelCode ?? ""
        po.variantCode = locator.variantCode ?? ""
        po.optionCodesJson = VehiclePo.encodeOptionCodes(locator.optionCodes)
        po.bodyColorOptionCode = locator.bodyColorOptionCode ?? ""

        XCTAssertEqual(po.bodyLocator, locator)
        XCTAssertEqual(VehiclePo.decodeOptionCodes(""), nil)
        XCTAssertEqual(VehiclePo.decodeOptionCodes("not-json"), nil)
    }

    func testVehiclePoStoredBodyImageUrlRequiresHTTPURL() {
        let po = VehiclePo()
        po.bodyImageUrl = ""
        XCTAssertNil(po.storedBodyImageUrl)

        po.bodyImageUrl = "https://img.example.com/a.png"
        XCTAssertEqual(po.storedBodyImageUrl, "https://img.example.com/a.png")

        po.bodyImageUrl = "in-package/main.png"
        XCTAssertNil(po.storedBodyImageUrl)
    }

    // MARK: - Realm 配置纪律

    func testVehiclesRealmSchemaIsBumpedWithoutSilentDeletion() {
        let configuration = RealmManager.vehiclesConfiguration
        XCTAssertEqual(configuration.schemaVersion, 3, "新增带默认值字段后必须提升 schemaVersion")
        XCTAssertFalse(configuration.deleteRealmIfMigrationNeeded,
                       "2 → 3 不得依赖静默删库，否则车辆列表与当前选中车辆会丢失")
        XCTAssertTrue(configuration.objectTypes?.contains { $0 == VehiclePo.self } ?? false)
    }

    /// 2 → 3 升级不得清库：`deleteRealmIfMigrationNeeded: true` 会静默删库重建（数据丢失）
    func testSchemaVersionBumpPreservesExistingRows() throws {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("VehicleBodyRealmMigration-" + UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let url = directory.appendingPathComponent("Vehicles.realm")

        var config = Realm.Configuration(fileURL: url,
                                         schemaVersion: 2,
                                         migrationBlock: { _, _ in },
                                         deleteRealmIfMigrationNeeded: false,
                                         objectTypes: [VehiclePo.self])
        do {
            let realm = try Realm(configuration: config)
            try realm.write {
                let po = VehiclePo()
                po.id = "V-1"
                po.displayName = "测试车"
                po.subState = 650
                realm.add(po)
            }
            realm.invalidate()
        }

        config = Realm.Configuration(fileURL: url,
                                     schemaVersion: 3,
                                     migrationBlock: { _, _ in },
                                     deleteRealmIfMigrationNeeded: false,
                                     objectTypes: [VehiclePo.self])
        let reopened = try Realm(configuration: config)
        XCTAssertEqual(reopened.objects(VehiclePo.self).count, 1, "升级后车辆列表不得丢失")
        XCTAssertEqual(reopened.object(ofType: VehiclePo.self, forPrimaryKey: "V-1")?.subState, 650)
        XCTAssertEqual(reopened.object(ofType: VehiclePo.self, forPrimaryKey: "V-1")?.bodyImageUrl, "",
                       "新字段以默认值补齐")
        reopened.invalidate()
    }

    // MARK: - Model 展示策略（决策 2：失败保留最近一次真实可用图）

    func testModelKeepsLastKnownImageOnFallbackAndClearsOnContextChange() {
        let model = VehicleModel()
        let context = VehiclePageContext(accountId: "A-1", vehicleId: "V-1", vin: nil)

        model.setContext(context)
        model.updateBodyImage(url: "https://img.example.com/a.png", state: .loaded, context: context)
        XCTAssertEqual(model.bodyImageUrl, "https://img.example.com/a.png")
        XCTAssertEqual(model.bodyImageState, .loaded)

        model.updateBodyImage(url: nil, state: .fallback, context: context)
        XCTAssertEqual(model.bodyImageUrl, "https://img.example.com/a.png", "本次失败不得清掉最近一次真实可用图")
        XCTAssertEqual(model.bodyImageState, .fallback)

        model.resetBodyImage(url: nil, context: context)
        XCTAssertNil(model.bodyImageUrl)
        XCTAssertEqual(model.bodyImageState, .idle)

        model.updateBodyImage(url: "https://img.example.com/a.png", state: .loaded, context: context)
        let other = VehiclePageContext(accountId: "A-1", vehicleId: "V-2", vin: nil)
        model.setContext(other)
        XCTAssertNil(model.bodyImageUrl, "上下文切换必须清空旧车辆的车体图")
        XCTAssertEqual(model.bodyImageState, .idle)
    }

    /// 换包但 imageUrl 不变：令牌必须递增，View 才能重建 KFImage 绕过旧位图缓存
    func testModelReloadTokenIncrementsOnEachLoadedResult() {
        let model = VehicleModel()
        let context = VehiclePageContext(accountId: "A-1", vehicleId: "V-1", vin: nil)
        model.setContext(context)
        XCTAssertEqual(model.bodyImageReloadToken, 0)

        model.updateBodyImage(url: "https://img.example.com/a.png", state: .loaded, context: context)
        let first = model.bodyImageReloadToken
        XCTAssertGreaterThan(first, 0)

        model.updateBodyImage(url: "https://img.example.com/a.png", state: .loaded, context: context)
        XCTAssertGreaterThan(model.bodyImageReloadToken, first)

        let beforeFallback = model.bodyImageReloadToken
        model.updateBodyImage(url: nil, state: .fallback, context: context)
        XCTAssertEqual(model.bodyImageReloadToken, beforeFallback, "失败不应重置令牌")
    }

    func testModelIgnoresLateResponseForStaleContext() {
        let model = VehicleModel()
        let context = VehiclePageContext(accountId: "A-1", vehicleId: "V-1", vin: nil)
        let stale = VehiclePageContext(accountId: "A-1", vehicleId: "V-0", vin: nil)

        model.setContext(context)
        model.updateBodyImage(url: "https://img.example.com/stale.png", state: .loaded, context: stale)

        XCTAssertNil(model.bodyImageUrl, "迟到响应（旧上下文）必须丢弃")
    }
}
