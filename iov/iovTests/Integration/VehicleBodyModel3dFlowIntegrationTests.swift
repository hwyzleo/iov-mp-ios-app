//
//  VehicleBodyModel3dFlowIntegrationTests.swift
//  iovTests
//
//  Created by CR IOS-APP-DSN-CR-037 on 2026/12/23.
//
//  TC-037-4：3D 车模全链路（StubURLProtocol → RealVehicleBodyModel3dService → MVI Intent/Model）
//  以及 MVI 上下文隔离、模型状态重置与并行非阻塞验证。
//

import XCTest
import Alamofire
@testable import iov

final class VehicleBodyModel3dFlowIntegrationTests: XCTestCase {

    private let vehicleId = "CR037-VEH"
    private var directory: URL!
    private var service: RealVehicleBodyModel3dService!
    private var model: VehicleModel!
    private var intent: VehicleIntent!
    private var payloadModel3dId = "M3D-1"

    override func setUpWithError() throws {
        try super.setUpWithError()
        directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("Model3dFlow-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)

        AuthEnvironment.shared.sessionRepository.clearSession()
        try? AuthEnvironment.shared.sessionRepository.saveSession(makeSession())
        AppGlobalState.shared.refreshLoginStatus()
        StubURLProtocol.reset()
        clearVehicle()
        VehicleManager.shared.add(seed: VehicleSeed(orderNum: vehicleId,
                                                    type: .ACTIVATED,
                                                    subState: 650,
                                                    displayName: "CR037",
                                                    vin: "LSGJA52U1NH000001",
                                                    imageUrl: nil,
                                                    locator: VehicleBodyLocator(configurationCode: "CFG-3D")))
        VehicleManager.shared.setCurrentVehicleId(id: vehicleId)

        let deps = makeStubbedDependencies()
        service = RealVehicleBodyModel3dService(api: deps.vehicleBodyAPI,
                                                cache: VehicleBodyModel3dCache(directory: directory),
                                                downloadFetch: { _, completion in
                                                    completion(.success(Data("integration-usdz".utf8)))
                                                })
        model = VehicleModel()
        intent = VehicleIntent(model: model,
                               bodyModel3dService: service,
                               bindingService: RealVehicleBindingService(api: deps.vehicleBindingAPI))
    }

    override func tearDownWithError() throws {
        clearVehicle()
        StubURLProtocol.reset()
        AuthEnvironment.shared.sessionRepository.clearSession()
        if let directory, FileManager.default.fileExists(atPath: directory.path) {
            try? FileManager.default.removeItem(at: directory)
        }
        try super.tearDownWithError()
    }

    private func clearVehicle() {
        VehicleManager.shared.delete(orderNum: vehicleId)
    }

    private func installStub(resolveCode: String = "000000",
                             resolvePayload: [String: Any]? = nil) {
        let payload = resolvePayload ?? VehicleBodyModel3dDecodingTests.model3dPayload(model3dId: payloadModel3dId)
        StubURLProtocol.handler = { request in
            let path = request.url?.path ?? ""
            if path == "/api/mobile/vehicleBody/v1/models3d/resolve"
                || path.hasPrefix("/api/mobile/vehicleBody/v1/models3d/") {
                return .json(tspEnvelope(code: resolveCode, data: payload))
            }
            if path == "/api/mobile/vehicleBody/v1/resolve" {
                return .json(tspEnvelope(code: "812155"))
            }
            return .json(tspEnvelope(code: "000000"))
        }
    }

    private func waitFor(timeout: TimeInterval = 3, _ condition: @escaping () -> Bool) -> Bool {
        let deadline = Date().addingTimeInterval(timeout)
        while Date() < deadline {
            if condition() { return true }
            RunLoop.current.run(until: Date().addingTimeInterval(0.02))
        }
        return condition()
    }

    private var resolveRequests: [URLRequest] {
        StubURLProtocol.requests.filter { $0.url?.path == "/api/mobile/vehicleBody/v1/models3d/resolve" }
    }

    // MARK: - 全链路

    func testResolveShowsEntryThenDownloadLoadsLocalUsdz() {
        installStub()
        intent.viewOnAppear()

        XCTAssertTrue(waitFor { self.model.bodyModel3dAvailability.isAvailable },
                      "3D 解析成功后应可用（显示入口）")
        XCTAssertEqual(resolveRequests.count, 1)
        XCTAssertEqual(resolveRequests.first?.httpMethod, "POST")
        XCTAssertEqual(resolveRequests.first?.avatarTestJSONBody()?["configurationCode"] as? String, "CFG-3D")

        intent.onTapBodyModel3d()

        XCTAssertTrue(model.showBodyModel3d, "点击入口应打开全屏 3D 查看页")
        XCTAssertTrue(waitFor {
            if case .loaded = self.model.bodyModel3dDownloadState { return true }
            return false
        }, "下载完成应进入 loaded(localURL)")
        guard case let .loaded(fileURL) = model.bodyModel3dDownloadState else {
            return XCTFail("应为 loaded")
        }
        XCTAssertTrue(fileURL.isFileURL)
        XCTAssertTrue(FileManager.default.fileExists(atPath: fileURL.path))
        XCTAssertEqual(try? Data(contentsOf: fileURL), Data("integration-usdz".utf8))

        intent.onDismissBodyModel3d()
        XCTAssertFalse(model.showBodyModel3d)
        XCTAssertEqual(model.bodyModel3dDownloadState, .idle)
    }

    func testResolveBusinessCodeHidesEntryWithoutCrash() {
        installStub(resolveCode: "812159")
        intent.viewOnAppear()

        XCTAssertTrue(waitFor { self.resolveRequests.count == 1 })
        XCTAssertTrue(waitFor { !self.model.bodyModel3dAvailability.isAvailable })
        XCTAssertEqual(model.bodyModel3dAvailability, .unavailable)

        intent.onTapBodyModel3d()
        XCTAssertFalse(model.showBodyModel3d, "不可用时点击不得打开 3D 页")
        XCTAssertEqual(model.bodyModel3dDownloadState, .idle)
    }

    func testResolveOnlyGlbHidesEntry() {
        let payload = VehicleBodyModel3dDecodingTests.model3dPayload(includeUsdz: false)
        installStub(resolvePayload: payload)
        intent.viewOnAppear()

        XCTAssertTrue(waitFor { self.resolveRequests.count == 1 })
        XCTAssertTrue(waitFor { !self.model.bodyModel3dAvailability.isAvailable })
        XCTAssertEqual(model.bodyModel3dAvailability, .unavailable)
    }

    func test2DBodyImageFailureDoesNotBlock3DResolve() {
        // 2D 车体图返回 812155（fallback），3D resolve 仍应独立成功
        installStub()
        intent.viewOnAppear()

        XCTAssertTrue(waitFor { self.model.bodyModel3dAvailability.isAvailable })
        XCTAssertTrue(waitFor { self.model.bodyImageState == .fallback },
                      "2D 车体图失败与 3D 解析互不影响")
    }

    // MARK: - 上下文隔离与迟到响应

    func testSwitchVehicleResetsModel3dStateAndDropsStaleResponses() {
        installStub()
        intent.viewOnAppear()
        XCTAssertTrue(waitFor { self.model.bodyModel3dAvailability.isAvailable })
        intent.onTapBodyModel3d()
        XCTAssertTrue(waitFor {
            if case .loaded = self.model.bodyModel3dDownloadState { return true }
            return false
        })
        XCTAssertTrue(model.showBodyModel3d)

        // 切换到另一辆定位不同的车：3D 状态必须清空并关闭全屏页
        let secondId = "CR037-VEH-2"
        VehicleManager.shared.delete(orderNum: secondId)
        VehicleManager.shared.add(seed: VehicleSeed(orderNum: secondId,
                                                    type: .ACTIVATED,
                                                    subState: 650,
                                                    displayName: "CR037-2",
                                                    vin: "LSGJA52U1NH000002",
                                                    imageUrl: nil,
                                                    locator: VehicleBodyLocator(configurationCode: "CFG-3D-2")))
        VehicleManager.shared.setCurrentVehicleId(id: secondId)
        installStub(resolveCode: "812159")
        // 模拟页面上下文重新评估（真实场景由 vehicleManager.revision 变更触发）
        intent.viewOnAppear()

        XCTAssertFalse(model.showBodyModel3d, "切车必须关闭 3D 页并重置状态")
        XCTAssertEqual(model.bodyModel3dDownloadState, .idle)
        XCTAssertTrue(waitFor { !self.model.bodyModel3dAvailability.isAvailable })
        VehicleManager.shared.delete(orderNum: secondId)
    }

    // MARK: - Model 状态纪律

    func testModelIgnoresStaleContextUpdatesAndResetsOnSetContext() {
        let model = VehicleModel()
        let context = VehiclePageContext(accountId: "A-1", vehicleId: "V-1", vin: nil)
        let stale = VehiclePageContext(accountId: "A-1", vehicleId: "V-0", vin: nil)
        model.setContext(context)

        let asset = BodyModel3dAsset(model3dId: "M3D-1",
                                     version: 3,
                                     sha256: "sha",
                                     usdzDownloadUrl: "https://cdn.example.com/m.usdz",
                                     downloadExpiresAt: nil,
                                     contentType: nil,
                                     sizeBytes: nil)
        model.updateBodyModel3dAvailability(.available(asset), context: context)
        XCTAssertTrue(model.bodyModel3dAvailability.isAvailable)

        // 旧上下文（迟到响应）不得覆盖当前状态
        model.updateBodyModel3dAvailability(.unavailable, context: stale)
        XCTAssertTrue(model.bodyModel3dAvailability.isAvailable)
        model.updateBodyModel3dDownloadState(.error, context: stale)
        XCTAssertEqual(model.bodyModel3dDownloadState, .idle)

        model.updateBodyModel3dDownloadState(.loaded(URL(fileURLWithPath: "/tmp/a.usdz")), context: context)
        XCTAssertEqual(model.bodyModel3dDownloadState, .loaded(URL(fileURLWithPath: "/tmp/a.usdz")))

        // 不可用状态必须清空下载态
        model.updateBodyModel3dAvailability(.unavailable, context: context)
        XCTAssertEqual(model.bodyModel3dDownloadState, .idle)

        // 切上下文：重置 3D 状态与全屏标记
        model.showBodyModel3d = true
        model.setContext(VehiclePageContext(accountId: "A-1", vehicleId: "V-2", vin: nil))
        XCTAssertEqual(model.bodyModel3dAvailability, .unavailable)
        XCTAssertEqual(model.bodyModel3dDownloadState, .idle)
        XCTAssertFalse(model.showBodyModel3d)
    }
}
