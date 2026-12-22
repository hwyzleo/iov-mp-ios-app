//
//  RemoteControlLegacyRemovalTests.swift
//  iovTests
//
//  Created by CR IOS-APP-DSN-CR-014 on 2026/11/30.
//
//  旧链路删除断言（D-014-14）：旧同步车控端点、假成功、假数据必须全部消失。
//

import XCTest
@testable import iov

final class RemoteControlLegacyRemovalTests: XCTestCase {

    private static let projectRoot: URL = {
        URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
    }()

    private static let appRoot = projectRoot.appendingPathComponent("iov")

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

    // MARK: - 旧端点删除

    func testLegacyRemoteControlEndpointsAreRemoved() throws {
        let tspApi = codeOnly(try source("Data/Http/API/RemoteControlAPI.swift"))
        for legacy in ["/lockVehicle", "/unlockVehicle", "/setWindow", "/setTrunk",
                       "/mp/rvc", "func findVehicle(", "func getCmdState(", "func lockVehicle("] {
            XCTAssertFalse(tspApi.contains(legacy), "旧同步车控端点/方法必须删除：\(legacy)")
        }
        // 新增四个契约端点
        XCTAssertTrue(tspApi.contains("remoteControlBasePath"))
        XCTAssertTrue(tspApi.contains("\"/operations\""))
        XCTAssertTrue(tspApi.contains("submitRemoteOperation"))
        XCTAssertTrue(tspApi.contains("queryRemoteOperation"))
        XCTAssertTrue(tspApi.contains("getVehicleStatus"))
        XCTAssertTrue(tspApi.contains("refreshVehicleStatus"))
        XCTAssertTrue(tspApi.contains("Idempotency-Key"))
    }

    func testLegacyRemoteControlStateBeanIsDeleted() throws {
        let bean = codeOnly(try source("Data/Bean/HttpBean.swift"))
        XCTAssertFalse(bean.contains("struct RemoteControlState"), "旧远控 Bean 必须删除")
        XCTAssertFalse(bean.contains("cmdState"), "旧指令状态字段必须删除")
    }

    func testVehicleServiceIsGoneWithMockVehicleChain() throws {
        // IOS-APP-DSN-CR-016：整车信息不再走本地/旧接口，VehicleService 整体删除
        let serviceURL = Self.appRoot.appendingPathComponent("Module/Vehicle/Service/VehicleService.swift")
        XCTAssertFalse(FileManager.default.fileExists(atPath: serviceURL.path),
                       "VehicleService/MockVehicleService 必须删除")
        let container = codeOnly(try source("Data/Http/AppDependencies.swift"))
        XCTAssertFalse(container.contains("vehicleService"), "不得再暴露 mock 车辆信息服务")
        XCTAssertFalse(container.contains("getVehicleIndex"))
    }

    // MARK: - 假成功删除

    func testBluetoothFakeSuccessIsRemoved() throws {
        let api = codeOnly(try source("Data/Bluetooth/BluetoothApi.swift"))
        XCTAssertFalse(api.contains("isMock = true"), "蓝牙车控不得硬编码假成功")
        XCTAssertFalse(api.contains("unlockVehicle"), "蓝牙假成功入口必须删除")
        XCTAssertFalse(api.contains("sendVehicleControlCmd"), "蓝牙假成功实现必须删除")
    }

    func testFindVehicleMockBranchReversalIsGone() throws {
        let tspApi = codeOnly(try source("Data/Http/API/RemoteControlAPI.swift"))
        // 旧实现把真实请求放在 isMock == true 分支（分支反转），随方法删除一并消失
        XCTAssertFalse(tspApi.contains("if(AppGlobalState.shared.isMock) {"),
                       "寻车/指令状态的 isMock 分支反转不得保留")
        XCTAssertFalse(tspApi.contains("if AppGlobalState.shared.isMock {"),
                       "寻车/指令状态的 isMock 分支反转不得保留")
    }

