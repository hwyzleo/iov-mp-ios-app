//
//  VehicleBodyModel3dSourceScanTests.swift
//  iovTests
//
//  Created by CR IOS-APP-DSN-CR-037 on 2026/12/23.
//
//  TC-037-5：源码级纪律（默认 2D 图 + 仅 available 显示入口、3D 页 SceneKit 约束、
//  无 mock 成功实现、无写死 bundle usdz、文案双语齐全）。
//

import XCTest
@testable import iov

final class VehicleBodyModel3dSourceScanTests: XCTestCase {

    private var root: URL {
        URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()   // Unit
            .deletingLastPathComponent()   // iovTests
            .deletingLastPathComponent()   // 工程根
            .appendingPathComponent("iov")
    }

    private func source(_ relativePath: String) throws -> String {
        try String(contentsOf: root.appendingPathComponent(relativePath), encoding: .utf8)
    }

    func testVehiclePageRestores2DImageAndShows3DEntryOnlyWhenAvailable() throws {
        let page = try source("Module/Vehicle/Page/VehiclePage.swift")
        XCTAssertTrue(page.contains("vehicleImageArea"))
        XCTAssertTrue(page.contains("VehicleHeroCar(url:"), "默认展示 2D 车体图/营销图")
        XCTAssertFalse(page.contains("VehicleHeroCar3D()\n"), "不得再无条件写死临时 3D 预览")
        XCTAssertTrue(page.contains("if isModel3dAvailable"), "3D 入口必须仅在 available 时渲染")
        XCTAssertTrue(page.contains("bodyModel3dAvailability.isAvailable"))
        XCTAssertTrue(page.contains("onTapBodyModel3d"))
        XCTAssertTrue(page.contains("VehicleModel3dView(downloadState: state.bodyModel3dDownloadState"),
                      "fullScreenCover 接入 3D 全屏查看页")
        XCTAssertTrue(page.contains("if let displayImageUrl, let url = URL(string: displayImageUrl)"),
                      "2D 图不可用但 3D 可用时显示中性占位区")
    }

    func testSceneKitViewUsesLocalUSDFileAndHorizontalOnlyLookAtLock() throws {
        let view = try source("Module/Vehicle/Page/VehicleHeroCar3D.swift")
        XCTAssertTrue(view.contains("let url: URL"))
        XCTAssertTrue(view.contains("SCNScene(url: url"))
        XCTAssertFalse(view.contains("Bundle.main.url(forResource: \"vehicle\""),
                       "不得写死 Bundle 内临时 vehicle.usdz")
        XCTAssertTrue(view.contains("applyUpAxisNormalizationIfNeeded"), "MDM Z-up USDZ 需归一化到 Y-up")
        XCTAssertTrue(view.contains("VehicleModel3dOrientation.correctionEuler"))
        XCTAssertTrue(view.contains("loadQueue.async"), "SceneKit 场景构建必须后台异步，避免转场卡顿")
        XCTAssertTrue(view.contains("scnView.alpha = 0"), "场景挂载后淡入")
        XCTAssertTrue(view.contains("SceneTemplateCache"), "重复打开必须复用内存场景模板，避免每次重读 usdz")
        XCTAssertTrue(view.contains("template.clone()"), "复用模板通过克隆（共享几何/材质）")
        XCTAssertTrue(view.contains("hasCachedModel(for: url)"), "缓存命中路径跳过 loading")
        XCTAssertTrue(view.contains("context.coordinator.loadScene(for: url, into: scnView, onReady: onReady)"),
                      "首次无模板时必须后台异步加载")
        XCTAssertTrue(view.contains("projectionDirection = .horizontal"), "水平视场角固定，竖屏不裁切整车")
        XCTAssertTrue(view.contains("radius / sin(halfFov) * 1.15"), "按包围球半径与视场角自适应取景距离")
        XCTAssertTrue(view.contains("isGimbalLockEnabled = true"))
        XCTAssertTrue(view.contains("worldUp = SCNVector3(0, 1, 0)"))
        XCTAssertTrue(view.contains("gestureRecognizerShouldBegin"), "保留手势代理（任意方向起手均响应）")
        XCTAssertFalse(view.contains("abs(t.x) > abs(t.y)"), "不得按方向判定拒绝起手（否则斜向/竖向起手无反应）")
        XCTAssertTrue(view.contains("translation(in: view).x"), "只消费横向位移，竖向忽略")
        XCTAssertTrue(view.contains("azimuth -= dx * 0.012"))
        XCTAssertTrue(view.contains("private var azimuth: Float = .pi"),
                      "默认加载为车辆侧面视角且车头朝左")
        XCTAssertFalse(view.contains("eulerAngles.y =") && view.contains("handlePinch"),
                       "只允许横向拖动，不实现竖向/缩放交互")
    }

