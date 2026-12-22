//
//  RemoteControlSourceScanTests.swift
//  iovTests
//
//  Created by CR IOS-APP-DSN-CR-014 on 2026/11/30.
//
//  TC-014-16 脱敏与 l10n / TC-014-17 源码级缺陷断言 / TC-014-18 死控件与入口
//

import XCTest
@testable import iov

final class RemoteControlSourceScanTests: XCTestCase {

    // MARK: - 源码根与读取工具

    static let projectRoot: URL = {
        URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()   // Unit
            .deletingLastPathComponent()   // iovTests
            .deletingLastPathComponent()   // 工程根（含 iov.xcodeproj）
    }()

    static let appRoot: URL = projectRoot.appendingPathComponent("iov")

    private func swiftFiles(under relativePath: String) throws -> [URL] {
        let root = Self.appRoot.appendingPathComponent(relativePath)
        guard let enumerator = FileManager.default.enumerator(at: root,
                                                             includingPropertiesForKeys: nil) else {
            return []
        }
        var files: [URL] = []
        for case let url as URL in enumerator where url.pathExtension == "swift" {
            files.append(url)
        }
        return files
    }

    private func contents(_ url: URL) throws -> String {
        return try String(contentsOf: url, encoding: .utf8)
    }

    /// 去掉注释行与空行（源码级断言只看代码本身，避免注释误伤/掩盖）
    private func codeOnly(_ text: String) -> String {
        return text
            .split(separator: "\n", omittingEmptySubsequences: false)
            .filter { line in
                let trimmed = line.trimmingCharacters(in: .whitespaces)
                return !trimmed.hasPrefix("//") && !trimmed.hasPrefix("/*") && !trimmed.hasPrefix("*")
            }
            .joined(separator: "\n")
    }

    // MARK: - TC-014-17 源码级缺陷断言

    /// 路径契约唯一来源：必须与 IOV-TSP-DSN-CR-023 的 `/api/mobile/remote-operation/v1` 一致。
    /// 历史偏差：iOS 曾用 `/api/mobile/remote-control/v1`，SGW 无该前缀 → 404（2026-12-02 修正）。
    func testRemoteOperationBasePathMatchesTspContract() throws {
        XCTAssertEqual(RemoteControlAPI.remoteControlBasePath, "/api/mobile/remote-operation/v1")
        for file in try swiftFiles(under: "") {
            let text = codeOnly(try contents(file))
            XCTAssertFalse(text.contains("remote-control"),
                           "\(file.lastPathComponent) 不得出现旧路径 remote-control")
        }
    }

    func testNoMockVehicleOverridesVehicleControl() throws {
        let scopes = ["Module/Vehicle/Intent", "Module/Vehicle/Model", "Module/Vehicle/Domain",
                      "Module/Vehicle/Page", "Domain/RemoteControl"]
        for scope in scopes {
            for file in try swiftFiles(under: scope) {
                let text = codeOnly(try contents(file))
                XCTAssertFalse(text.contains("mockVehicle("),
                               "\(file.lastPathComponent) 不得用 mock 数据覆盖车控/车况")
                XCTAssertFalse(text.contains("HWYZTEST"),
                               "\(file.lastPathComponent) 不得硬编码 VIN")
                XCTAssertFalse(text.contains("mockVehicleIndex("),
                               "\(file.lastPathComponent) 不得用 mock 车况冒充快照")
            }
        }
    }

    func testRemoteControlServiceHasNoMockImplementation() throws {
        let url = Self.appRoot.appendingPathComponent("Module/Vehicle/Service/RemoteControlService.swift")
        let text = codeOnly(try contents(url))
        XCTAssertFalse(text.lowercased().contains("mock"),
                       "真实服务不得提供 mock 成功实现（§13.3）")
        XCTAssertTrue(text.contains("RealRemoteControlService"))
        XCTAssertTrue(text.contains("RealStatusSnapshotService"))
    }

