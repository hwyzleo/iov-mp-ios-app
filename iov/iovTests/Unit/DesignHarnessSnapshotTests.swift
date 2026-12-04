//
//  DesignHarnessSnapshotTests.swift
//  iovTests
//
//  临时设计走查工具（IOS-APP-DSN-CR-019 视觉迭代用）：
//  用 ImageRenderer 把 `VehiclePage.Content` 渲染成 PNG，便于在没有导航路径时
//  直接查看爱车页真实排版；不参与功能验收断言。
//

import XCTest
import SwiftUI
@testable import iov

@MainActor
final class DesignHarnessSnapshotTests: XCTestCase {

    func testRenderVehiclePageContent() throws {
        let snapshot = SnapshotFieldPresenter.make(snapshot: Self.sampleSnapshot(),
                                                   capability: RemoteCapabilityGate.resolve(snapshot: nil))
        let content = VehiclePage.Content(intent: StubVehicleIntent(),
                                          imageUrl: nil,
                                          displayState: .bound,
                                          maskedVin: "LSGJA52U1NH****01",
                                          displayName: "IOV 越野版 4WD",
                                          snapshot: snapshot,
                                          onHowToBind: {})

        let renderer = ImageRenderer(content:
            VStack(spacing: AppTheme.layout.spacing) {
                content.vehicleContent()
            }
            .padding(.horizontal, AppTheme.layout.margin)
            .padding(.vertical, 20)
            .frame(width: 393)
            .background(AppTheme.colors.background)
        )
        renderer.scale = 2
        guard let image = renderer.uiImage, let data = image.pngData() else {
            return XCTFail("render failed")
        }
        let url = URL(fileURLWithPath: "/tmp/cr019-vehicle-page.png")
        try data.write(to: url)
        XCTAssertGreaterThan(data.count, 10_000)
    }

    private static func sampleSnapshot() -> VehicleStatusSnapshotDTO {
        let nowMs = Int64(Date().timeIntervalSince1970 * 1000)
        func field(_ code: String, _ value: Any?, _ type: String, _ unit: String?, _ quality: String = "VALID") -> VehicleSnapshotFieldDTO {
            VehicleSnapshotFieldDTO(fieldCode: code,
                                    value: value.map { AnyCodable(value: $0) },
                                    valueType: type,
                                    unit: unit,
                                    quality: quality,
                                    source: "VEHICLE_REPORT",
                                    collectedAt: nowMs - 20_000,
                                    receivedAt: nowMs - 19_000,
                                    expiresAt: nowMs + 40_000,
                                    reasonCode: nil)
        }
        return VehicleStatusSnapshotDTO(
            vin: "LSGJA52U1NH000001",
            snapshotAt: nowMs - 20_000,
            oldestCollectedAt: nowMs - 25_000,
            overallQuality: "FRESH",
            isRealtime: false,
            snapshotVersion: "v1",
            capabilities: VehicleSnapshotCapabilitiesDTO(version: "cap-v2",
                                                        supportedOperations: RemoteOperationType.allCases.map(\.rawValue),
                                                        supportedFields: Array(RemoteControlFieldCatalog.all),
                                                        unsupportedFields: []),
            fields: [
                field("BATTERY_SOC", 78, "INT", "PERCENT"),
                field("EV_RANGE", 512, "DECIMAL", "KILOMETER"),
                field("FUEL_LEVEL_PERCENT", 64, "INT", "PERCENT"),
                field("TOTAL_RANGE", 962, "DECIMAL", "KILOMETER"),
                field("LOCK_STATE", "LOCKED", "ENUM", nil),
                field("CLIMATE_CABIN_TEMP", 23.5, "DECIMAL", "CELSIUS")
            ]
        )
    }
}

// MARK: - 走查用空意图

struct StubVehicleIntent: VehicleIntentProtocol {
    func viewOnAppear() {}
    func onTapScan() {}
    func onScanResult(payload: String) {}
    func onLoginCompleted() {}
    func onLoginCancelled() {}
    func onTapRetryScan() {}
    func onTapScanLogin() {}
    func onTapRescan() {}
    func onDismissLoginHint() {}
    func onScenePhaseChange(isActive: Bool) {}
    func onTapRefreshBinding() {}
    func onConfirmBinding() {}
    func onTapRefreshBindingResult() {}
    func onDismissBindingSheet() {}
    func onDismissScanFailure() {}
    func onVehicleDataChanged() {}
    func onTapOrderDetail() {}
    func onTapLock() {}
    func onTapUnlock() {}
    func onTapWindow(action: VehicleWindowAction) {}
    func onTapFind() {}
    func onTapClimate(action: VehicleClimateAction) {}
    func onTapRefreshSnapshot() {}
    func onTapRefreshOperation() {}
    func onAppBecomeActive() {}
    func onConfirmRemoteControl() {}
    func onCancelRemoteControl() {}
}