    func testModel3dViewHasLoadingErrorRetryAndClose() throws {
        let view = try source("Module/Vehicle/Page/VehicleModel3dView.swift")
        XCTAssertTrue(view.contains("case .idle, .loading"))
        XCTAssertTrue(view.contains("case .error"))
        XCTAssertTrue(view.contains("onRetry"))
        XCTAssertTrue(view.contains("onClose"))
        XCTAssertTrue(view.contains("VehicleHeroCar3D(url: fileURL, onReady:"))
        XCTAssertTrue(view.contains("L10n.vehicle_model_3d_retry"))
        XCTAssertTrue(view.contains("L10n.vehicle_model_3d_close"))
        XCTAssertTrue(view.contains("VehicleAuroraBackdrop"), "3D 页背景复用流光绸带")
        XCTAssertTrue(view.contains("RadialGradient"), "中心柔光背景")
        XCTAssertTrue(view.contains("AppTheme.colors.heroGroundGlow"), "车底光池效果")
        XCTAssertTrue(view.contains("L10n.vehicle_model_3d_hint"))
        XCTAssertTrue(view.contains("isPresentationSettled"), "转场结束后再挂载 SceneKit / 启动背景动画")
        XCTAssertTrue(view.contains("Task.sleep(nanoseconds: 380_000_000)"))
        XCTAssertTrue(view.contains("if isPresentationSettled"), "无论是否命中模板都等待转场结束再挂载 SceneKit")
        XCTAssertFalse(view.contains("isCached || isPresentationSettled"),
                       "不得在转场动画期间同步挂载 SceneKit（会导致上滑卡顿）")
        XCTAssertTrue(view.contains("if !isSceneRendered"), "场景就绪前展示 loading 浮层")
    }

    func testServiceUsesFileCacheKeyAndReissueWithoutMockSuccess() throws {
        let service = try source("Module/Vehicle/Service/VehicleBodyModel3dService.swift")
        let models = try source("Module/Vehicle/Domain/VehicleBodyModel3dModels.swift")
        XCTAssertFalse(service.contains("MockVehicleBodyModel3dService"))
        XCTAssertFalse(service.contains("FakeVehicleBodyModel3dService"))
        XCTAssertTrue(service.contains("reissueVehicleBodyModel3d"), "凭证失效按 model3dId 重签")
        XCTAssertTrue(models.contains("model3d-\\(model3dId)-\\(version)-\\(sha256)"))
        XCTAssertTrue(models.contains("downloadExpiresAt <= now()") || service.contains("downloadExpiresAt"),
                      "downloadUrl 短期凭证需过期判断")
        let api = try source("Data/Http/API/VehicleBodyAPI.swift")
        XCTAssertTrue(api.contains("/api/mobile/vehicleBody/v1/models3d/resolve"))
        XCTAssertTrue(api.contains("/api/mobile/vehicleBody/v1/models3d/"))
    }

    func testLocalizationKeysExistInBothLanguages() throws {
        let languages = ["zh-Hans.lproj/Localizable.strings", "en.lproj/Localizable.strings"]
        let required = ["vehicle_model_3d_entry", "vehicle_model_3d_title", "vehicle_model_3d_loading",
                        "vehicle_model_3d_error", "vehicle_model_3d_retry", "vehicle_model_3d_close",
                        "vehicle_model_3d_hint"]
        for path in languages {
            let strings = try String(contentsOf: root.deletingLastPathComponent()
                .appendingPathComponent(path), encoding: .utf8)
            for key in required {
                XCTAssertTrue(strings.contains("\"\(key)\""), "\(path) 缺 \(key)")
            }
        }
        let l10n = try source("Theme/L10n.swift")
        for key in required {
            XCTAssertTrue(l10n.contains("LocalizedStringKey(\"\(key)\")"), "L10n 缺 \(key)")
        }
    }
}
