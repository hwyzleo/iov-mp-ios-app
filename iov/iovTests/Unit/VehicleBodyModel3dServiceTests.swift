//
//  VehicleBodyModel3dServiceTests.swift
//  iovTests
//
//  Created by CR IOS-APP-DSN-CR-037 on 2026/12/23.
//
//  TC-037-3：3D 服务层（定位优先级、解析降级、usdz 缓存与凭证失效重签、下载失败处理）。
//

import XCTest
@testable import iov

final class VehicleBodyModel3dServiceTests: XCTestCase {

    private var directory: URL!

    override func setUpWithError() throws {
        try super.setUpWithError()
        directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("VehicleModel3dService-\(UUID().uuidString)", isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws {
        if let directory, FileManager.default.fileExists(atPath: directory.path) {
            try? FileManager.default.removeItem(at: directory)
        }
        try super.tearDownWithError()
    }

    private func makeCache() -> VehicleBodyModel3dCache {
        return VehicleBodyModel3dCache(directory: directory)
    }

    private func makeBean(usdzUrl: String = "https://cdn.example.com/models/m.usdz",
                          sha: String = "usdz-sha-1",
                          version: Int64 = 3,
                          expiresAt: Date? = Date().addingTimeInterval(600),
                          status: String = "ACTIVE",
                          includeUsdz: Bool = true) -> VehicleBodyModel3dBean {
        let file = VehicleBodyModel3dFileView(contentType: "model/vnd.usdz+zip",
                                              sizeBytes: 2048,
                                              sha256: sha,
                                              downloadUrl: usdzUrl,
                                              downloadExpiresAt: expiresAt)
        return VehicleBodyModel3dBean(model3dId: "M3D-1",
                                      modelCode: "MODEL-1",
                                      variantCode: "VARIANT_A",
                                      bodyColorOptionCode: "COLOR-1",
                                      status: status,
                                      version: version,
                                      updatedAt: Date(),
                                      glb: VehicleBodyModel3dFileView(contentType: "model/gltf-binary",
                                                                      sizeBytes: 1024,
                                                                      sha256: "glb-sha-1",
                                                                      downloadUrl: "https://cdn.example.com/models/m.glb",
                                                                      downloadExpiresAt: expiresAt),
                                      usdz: includeUsdz ? file : nil)
    }

    private func makeService(
        cache: VehicleBodyModel3dCache,
        now: @escaping () -> Date = Date.init,
        resolve: @escaping RealVehicleBodyModel3dService.ResolveFetch,
        reissue: @escaping RealVehicleBodyModel3dService.ReissueFetch = { _, completion in
            completion(.success(TspResponse(code: "000000", data: nil)))
        },
        download: @escaping RealVehicleBodyModel3dService.DownloadFetch = { _, completion in
            completion(.success(Data("usdz-data".utf8)))
        }
    ) -> RealVehicleBodyModel3dService {
        return RealVehicleBodyModel3dService(cache: cache,
                                             now: now,
                                             resolveFetch: resolve,
                                             reissueFetch: reissue,
                                             downloadFetch: download)
    }

    // MARK: - 解析

    func testResolveReturnsAvailableWhenActiveUsdzPresent() {
        let cache = makeCache()
        var resolveCalls = 0
        let service = makeService(cache: cache, resolve: { locator, completion in
            resolveCalls += 1
            XCTAssertEqual(locator.model3dRequest?["configurationCode"] as? String, "CFG-1")
            completion(.success(TspResponse(code: "000000", data: self.makeBean())))
        })
        let locator = VehicleBodyLocator(configurationCode: "CFG-1")

        var availability: BodyModel3dAvailability?
        service.resolveAvailability(vehicle: locator) { availability = $0 }

        waitUntil(timeout: 1) { availability != nil }
        XCTAssertEqual(resolveCalls, 1)
        guard case let .available(asset)? = availability else {
            return XCTFail("应可用")
        }
        XCTAssertEqual(asset.model3dId, "M3D-1")
        XCTAssertEqual(asset.version, 3)
        XCTAssertEqual(asset.sha256, "usdz-sha-1")
        XCTAssertEqual(asset.usdzDownloadUrl, "https://cdn.example.com/models/m.usdz")
    }

    func testResolveInsufficientLocatorSendsNoRequest() {
        let cache = makeCache()
        var resolveCalls = 0
        let service = makeService(cache: cache, resolve: { _, completion in
            resolveCalls += 1
            completion(.success(TspResponse(code: "000000", data: self.makeBean())))
        })

        var availability: BodyModel3dAvailability?
        service.resolveAvailability(vehicle: .empty) { availability = $0 }
        waitUntil(timeout: 1) { availability != nil }

        XCTAssertEqual(resolveCalls, 0)
        XCTAssertEqual(availability, .unavailable)
    }

    func testResolveFailureAndBusinessCodesMapToUnavailable() {
        let locator = VehicleBodyLocator(configurationCode: "CFG-1")
        let cases: [(String, Result<TspResponse<VehicleBodyModel3dBean>, Error>)] = [
            ("网络失败", .failure(NSError(domain: "test", code: -1))),
            ("812159", .success(TspResponse(code: "812159", data: nil))),
            ("812161", .success(TspResponse(code: "812161", data: nil))),
            ("812162", .success(TspResponse(code: "812162", data: nil))),
            ("812154", .success(TspResponse(code: "812154", data: nil))),
            ("缺 data", .success(TspResponse(code: "000000", data: nil))),
            ("仅 glb", .success(TspResponse(code: "000000", data: makeBeanFromCase(includeUsdz: false)))),
            ("非 ACTIVE", .success(TspResponse(code: "000000", data: makeBeanFromCase(status: "INACTIVE")))),
            ("非法 usdz 地址", .success(TspResponse(code: "000000", data: makeBeanFromCase(usdzUrl: "file:///tmp/a.usdz"))))
        ]

        for (name, result) in cases {
            let service = makeService(cache: makeCache(), resolve: { _, completion in completion(result) })
            var availability: BodyModel3dAvailability?
            service.resolveAvailability(vehicle: locator) { availability = $0 }
            waitUntil(timeout: 1, description: name) { availability != nil }
            XCTAssertEqual(availability, .unavailable, "\(name) 必须降级为 unavailable")
        }
    }

    private func makeBeanFromCase(usdzUrl: String = "https://cdn.example.com/models/m.usdz",
                                  status: String = "ACTIVE",
                                  includeUsdz: Bool = true) -> VehicleBodyModel3dBean {
        return makeBean(usdzUrl: usdzUrl, status: status, includeUsdz: includeUsdz)
    }

    // MARK: - 下载与缓存

    func testDownloadCacheHitSkipsNetwork() throws {
        let cache = makeCache()
        let bean = makeBean()
        let asset = try XCTUnwrap(BodyModel3dAssetMapper.asset(from: bean))
        let key = try XCTUnwrap(VehicleBodyModel3dCache.cacheKey(model3dId: asset.model3dId,
                                                            version: asset.version,
                                                            sha256: asset.sha256))
        let stored = try XCTUnwrap(cache.store(data: Data("cached-usdz".utf8), forKey: key))
        var downloadCalls = 0
        let service = makeService(cache: cache,
                                  resolve: { _, completion in completion(.success(TspResponse(code: "000000", data: bean))) },
                                  download: { _, completion in
                                      downloadCalls += 1
                                      completion(.success(Data("new".utf8)))
                                  })

        var state: BodyModel3dDownloadState?
        service.downloadUsdz(for: .available(asset)) { state = $0 }
        waitUntil(timeout: 1) { state != nil }

        XCTAssertEqual(state, .loaded(stored))
        XCTAssertEqual(downloadCalls, 0, "缓存命中不得重新下载")
    }

    func testDownloadMissWritesCacheAndSecondCallHitsCache() throws {
        let cache = makeCache()
        let asset = try XCTUnwrap(BodyModel3dAssetMapper.asset(from: makeBean()))
        var downloadCalls = 0
        let service = makeService(cache: cache,
                                  resolve: { _, completion in completion(.success(TspResponse(code: "000000", data: nil))) },
                                  download: { url, completion in
                                      downloadCalls += 1
                                      XCTAssertEqual(url.absoluteString, asset.usdzDownloadUrl)
                                      completion(.success(Data("usdz-bytes".utf8)))
                                  })

        var state: BodyModel3dDownloadState?
        service.downloadUsdz(for: .available(asset)) { state = $0 }
        waitUntil(timeout: 1) { state != nil }

        guard case let .loaded(fileURL)? = state else {
            return XCTFail("应 loaded")
        }
        XCTAssertTrue(FileManager.default.fileExists(atPath: fileURL.path))
        XCTAssertEqual(try Data(contentsOf: fileURL), Data("usdz-bytes".utf8))
        XCTAssertTrue(fileURL.lastPathComponent.hasPrefix("model3d-M3D-1-3-usdz-sha-1"))
        XCTAssertEqual(downloadCalls, 1)

        var second: BodyModel3dDownloadState?
        service.downloadUsdz(for: .available(asset)) { second = $0 }
        waitUntil(timeout: 1) { second != nil }
        XCTAssertEqual(second, .loaded(fileURL))
        XCTAssertEqual(downloadCalls, 1, "第二次必须命中缓存")
    }

    func testExpiredDownloadUrlReissuesBeforeDownload() throws {
        let cache = makeCache()
        let expired = try XCTUnwrap(BodyModel3dAssetMapper.asset(from: makeBean(expiresAt: Date(timeIntervalSince1970: 1000))))
        let freshBean = makeBean(usdzUrl: "https://cdn.example.com/models/fresh.usdz",
                                 sha: "usdz-sha-fresh",
                                 expiresAt: Date().addingTimeInterval(600))
        var reissueIds: [String] = []
        var downloadUrls: [String] = []
        let service = makeService(cache: cache,
                                  now: { Date(timeIntervalSince1970: 2000) },
                                  resolve: { _, completion in completion(.success(TspResponse(code: "000000", data: nil))) },
                                  reissue: { model3dId, completion in
                                      reissueIds.append(model3dId)
                                      completion(.success(TspResponse(code: "000000", data: freshBean)))
                                  },
                                  download: { url, completion in
                                      downloadUrls.append(url.absoluteString)
                                      completion(.success(Data("fresh-usdz".utf8)))
                                  })

        var state: BodyModel3dDownloadState?
        service.downloadUsdz(for: .available(expired)) { state = $0 }
        waitUntil(timeout: 1) { state != nil }

        XCTAssertEqual(reissueIds, ["M3D-1"])
        XCTAssertEqual(downloadUrls, ["https://cdn.example.com/models/fresh.usdz"],
                       "过期凭证不得先下载旧地址，应直接重签后下载")
        guard case let .loaded(url)? = state else {
            return XCTFail("应 loaded")
        }
        XCTAssertTrue(url.lastPathComponent.hasPrefix("model3d-M3D-1-3-usdz-sha-fresh"))
    }

    func testDownloadFailureReissuesOnceAndRetries() throws {
        let cache = makeCache()
        let asset = try XCTUnwrap(BodyModel3dAssetMapper.asset(from: makeBean(usdzUrl: "https://cdn.example.com/models/old.usdz")))
        let freshBean = makeBean(usdzUrl: "https://cdn.example.com/models/new.usdz",
                                 sha: "usdz-sha-new")
        var reissueCalls = 0
        var downloadUrls: [String] = []
        let service = makeService(cache: cache,
                                  resolve: { _, completion in completion(.success(TspResponse(code: "000000", data: nil))) },
                                  reissue: { model3dId, completion in
                                      reissueCalls += 1
                                      XCTAssertEqual(model3dId, "M3D-1")
                                      completion(.success(TspResponse(code: "000000", data: freshBean)))
                                  },
                                  download: { url, completion in
                                      downloadUrls.append(url.absoluteString)
                                      if downloadUrls.count == 1 {
                                          completion(.failure(VehicleBodyModel3dServiceError.httpStatus(403)))
                                      } else {
                                          completion(.success(Data("retried-usdz".utf8)))
                                      }
                                  })

        var state: BodyModel3dDownloadState?
        service.downloadUsdz(for: .available(asset)) { state = $0 }
        waitUntil(timeout: 1) { state != nil }

        XCTAssertEqual(reissueCalls, 1)
        XCTAssertEqual(downloadUrls, ["https://cdn.example.com/models/old.usdz",
                                      "https://cdn.example.com/models/new.usdz"])
        guard case let .loaded(url)? = state else {
            return XCTFail("重签重下后应 loaded")
        }
        XCTAssertEqual(try Data(contentsOf: url), Data("retried-usdz".utf8))
    }

    func testReissueFailureOrDownloadStillFailingMapsToError() throws {
        let cache = makeCache()
        let asset = try XCTUnwrap(BodyModel3dAssetMapper.asset(from: makeBean()))
        let failingDownload: RealVehicleBodyModel3dService.DownloadFetch = { _, completion in
            completion(.failure(VehicleBodyModel3dServiceError.httpStatus(403)))
        }

        // 重签失败
        let reissueFails = makeService(cache: cache,
                                       resolve: { _, completion in completion(.success(TspResponse(code: "000000", data: nil))) },
                                       reissue: { _, completion in
                                           completion(.success(TspResponse(code: "812159", data: nil)))
                                       },
                                       download: failingDownload)
        var first: BodyModel3dDownloadState?
        reissueFails.downloadUsdz(for: .available(asset)) { first = $0 }
        waitUntil(timeout: 1) { first != nil }
        XCTAssertEqual(first, .error)

        // 重签成功但下载仍失败
        let stillFails = makeService(cache: makeCache(),
                                     resolve: { _, completion in completion(.success(TspResponse(code: "000000", data: nil))) },
                                     reissue: { _, completion in
                                         completion(.success(TspResponse(code: "000000", data: self.makeBean(sha: "other-sha"))))
                                     },
                                     download: failingDownload)
        var second: BodyModel3dDownloadState?
        stillFails.downloadUsdz(for: .available(asset)) { second = $0 }
        waitUntil(timeout: 1) { second != nil }
        XCTAssertEqual(second, .error)
    }

    func testDownloadUnavailableAvailabilityReturnsErrorZeroRequests() {
        let service = makeService(cache: makeCache(),
                                  resolve: { _, completion in completion(.success(TspResponse(code: "000000", data: nil))) })
        var state: BodyModel3dDownloadState?
        service.downloadUsdz(for: .unavailable) { state = $0 }
        waitUntil(timeout: 1) { state != nil }
        XCTAssertEqual(state, .error)
    }
}
