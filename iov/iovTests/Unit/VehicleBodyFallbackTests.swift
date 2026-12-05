//
//  VehicleBodyFallbackTests.swift
//  iovTests
//
//  Created by CR IOS-APP-DSN-CR-021 on 2026/12/5.
//
//  TC-021-3 降级矩阵（IOS-APP-DSN-CR-021 §29.6 / §29.10）
//  任何失败（网络 / 非 000000 业务码 / 空清单 / 无可用资产 / 图片非法）一律 `.fallback`，绝不抛错；
//  c 路径（定位不足）零请求。
//

import XCTest
@testable import iov

final class VehicleBodyFallbackTests: XCTestCase {

    private var directory: URL!

    override func setUpWithError() throws {
        try super.setUpWithError()
        directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("VehicleBodyFallbackTests-" + UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws {
        if let directory, FileManager.default.fileExists(atPath: directory.path) {
            try? FileManager.default.removeItem(at: directory)
        }
        try super.tearDownWithError()
    }

    private var locator: VehicleBodyLocator {
        VehicleBodyLocator(configurationCode: "CFG-1")
    }

    private func makeService(fetch: @escaping RealVehicleBodyService.Fetch) -> RealVehicleBodyService {
        return RealVehicleBodyService(cache: VehicleBodyCache(directory: directory), fetch: fetch)
    }

    private func resolve(_ service: RealVehicleBodyService,
                         locator: VehicleBodyLocator? = nil) -> BodyImageResult {
        let expected = expectation(description: "resolve")
        var output: BodyImageResult = .fallback
        service.resolveBodyRender(vehicle: locator ?? self.locator, vehicleId: "V-1") { result in
            output = result
            expected.fulfill()
        }
        wait(for: [expected], timeout: 5)
        return output
    }

    private func response(code: String,
                          data: VehicleBodyResolveResponse?) -> TspResponse<VehicleBodyResolveResponse> {
        return TspResponse<VehicleBodyResolveResponse>(code: code, data: data)
    }

    private func manifest(assets: [VehicleBodyAsset]) -> VehicleBodyResolveResponse {
        return VehicleBodyResolveResponse(
            packageInfo: VehicleBodyPackageInfo(packageId: "PKG-1",
                                                packageVersion: 7,
                                                sha256: "sha-package"),
            manifest: VehicleBodyManifest(schemaVersion: 2, assets: assets)
        )
    }

    private func renderableAsset(id: Int64 = 11,
                                 url: String = "https://img.example.com/11.png") -> VehicleBodyAsset {
        return VehicleBodyAsset(assetId: id,
                                viewCode: "MAIN",
                                stateCode: "NORMAL",
                                assetRole: "FULL_IMAGE",
                                imageUrl: url)
    }

    // MARK: - 失败路径

    func testNetworkFailureFallsBack() {
        let service = makeService { _, completion in
            completion(.failure(URLError(.notConnectedToInternet)))
        }
        XCTAssertEqual(resolve(service), .fallback)
    }

    func testBusinessCodesFallBack() {
        for code in ["812151", "812154", "812155", "812146"] {
            let service = makeService { _, completion in
                completion(.success(self.response(code: code, data: nil)))
            }
            XCTAssertEqual(resolve(service), .fallback, "业务码 \(code) 必须回退")
        }
    }

    /// 设计文本写的成功码是 `"0"`，而 MDM 实际返回 `"000000"`：两者必须区分，避免把成功判成失败
    func testSuccessCodeIs000000NotZeroString() {
        let service = makeService { _, completion in
            completion(.success(self.response(code: "0", data: self.manifest(assets: [self.renderableAsset()]))))
        }
        XCTAssertEqual(resolve(service), .fallback, "`0` 不是 MDM 成功码，必须按非成功处理")

        let okService = makeService { _, completion in
            completion(.success(self.response(code: "000000", data: self.manifest(assets: [self.renderableAsset()]))))
        }
        XCTAssertEqual(resolve(okService), .loaded("https://img.example.com/11.png"))
    }

    func testSuccessWithoutDataOrAssetsFallsBack() {
        let nilData = makeService { _, completion in
            completion(.success(self.response(code: "000000", data: nil)))
        }
        XCTAssertEqual(resolve(nilData), .fallback)

        let emptyAssets = makeService { _, completion in
            completion(.success(self.response(code: "000000", data: self.manifest(assets: []))))
        }
        XCTAssertEqual(resolve(emptyAssets), .fallback)

        let nilManifest = makeService { _, completion in
            completion(.success(self.response(code: "000000", data: VehicleBodyResolveResponse())))
        }
        XCTAssertEqual(resolve(nilManifest), .fallback)
    }

    func testNoSelectableAssetOrInvalidImageUrlFallsBack() {
        let overlayOnly = makeService { _, completion in
            let overlay = VehicleBodyAsset(assetId: 1,
                                           viewCode: "MAIN",
                                           stateCode: "NORMAL",
                                           assetRole: "OVERLAY",
                                           imageUrl: "https://img.example.com/overlay.png")
            completion(.success(self.response(code: "000000", data: self.manifest(assets: [overlay]))))
        }
        XCTAssertEqual(resolve(overlayOnly), .fallback)

        let invalidUrl = makeService { _, completion in
            completion(.success(self.response(code: "000000",
                                              data: self.manifest(assets: [self.renderableAsset(url: "/in-package/main.png")]))))
        }
        XCTAssertEqual(resolve(invalidUrl), .fallback, "包内路径/相对路径不得作为图片地址")
    }

    // MARK: - c 路径

    func testUnresolvableLocatorSendsNoRequest() {
        var fetchCount = 0
        let service = makeService { _, completion in
            fetchCount += 1
            completion(.failure(URLError(.badURL)))
        }
        let result = resolve(service, locator: VehicleBodyLocator(modelCode: "MODEL-1"))
        XCTAssertEqual(result, .fallback)
        XCTAssertEqual(fetchCount, 0, "定位不足时不得发请求")
    }

    // MARK: - 成功路径写缓存

    func testSuccessStoresManifestAndServesCache() {
        let cache = VehicleBodyCache(directory: directory)
        let service = RealVehicleBodyService(cache: cache) { _, completion in
            completion(.success(self.response(code: "000000", data: self.manifest(assets: [self.renderableAsset()]))))
        }
        XCTAssertEqual(resolve(service), .loaded("https://img.example.com/11.png"))

        let cached = expectation(description: "cached")
        var cachedUrl: String?
        service.cachedBodyImage(for: "V-1", locator: locator) { url in
            cachedUrl = url
            cached.fulfill()
        }
        wait(for: [cached], timeout: 5)
        XCTAssertEqual(cachedUrl, "https://img.example.com/11.png")
    }

    func testCacheIsNotUsedWhenLocatorSignatureDiffers() {
        let cache = VehicleBodyCache(directory: directory)
        let service = RealVehicleBodyService(cache: cache) { _, completion in
            completion(.success(self.response(code: "000000", data: self.manifest(assets: [self.renderableAsset()]))))
        }
        _ = resolve(service)

        let mismatch = expectation(description: "mismatch")
        var cachedUrl: String?
        service.cachedBodyImage(for: "V-1", locator: VehicleBodyLocator(configurationCode: "CFG-2")) { url in
            cachedUrl = url
            mismatch.fulfill()
        }
        wait(for: [mismatch], timeout: 5)
        XCTAssertNil(cachedUrl, "定位变化后旧清单不得复用")
    }
}
