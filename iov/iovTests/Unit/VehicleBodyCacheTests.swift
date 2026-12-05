//
//  VehicleBodyCacheTests.swift
//  iovTests
//
//  Created by CR IOS-APP-DSN-CR-021 on 2026/12/5.
//
//  TC-021-5 清单缓存（IOS-APP-DSN-CR-021 §29.5.3 / §29.12）
//  键 = vehicleBody-{packageId}-{packageVersion}-{sha256}；三元组任一变化即失效；键不含 URL 临时参数；
//  车辆索引按定位签名归属；缓存纳入统计与清理。
//

import XCTest
@testable import iov

final class VehicleBodyCacheTests: XCTestCase {

    private var directory: URL!
    private var cache: VehicleBodyCache!

    private let locator = VehicleBodyLocator(configurationCode: "CFG-1")

    override func setUpWithError() throws {
        try super.setUpWithError()
        directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("VehicleBodyCacheTests-" + UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
        cache = VehicleBodyCache(directory: directory)
    }

    override func tearDownWithError() throws {
        if let directory, FileManager.default.fileExists(atPath: directory.path) {
            try? FileManager.default.removeItem(at: directory)
        }
        cache = nil
        try super.tearDownWithError()
    }

    // MARK: - 键

    func testCacheKeyRequiresAllThreeParts() {
        XCTAssertEqual(VehicleBodyCache.cacheKey(packageId: "PKG-1", packageVersion: 7, sha256: "sha"),
                       "vehicleBody-PKG-1-7-sha")
        XCTAssertNil(VehicleBodyCache.cacheKey(packageId: nil, packageVersion: 7, sha256: "sha"))
        XCTAssertNil(VehicleBodyCache.cacheKey(packageId: "PKG-1", packageVersion: nil, sha256: "sha"))
        XCTAssertNil(VehicleBodyCache.cacheKey(packageId: "PKG-1", packageVersion: 7, sha256: "  "))
    }

    func testCacheKeyContainsNoUrlOrQuery() {
        let key = VehicleBodyCache.cacheKey(packageId: "PKG-1", packageVersion: 7, sha256: "abcdef")!
        XCTAssertFalse(key.contains("http"))
        XCTAssertFalse(key.contains("?"))
        XCTAssertFalse(key.contains("/"))
        XCTAssertTrue(key.hasPrefix("vehicleBody-"))
    }

    func testSafeFileNameStripsUnsafeCharacters() {
        let name = VehicleBodyCache.safeFileName(for: "vehicleBody-PKG/1-7-sha?x=1")
        XCTAssertFalse(name.contains("/"))
        XCTAssertFalse(name.contains("?"))
    }

    // MARK: - 命中 / 失效

    func testStoredManifestIsServedFromIndex() {
        store(packageVersion: 7, sha256: "sha-1", url: "https://img.example.com/a.png")

        XCTAssertEqual(cachedImage(), "https://img.example.com/a.png")
    }

    func testPackageVersionChangeInvalidatesOldKey() {
        XCTAssertNotEqual(VehicleBodyCache.cacheKey(packageId: "PKG-1", packageVersion: 7, sha256: "sha"),
                          VehicleBodyCache.cacheKey(packageId: "PKG-1", packageVersion: 8, sha256: "sha"))
    }

    func testSha256ChangeInvalidatesOldKey() {
        XCTAssertNotEqual(VehicleBodyCache.cacheKey(packageId: "PKG-1", packageVersion: 7, sha256: "sha-1"),
                          VehicleBodyCache.cacheKey(packageId: "PKG-1", packageVersion: 7, sha256: "sha-2"))
    }

    func testReplacingManifestServesLatestImage() {
        store(packageVersion: 7, sha256: "sha-1", url: "https://img.example.com/old.png")
        store(packageVersion: 8, sha256: "sha-2", url: "https://img.example.com/new.png")

        XCTAssertEqual(cachedImage(), "https://img.example.com/new.png")
    }

    func testLocatorSignatureMismatchIsMiss() {
        store(packageVersion: 7, sha256: "sha-1", url: "https://img.example.com/a.png")

        let miss = expectation(description: "miss")
        var url: String?
        cache.cachedBodyImage(for: "V-1", locator: VehicleBodyLocator(configurationCode: "CFG-2")) { value in
            url = value
            miss.fulfill()
        }
        wait(for: [miss], timeout: 5)
        XCTAssertNil(url)
    }

    func testUnknownVehicleIsMiss() {
        store(packageVersion: 7, sha256: "sha-1", url: "https://img.example.com/a.png")

        let miss = expectation(description: "miss")
        var url: String?
        cache.cachedBodyImage(for: "V-2", locator: locator) { value in
            url = value
            miss.fulfill()
        }
        wait(for: [miss], timeout: 5)
        XCTAssertNil(url)
    }

    func testManifestWithoutSelectableAssetIsMiss() {
        let response = VehicleBodyResolveResponse(
            packageInfo: VehicleBodyPackageInfo(packageId: "PKG-1", packageVersion: 7, sha256: "sha-1"),
            manifest: VehicleBodyManifest(schemaVersion: 2, assets: [
                VehicleBodyAsset(assetId: 1, viewCode: "MAIN", stateCode: "NORMAL",
                                 assetRole: "OVERLAY", imageUrl: "https://img.example.com/o.png")
            ])
        )
        let stored = expectation(description: "stored")
        cache.store(response: response, vehicleId: "V-1", locator: locator) { stored.fulfill() }
        wait(for: [stored], timeout: 5)

        XCTAssertNil(cachedImage())
    }

    // MARK: - 同步索引读取（换包判定）

    func testCurrentEntryExposesLatestKeyAndSignature() {
        store(packageVersion: 7, sha256: "sha-1", url: "https://img.example.com/a.png")

        let entry = cache.currentEntry(for: "V-1")
        XCTAssertEqual(entry?.key, "vehicleBody-PKG-1-7-sha-1")
        XCTAssertEqual(entry?.locatorSignature, locator.signature)
        XCTAssertNil(cache.currentEntry(for: "V-2"))
        XCTAssertNil(cache.currentEntry(for: "  "))
    }

    // MARK: - 统计与清理

    func testTotalSizeAndClear() {
        store(packageVersion: 7, sha256: "sha-1", url: "https://img.example.com/a.png")

        let sized = expectation(description: "size")
        var size: UInt = 0
        cache.totalSize { value in
            size = value
            sized.fulfill()
        }
        wait(for: [sized], timeout: 5)
        XCTAssertGreaterThan(size, 0)

        let cleared = expectation(description: "clear")
        cache.clear { cleared.fulfill() }
        wait(for: [cleared], timeout: 5)

        XCTAssertNil(cachedImage())

        let resized = expectation(description: "resize")
        var afterSize: UInt = 1
        cache.totalSize { value in
            afterSize = value
            resized.fulfill()
        }
        wait(for: [resized], timeout: 5)
        XCTAssertEqual(afterSize, 0)
    }

    // MARK: - 帮助

    private func store(packageVersion: Int64, sha256: String, url: String) {
        let response = VehicleBodyResolveResponse(
            packageInfo: VehicleBodyPackageInfo(packageId: "PKG-1",
                                                packageVersion: packageVersion,
                                                sha256: sha256),
            manifest: VehicleBodyManifest(schemaVersion: 2, assets: [
                VehicleBodyAsset(assetId: 11, viewCode: "MAIN", stateCode: "NORMAL",
                                 assetRole: "FULL_IMAGE", imageUrl: url)
            ])
        )
        let stored = expectation(description: "store")
        cache.store(response: response, vehicleId: "V-1", locator: locator) { stored.fulfill() }
        wait(for: [stored], timeout: 5)
    }

    private func cachedImage() -> String? {
        let done = expectation(description: "cached")
        var url: String?
        cache.cachedBodyImage(for: "V-1", locator: locator) { value in
            url = value
            done.fulfill()
        }
        wait(for: [done], timeout: 5)
        return url
    }
}
