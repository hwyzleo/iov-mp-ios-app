//
//  VehicleBodyModel3dDecodingTests.swift
//  iovTests
//
//  Created by CR IOS-APP-DSN-CR-037 on 2026/12/23.
//
//  TC-037-1：3D 车模 DTO 解码、容错、定位入参、资产映射与缓存键。
//

import XCTest
@testable import iov

final class VehicleBodyModel3dDecodingTests: XCTestCase {

    static func model3dPayload(model3dId: String = "M3D-1",
                               status: String = "ACTIVE",
                               version: Any = 3,
                               usdzUrl: String? = "https://cdn.example.com/models/m.usdz",
                               usdzSha: String? = "usdz-sha-1",
                               usdzExpiresAt: Any? = 1_900_000_000_000,
                               includeUsdz: Bool = true) -> [String: Any] {
        var payload: [String: Any] = [
            "model3dId": model3dId,
            "modelCode": "MODEL-1",
            "variantCode": "VARIANT_A",
            "bodyColorOptionCode": "COLOR-1",
            "status": status,
            "version": version,
            "updatedAt": "2026-12-23T02:17:00.000+00:00",
            "glb": [
                "contentType": "model/gltf-binary",
                "sizeBytes": 1024,
                "sha256": "glb-sha-1",
                "downloadUrl": "https://cdn.example.com/models/m.glb",
                "downloadExpiresAt": 1_900_000_000_000
            ]
        ]
        if includeUsdz {
            payload["usdz"] = [
                "contentType": "model/vnd.usdz+zip",
                "sizeBytes": 2048,
                "sha256": usdzSha as Any,
                "downloadUrl": usdzUrl as Any,
                "downloadExpiresAt": usdzExpiresAt as Any
            ]
        }
        return payload
    }

    // MARK: - DTO 解码

    func testDecodesFullPayload() throws {
        let data = try JSONSerialization.data(withJSONObject: Self.model3dPayload())
        let bean = try TspManager.makeDecoder().decode(VehicleBodyModel3dBean.self, from: data)

        XCTAssertEqual(bean.model3dId, "M3D-1")
        XCTAssertEqual(bean.modelCode, "MODEL-1")
        XCTAssertEqual(bean.variantCode, "VARIANT_A")
        XCTAssertEqual(bean.bodyColorOptionCode, "COLOR-1")
        XCTAssertEqual(bean.status, "ACTIVE")
        XCTAssertEqual(bean.version, 3)
        XCTAssertNotNil(bean.updatedAt)
        XCTAssertEqual(bean.updatedAt?.timeIntervalSince1970,
                       TspManager.parseTimestamp(from: "2026-12-23T02:17:00.000+00:00")?.timeIntervalSince1970)
        XCTAssertEqual(bean.glb?.contentType, "model/gltf-binary")
        XCTAssertEqual(bean.glb?.sizeBytes, 1024)
        XCTAssertEqual(bean.glb?.sha256, "glb-sha-1")
        XCTAssertEqual(bean.glb?.downloadUrl, "https://cdn.example.com/models/m.glb")
        XCTAssertNotNil(bean.glb?.downloadExpiresAt)
        XCTAssertEqual(bean.usdz?.sha256, "usdz-sha-1")
        XCTAssertEqual(bean.usdz?.sizeBytes, 2048)
        XCTAssertNotNil(bean.usdz?.downloadExpiresAt)
    }

    func testDecodesNumericFieldsSentAsStrings() throws {
        let payload = Self.model3dPayload(version: "7", usdzExpiresAt: "1900000000000")
        let data = try JSONSerialization.data(withJSONObject: payload)
        let bean = try TspManager.makeDecoder().decode(VehicleBodyModel3dBean.self, from: data)

        XCTAssertEqual(bean.version, 7)
        XCTAssertNotNil(bean.usdz?.downloadExpiresAt)
        XCTAssertEqual(bean.usdz?.downloadExpiresAt?.timeIntervalSince1970, 1_900_000_000)
    }