    func testVehicleIntentHasNoLegacyRemoteControlArtifacts() throws {
        let intent = codeOnly(try source("Module/Vehicle/Intent/VehicleIntent.swift"))
        for legacy in ["mockVehicle(", "HWYZTEST", "cmdId", "findVehicleTimer",
                       "mappingCmdId", "stopGetFindVehicleState", "BluetoothApi"] {
            XCTAssertFalse(intent.contains(legacy), "VehicleIntent 不得保留旧链路：\(legacy)")
        }
        // 新入口必须存在
        for required in ["onTapLock", "onTapUnlock", "onTapFind", "onTapRefreshSnapshot",
                         "onTapRefreshOperation", "onAppBecomeActive", "onConfirmRemoteControl"] {
            XCTAssertTrue(intent.contains(required), "缺少远控入口：\(required)")
        }
    }

    func testVehicleModelHasNoFakeExecutionDurationsOrCmdMapping() throws {
        let model = codeOnly(try source("Module/Vehicle/Model/VehicleModel.swift"))
        for legacy in ["cmdMapping", "lockDuration", "windowDuration", "trunkDuration", "findDuration"] {
            XCTAssertFalse(model.contains(legacy), "假执行时长 / 指令映射必须删除：\(legacy)")
        }
        XCTAssertTrue(model.contains("actionBusy"), "busy 必须改为 @Published（D-014-13）")
    }

    func testNoFixedFiveSecondPollingRemains() throws {
        let all = ["Module/Vehicle/Intent/VehicleIntent.swift",
                   "Module/Vehicle/Domain/RemoteOperationCoordinator.swift",
                   "Domain/RemoteControl/RemoteOperationPoller.swift"]
        for path in all {
            let text = codeOnly(try source(path))
            XCTAssertFalse(text.contains("withTimeInterval: 5.0"), "\(path) 不得使用固定 5s 轮询")
            XCTAssertFalse(text.contains("Timer.scheduledTimer"), "\(path) 不得使用无上限 Timer")
        }
        let poller = try source("Domain/RemoteControl/RemoteOperationPoller.swift")
        XCTAssertTrue(poller.contains("[1, 2, 4, 8, 15, 30]"), "退避序列必须冻结为 [1,2,4,8,15,30]")
        XCTAssertTrue(poller.contains("var windowExtension"), "车窗必须追加 30s")
        XCTAssertTrue(poller.contains("ackAlertAfter"), "ack 30s 仅提示")
    }

    // MARK: - 引擎不再伪造车况

    func testSnapshotChainNeverDerivesLockStateLocally() throws {
        for path in ["Module/Vehicle/Domain/RemoteOperationCoordinator.swift",
                     "Module/Vehicle/Page/VehiclePage.swift"] {
            let text = codeOnly(try source(path))
            XCTAssertFalse(text.contains("lockState ="),
                           "\(path) 不得本地改写 LOCK_STATE（车况只有快照一个事实源）")
            XCTAssertFalse(text.contains("windowPercentage ="),
                           "\(path) 不得本地改写车窗位置")
        }
    }

    func testNoAmbientAirQualityOrLegacyTireFieldCodesAnywhere() throws {
        // CR-016 起 TIRE_PRESSURE_* 是合法 P0 字段；此处只禁止旧目录外字段码
        let banned = ["TIRE_TEMPERATURE", "TIRE_TEMP", "AMBIENT_TEMP", "AIR_QUALITY"]
        guard let enumerator = FileManager.default.enumerator(at: Self.appRoot,
                                                             includingPropertiesForKeys: nil) else {
            return XCTFail("无法遍历源码目录")
        }
        for case let url as URL in enumerator where url.pathExtension == "swift" {
            let code = codeOnly(try String(contentsOf: url, encoding: .utf8))
            for field in banned {
                XCTAssertFalse(code.contains(field),
                               "\(url.lastPathComponent) 不得引用目录外字段码：\(field)")
            }
        }
    }
}