    func testNoFakeDataConstantsInVehicleStatusPages() throws {
        let files = [
            "Module/Vehicle/Page/VehicleCenterPage_VehicleStatus.swift",
            "Module/Vehicle/Page/VehicleAcSeatPage_Ac.swift"
        ]
        for relative in files {
            let text = codeOnly(try contents(Self.appRoot.appendingPathComponent(relative)))
            for banned in ["\"2 bar\"", "\"50℃\"", "车辆状态良好", "\"26\"", "\"18\"", "\"25\""] {
                XCTAssertFalse(text.contains(banned), "\(relative) 仍有常量占位：\(banned)")
            }
            for absent in ["TIRE_", "AMBIENT_TEMP", "AIR_QUALITY", "胎压", "胎温", "车外温度", "空气质量"] {
                XCTAssertFalse(text.contains(absent), "\(relative) 不得渲染本期不提供的字段：\(absent)")
            }
            XCTAssertTrue(text.contains("snapshot"), "\(relative) 必须只读快照")
        }
    }

    func testNoUnboundedRepeatingTimerOrForceUnwrappedCommandId() throws {
        for scope in ["Module/Vehicle", "Domain/RemoteControl"] {
            for file in try swiftFiles(under: scope) {
                let text = codeOnly(try contents(file))
                XCTAssertFalse(text.contains("repeats: true"),
                               "\(file.lastPathComponent) 不得使用无上限定时器")
                XCTAssertFalse(text.contains("cmdId!"), "\(file.lastPathComponent) 不得强解包 cmdId")
                XCTAssertFalse(text.contains("getCmdState"), "\(file.lastPathComponent) 不得保留旧轮询入口")
                XCTAssertFalse(text.contains("findVehicleTimer"), "\(file.lastPathComponent) 不得保留旧定时器")
            }
        }
    }

    func testNoForbiddenContractFieldsInDTO() throws {
        let url = Self.appRoot.appendingPathComponent("Data/Bean/RemoteControlBean.swift")
        let text = codeOnly(try contents(url))
        for banned in ["createdAt", "updatedAt", "deadlineAt", "rejectReason",
                       "RemoteOperationTimelineItemDTO", "wakeId"] {
            XCTAssertFalse(text.contains(banned), "禁止字段/类型不得建模：\(banned)")
        }
        XCTAssertTrue(text.contains("var reason: String?"), "dispatch 必须建模 reason（023 §3.3）")
        XCTAssertTrue(text.contains("var lateResult"), "必须建模 lateResult")
        XCTAssertTrue(text.contains("var vehicleStateConfirmed"), "必须建模 vehicleStateConfirmed")
        XCTAssertTrue(text.contains("var targets"), "必须建模 result.targets[]")
        XCTAssertTrue(text.contains("var receivedAt"), "快照字段必须建模 receivedAt")
        XCTAssertTrue(text.contains("var snapshotVersion"), "快照必须建模 snapshotVersion")
        XCTAssertTrue(text.contains("var oldestCollectedAt"), "快照必须建模 oldestCollectedAt")
        XCTAssertTrue(text.contains("var capabilities"), "快照必须建模 capabilities")
    }

    func testNoPushExtrasParsingOrDispatcher() throws {
        for file in try swiftFiles(under: "") {
            let text = codeOnly(try contents(file))
            XCTAssertFalse(text.contains("RemoteControlPushDispatcher"),
                           "\(file.lastPathComponent) 不得新增推送分发器（UMR 无受控 extras）")
        }
        // AppDelegate 不解析推送 payload 触发远控查询
        let appDelegate = try contents(Self.appRoot.appendingPathComponent("AppDelegate.swift"))
        XCTAssertFalse(appDelegate.contains("remote-operation"),
                       "推送链路不得触发远控请求")
        XCTAssertFalse(appDelegate.contains("operationId"),
                       "推送链路不得解析 operationId")
    }