    func testMissingAndNullFieldsDecodeToNilWithoutThrowing() throws {
        let json = """
        {
          "model3dId": null,
          "modelCode": null,
          "status": null,
          "version": null,
          "updatedAt": null,
          "glb": null,
          "usdz": null
        }
        """
        let bean = try JSONDecoder().decode(VehicleBodyModel3dBean.self, from: Data(json.utf8))
        XCTAssertNil(bean.model3dId)
        XCTAssertNil(bean.modelCode)
        XCTAssertNil(bean.status)
        XCTAssertNil(bean.version)
        XCTAssertNil(bean.updatedAt)
        XCTAssertNil(bean.glb)
        XCTAssertNil(bean.usdz)

        let empty = try JSONDecoder().decode(VehicleBodyModel3dBean.self, from: Data("{}".utf8))
        XCTAssertNil(empty.model3dId)
        XCTAssertNil(empty.usdz)
    }

    func testOnlyGlbDecodesWithoutUsdz() throws {
        let payload = Self.model3dPayload(includeUsdz: false)
        let data = try JSONSerialization.data(withJSONObject: payload)
        let bean = try TspManager.makeDecoder().decode(VehicleBodyModel3dBean.self, from: data)
        XCTAssertNotNil(bean.glb)
        XCTAssertNil(bean.usdz)
    }

    // MARK: - 资产映射与降级

    func testMapperBuildsAssetFromActiveUsdz() throws {
        let data = try JSONSerialization.data(withJSONObject: Self.model3dPayload())
        let bean = try TspManager.makeDecoder().decode(VehicleBodyModel3dBean.self, from: data)
        let asset = try XCTUnwrap(BodyModel3dAssetMapper.asset(from: bean))

        XCTAssertEqual(asset.model3dId, "M3D-1")
        XCTAssertEqual(asset.version, 3)
        XCTAssertEqual(asset.sha256, "usdz-sha-1")
        XCTAssertEqual(asset.usdzDownloadUrl, "https://cdn.example.com/models/m.usdz")
        XCTAssertEqual(asset.contentType, "model/vnd.usdz+zip")
        XCTAssertEqual(asset.sizeBytes, 2048)
        XCTAssertNotNil(asset.downloadExpiresAt)
    }

    func testMapperRequiresActiveAndUsdz() throws {
        func decode(_ payload: [String: Any]) throws -> VehicleBodyModel3dBean {
            let data = try JSONSerialization.data(withJSONObject: payload)
            return try TspManager.makeDecoder().decode(VehicleBodyModel3dBean.self, from: data)
        }

        XCTAssertNil(BodyModel3dAssetMapper.asset(from: try decode(Self.model3dPayload(status: "INACTIVE"))),
                     "非 ACTIVE 一律不可用")
        XCTAssertNil(BodyModel3dAssetMapper.asset(from: try decode(Self.model3dPayload(status: "DRAFT"))),
                     "DRAFT 不可用")
        XCTAssertNil(BodyModel3dAssetMapper.asset(from: try decode(Self.model3dPayload(includeUsdz: false))),
                     "仅 glb（无 usdz）不可用")
        XCTAssertNil(BodyModel3dAssetMapper.asset(from: try decode(Self.model3dPayload(usdzUrl: "file:///tmp/a.usdz"))),
                     "非 http(s) 地址不可用")
        XCTAssertNil(BodyModel3dAssetMapper.asset(from: try decode(Self.model3dPayload(usdzUrl: nil))),
                     "空下载地址不可用")
        XCTAssertNil(BodyModel3dAssetMapper.asset(from: try decode(Self.model3dPayload(usdzSha: nil))),
                     "缺 sha256 不可缓存 → 不可用")
        XCTAssertNil(BodyModel3dAssetMapper.asset(from: try decode(Self.model3dPayload(model3dId: " "))),
                     "空白 model3dId 不可用")
    }

    // MARK: - 定位优先级（复用 CR-021）

    func testModel3dRequestUsesConfigurationCodeOnly() {
        let locator = VehicleBodyLocator(configurationCode: "CFG-1",
                                         modelCode: "MODEL-1",
                                         variantCode: "VAR-A",
                                         optionCodes: ["OC1"],
                                         bodyColorOptionCode: "COLOR-1")
        let request = locator.model3dRequest
        XCTAssertEqual(request?.keys.map { $0 }.sorted(), ["configurationCode"])
        XCTAssertEqual(request?["configurationCode"] as? String, "CFG-1")
    }