    func testRemoteControlChainIsDecoupledFromGlobalMockFlag() throws {
        let coordinator = try contents(Self.appRoot.appendingPathComponent("Module/Vehicle/Domain/RemoteOperationCoordinator.swift"))
        let code = codeOnly(coordinator)
        XCTAssertTrue(code.contains("RealRemoteControlService"))
        XCTAssertTrue(code.contains("RealStatusSnapshotService"))
        // 快照 / 远控不得出现在 isMock 分支内
        let mockBranches = code.split(separator: "\n").filter { $0.contains("isMock") }
        XCTAssertEqual(mockBranches.count, 0, "CR-016 后车辆服务不再有 isMock 分支；远控/快照无条件真实")
        for line in mockBranches {
            XCTAssertFalse(line.contains("RemoteControl"), "远控不得随 isMock 切换")
        }
    }

    // MARK: - TC-014-18 死控件与入口

    func testDeadControlsAreRemovedAndClimateEntriesAreMapped() throws {
        let page = codeOnly(try contents(Self.appRoot.appendingPathComponent("Module/Vehicle/Page/VehiclePage.swift")))
        for dead in ["智驾学习", "蓝牙钥匙", "车辆授权", "一键舒适"] {
            XCTAssertFalse(page.contains(dead), "死控件必须移除：\(dead)")
        }
        XCTAssertTrue(page.contains("急速升温"), "急速升温入口保留")
        XCTAssertTrue(page.contains("急速降温"), "急速降温入口保留")
        XCTAssertTrue(page.contains("intent.onTapClimate(action: .on)"), "急速升温 → CLIMATE_ON")
        XCTAssertTrue(page.contains("intent.onTapClimate(action: .off)"), "急速降温 → CLIMATE_OFF")

        let types = try contents(Self.appRoot.appendingPathComponent("Module/Vehicle/Types/VehicleTypes.swift"))
        XCTAssertTrue(types.contains("case on") && types.contains("case off"))
        XCTAssertTrue(types.contains("remote_tbd_p12_window"), "P1/P2 车窗入口必须标注 TBD-P12")
        XCTAssertTrue(types.contains("remote_tbd_p12_climate"), "P1/P2 空调入口必须标注 TBD-P12")
    }

    func testWindowAndClimateEntriesDoNotCallRemoteInterface() throws {
        let intent = codeOnly(try contents(Self.appRoot.appendingPathComponent("Module/Vehicle/Intent/VehicleIntent.swift")))
        // 车窗 / 空调入口只提示 TBD-P12，不提交请求。
        // 文案 key 的唯一来源是 `VehicleRemoteTodo.tbdP12WindowKey / tbdP12ClimateKey`
        // （VehicleTypes.swift，常量已在 TC-014-18 的 testDeadControlsAreRemovedAndClimateEntriesAreMapped 中断言），
        // Intent 只允许引用常量，不得内联字符串；旧断言要求 Intent 内出现字符串字面量，
        // 与「单一来源常量」冲突。
        let windowBlock = try XCTUnwrap(slice(intent, from: "func onTapWindow", to: "func onTapFind"))
        XCTAssertFalse(windowBlock.contains("coordinator.submit"), "车窗参数交互待需求细化，不得调接口")
        XCTAssertFalse(windowBlock.contains("remoteCoordinator.submit"), "车窗参数交互待需求细化，不得调接口")
        XCTAssertTrue(windowBlock.contains("tbdP12WindowKey"))

        let climateBlock = try XCTUnwrap(slice(intent, from: "func onTapClimate", to: "func onTapRefreshSnapshot"))
        XCTAssertFalse(climateBlock.contains("coordinator.submit"), "空调参数交互待需求细化，不得调接口")
        XCTAssertFalse(climateBlock.contains("remoteCoordinator.submit"), "空调参数交互待需求细化，不得调接口")
        XCTAssertTrue(climateBlock.contains("tbdP12ClimateKey"))
    }