    func testModel3dRequestUsesExplicitDimensionsWithoutOptionCodes() {
        let locator = VehicleBodyLocator(modelCode: "MODEL-1",
                                         variantCode: "VAR-A",
                                         optionCodes: ["OC1"],
                                         bodyColorOptionCode: "COLOR-1")
        let request = locator.model3dRequest
        XCTAssertEqual(request?.keys.map { $0 }.sorted(),
                       ["bodyColorOptionCode", "modelCode", "variantCode"])
        XCTAssertNil(request?["optionCodes"], "mobile 3D 契约不接收 CR-021 的 optionCodes")
    }

    func testModel3dRequestIsNilWhenLocatorInsufficient() {
        XCTAssertNil(VehicleBodyLocator.empty.model3dRequest)
        XCTAssertNil(VehicleBodyLocator(modelCode: "MODEL-1").model3dRequest,
                     "只有 modelCode 缺 bodyColorOptionCode 时不满足显式路径")
        XCTAssertNil(VehicleBodyLocator(bodyColorOptionCode: "COLOR-1").model3dRequest)
    }

    // MARK: - 缓存键

    func testCacheKeyUsesIdVersionShaAndNotDownloadUrl() {
        let key = VehicleBodyModel3dCache.cacheKey(model3dId: "M3D-1", version: 3, sha256: "abc")
        XCTAssertEqual(key, "model3d-M3D-1-3-abc")
        XCTAssertNil(VehicleBodyModel3dCache.cacheKey(model3dId: nil, version: 3, sha256: "abc"))
        XCTAssertNil(VehicleBodyModel3dCache.cacheKey(model3dId: "M3D-1", version: nil, sha256: "abc"))
        XCTAssertNil(VehicleBodyModel3dCache.cacheKey(model3dId: "M3D-1", version: 3, sha256: " "))
        XCTAssertFalse(key?.contains("http") ?? true)
        XCTAssertFalse(key?.contains("?") ?? true)
    }

    func testCacheStoresAndHitsByKey() throws {
        let directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("Model3dCache-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: directory) }
        let cache = VehicleBodyModel3dCache(directory: directory)
        let key = try XCTUnwrap(VehicleBodyModel3dCache.cacheKey(model3dId: "M3D-1", version: 3, sha256: "abc"))

        XCTAssertNil(cache.cachedFileURL(forKey: key))
        let stored = cache.store(data: Data("usdz-data".utf8), forKey: key)
        XCTAssertNotNil(stored)
        XCTAssertEqual(cache.cachedFileURL(forKey: key), stored)
        XCTAssertEqual(try Data(contentsOf: try XCTUnwrap(stored)), Data("usdz-data".utf8))
        XCTAssertNil(cache.store(data: Data(), forKey: key), "空数据不写入缓存")
    }

    // MARK: - 模型 up 轴校正（MDM 上传 USDZ 为 Z-up）

    func testOrientationCorrectionKeepsYUpAndMapsZUpToWorldY() {
        // 已为 Y-up（bundled：长度 X 4.97 / 高度 Y 1.91 / 宽度 Z 2.27）
        let yUp = VehicleModel3dOrientation.correctionEuler(
            min: SIMD3<Float>(-2.525, -0.002, -1.135),
            max: SIMD3<Float>(2.445, 1.911, 1.135))
        XCTAssertEqual(yUp, .zero, "已正确的 Y-up 模型不得被旋转")

        // MDM 实际上传（Blender upAxis=Z：长度 X 4.97 / 宽度 Y 2.27 / 高度 Z 1.91）
        let zUp = VehicleModel3dOrientation.correctionEuler(
            min: SIMD3<Float>(-2.525, -1.135, -0.002),
            max: SIMD3<Float>(2.445, 1.135, 1.911))
        XCTAssertEqual(zUp.x, -Float.pi / 2, accuracy: 0.0001, "+Z up → 绕 X -90° 映射到 +Y")
        XCTAssertEqual(zUp.y, 0)
        XCTAssertEqual(zUp.z, 0)

        // X-up 模型
        let xUp = VehicleModel3dOrientation.correctionEuler(
            min: SIMD3<Float>(-0.5, -1, -2),
            max: SIMD3<Float>(0.5, 1, 2))
        XCTAssertEqual(xUp.z, Float.pi / 2, accuracy: 0.0001)
        XCTAssertEqual(xUp.x, 0)
    }
}