    private func slice(_ text: String, from start: String, to end: String) -> String? {
        guard let startRange = text.range(of: start),
              let endRange = text.range(of: end, range: startRange.upperBound..<text.endIndex) else {
            return nil
        }
        return String(text[startRange.lowerBound..<endRange.lowerBound])
    }

    // MARK: - TC-014-16 脱敏与 l10n

    func testSafeLogMasksRemoteControlSensitiveValues() {
        let key = "op0123456789abcdef0123456789abcdef"
        let operationId = "RMT01J8ZQ4M8W7K3D5F6G7H8J9K0"
        let text = "idem=\(key) operation=\(operationId) vin=LSGJA52U1NH000001 trace=abc"
        let masked = SafeLog.sanitized(text)
        XCTAssertFalse(masked.contains(key), "34 位幂等键必须掩码")
        XCTAssertFalse(masked.contains(operationId), "operationId 必须掩码")
        XCTAssertFalse(masked.contains("LSGJA52U1NH000001"), "完整 VIN 必须掩码")
        XCTAssertEqual(SafeLog.maskIdempotencyKey(key), "op****")
        XCTAssertEqual(SafeLog.maskIdempotencyKey("garbage"), "***")
        // 掩码形状：CR-014 §13.4 只要求「完整 operationId 一律不入日志」，不规定形状；
        // 本文件其余掩码一律「前 3 + **** + 后 4」（maskVin / maskAccountId / MobileNumber.masked），
        // maskOperationId 同构。旧期望 "RMT****8J9K0" 取了 5 位后缀（且假设 operationId 为 28 字符），
        // 与工程统一口径及契约 29 字符口径都对不上，属期望值笔误。
        XCTAssertEqual(SafeLog.maskOperationId(operationId), "RMT****J9K0")
        XCTAssertEqual(SafeLog.maskOperationId("RMT"), "****")
    }

    func testRemoteLocalizationKeysAreSymmetricAndNamespaced() throws {
        let zh = try strings(at: "zh-Hans.lproj/Localizable.strings")
        let en = try strings(at: "en.lproj/Localizable.strings")
        let zhRemote = Set(zh.keys.filter { $0.hasPrefix("remote_") })
        let enRemote = Set(en.keys.filter { $0.hasPrefix("remote_") })
        XCTAssertGreaterThan(zhRemote.count, 80, "远控文案必须齐全")
        XCTAssertEqual(zhRemote, enRemote, "中英文 remote_* key 集合必须一致")

        // 两套质量命名空间各自齐全且无交叉复用
        let overall = Set(["fresh", "partial", "stale", "unknown"].map { "remote_snapshot_overall_\($0)" })
        let fieldQuality = Set(["valid", "stale", "invalid", "unsupported", "unknown"].map { "remote_field_quality_\($0)" })
        XCTAssertTrue(overall.isSubset(of: zhRemote), "顶层质量 4 值必须齐全")
        XCTAssertTrue(fieldQuality.isSubset(of: zhRemote), "字段级质量 5 值必须齐全")
        XCTAssertTrue(overall.isDisjoint(with: fieldQuality))
        XCTAssertFalse(zhRemote.contains("remote_snapshot_overall_invalid"),
                       "顶层命名空间不得出现字段级取值")
        XCTAssertFalse(zhRemote.contains("remote_snapshot_quality_valid"),
                       "旧口径 key 不得复现")
    }

    private func strings(at relativePath: String) throws -> [String: String] {
        let url = Self.projectRoot.appendingPathComponent(relativePath)
        let content = try String(contentsOf: url, encoding: .utf8)
        var result: [String: String] = [:]
        for line in content.split(separator: "\n") {
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            guard trimmed.hasPrefix("\""), trimmed.contains("\" = \"") else { continue }
            let parts = trimmed.split(separator: "\"", maxSplits: 3, omittingEmptySubsequences: false)
            guard parts.count >= 4 else { continue }
            result[String(parts[1])] = String(parts[3])
        }
        return result
    }
}
