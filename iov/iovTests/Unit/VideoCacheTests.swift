//
//  VideoCacheTests.swift
//  iovTests
//
//  Created by CR IOS-APP-DSN-CR-017 on 2026/12/4.
//
//  TC-017-4 视频磁盘缓存（性能BUG修复回归）：
//    - 缓存策略上限（单文件 30MB / 总量 200MB）与路径派生稳定
//    - 命中判定、写入后可命中、清理后失效
//    - LRU 淘汰：总量超限时删除最久未使用文件，保留刚写入文件
//    - 源码纪律：媒体视图优先本地缓存、Intent 二次进入不切 loading、播放器本地文件不等待缓冲
//

import XCTest
@testable import iov

final class VideoCacheTests: XCTestCase {

    private var directory: URL!

    override func setUpWithError() throws {
        try super.setUpWithError()
        directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("VideoCacheTests-" + UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)
    }

    override func tearDownWithError() throws {
        if let directory, FileManager.default.fileExists(atPath: directory.path) {
            try? FileManager.default.removeItem(at: directory)
        }
        try super.tearDownWithError()
    }

    private func makeCache(singleFileLimit: Int64 = 30 * 1024 * 1024,
                           totalLimit: Int64 = 200 * 1024 * 1024) -> VideoCache {
        VideoCache(configuration: VideoCacheConfiguration(singleFileLimit: singleFileLimit,
                                                          totalLimit: totalLimit),
                   directory: directory)
    }

    private let video = URL(string: "https://assets.example.com/models/hc.mp4")!

    // MARK: - TC-017-4 配置与路径

    func testStandardConfigurationLimits() {
        XCTAssertEqual(VideoCacheConfiguration.standard.singleFileLimit, 30 * 1024 * 1024,
                       "单文件上限必须为 30MB")
        XCTAssertEqual(VideoCacheConfiguration.standard.totalLimit, 200 * 1024 * 1024,
                       "缓存总量上限必须为 200MB")
        XCTAssertEqual(VideoCache.shared.configuration, .standard)
    }

    func testFileURLIsStableAndHashed() {
        let cache = makeCache()
        let first = cache.fileURL(for: video)
        let second = cache.fileURL(for: video)
        XCTAssertEqual(first, second, "同一地址必须派生同一缓存路径")
        XCTAssertEqual(first.pathExtension, "mp4")
        XCTAssertEqual(first.deletingLastPathComponent(), directory)
        XCTAssertFalse(first.lastPathComponent.contains("assets.example.com"),
                       "文件名必须为摘要，避免 URL 特殊字符污染路径")
        XCTAssertNotEqual(cache.fileURL(for: video), cache.fileURL(for: URL(string: "https://assets.example.com/models/hc2.mp4")!))
    }

    func testFileExtensionFallsBackToMp4() {
        let cache = makeCache()
        XCTAssertEqual(cache.fileURL(for: URL(string: "https://a.example.com/v.mov")!).pathExtension, "mov")
        XCTAssertEqual(cache.fileURL(for: URL(string: "https://a.example.com/v.M4V")!).pathExtension, "m4v")
        XCTAssertEqual(cache.fileURL(for: URL(string: "https://a.example.com/v.avi")!).pathExtension, "mp4")
        XCTAssertEqual(cache.fileURL(for: URL(string: "https://a.example.com/video")!).pathExtension, "mp4")
    }

    // MARK: - TC-017-4 命中 / 清理

    func testMissThenHitAfterSeedingFile() throws {
        let cache = makeCache()
        XCTAssertNil(cache.cachedFileURL(for: video), "未下载时不得命中缓存")
        let target = cache.fileURL(for: video)
        try Data(repeating: 0, count: 1_024).write(to: target)
        XCTAssertEqual(cache.cachedFileURL(for: video), target, "落盘后必须命中本地缓存")
    }

    func testClearRemovesCachedFiles() throws {
        let cache = makeCache()
        try Data(repeating: 0, count: 2_048).write(to: cache.fileURL(for: video))
        let cleared = expectation(description: "clear")
        cache.clear {
            cleared.fulfill()
        }
        wait(for: [cleared], timeout: 2)
        XCTAssertNil(cache.cachedFileURL(for: video))
    }

    func testTotalSizeCountsCachedFiles() throws {
        let cache = makeCache()
        try Data(repeating: 0, count: 4_096).write(to: cache.fileURL(for: video))
        let sized = expectation(description: "totalSize")
        var reported: UInt = 0
        cache.totalSize { size in
            reported = size
            sized.fulfill()
        }
        wait(for: [sized], timeout: 2)
        XCTAssertEqual(reported, 4_096)
    }

    // MARK: - TC-017-4 LRU 淘汰

    func testTrimKeepsNewestFilesWithinTotalLimit() throws {
        let cache = makeCache(totalLimit: 3_000)
        let old = cache.fileURL(for: URL(string: "https://assets.example.com/models/old.mp4")!)
        let new = cache.fileURL(for: URL(string: "https://assets.example.com/models/new.mp4")!)
        try Data(repeating: 0, count: 2_000).write(to: old)
        try Data(repeating: 0, count: 2_000).write(to: new)
        try FileManager.default.setAttributes([.modificationDate: Date().addingTimeInterval(-600)],
                                              ofItemAtPath: old.path)
        try FileManager.default.setAttributes([.modificationDate: Date()], ofItemAtPath: new.path)

        cache.trimToLimit(keeping: new)

        XCTAssertFalse(FileManager.default.fileExists(atPath: old.path), "超限时必须淘汰最久未使用的文件")
        XCTAssertTrue(FileManager.default.fileExists(atPath: new.path), "刚写入的文件不得被淘汰")
    }

    func testTrimDoesNothingWhenUnderLimit() throws {
        let cache = makeCache()
        let file = cache.fileURL(for: video)
        try Data(repeating: 0, count: 1_024).write(to: file)
        cache.trimToLimit(keeping: file)
        XCTAssertTrue(FileManager.default.fileExists(atPath: file.path))
    }

    // MARK: - TC-017-4 源码纪律

    private static let repoRoot: URL = {
        URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
    }()

    private static let appRoot = repoRoot.appendingPathComponent("iov").appendingPathComponent("iov")

    private func source(_ relativePath: String) throws -> String {
        try String(contentsOf: Self.appRoot.appendingPathComponent(relativePath), encoding: .utf8)
    }

    func testMediaViewPrefersLocalCacheAndFallsBack() throws {
        let code = try source("Module/Marketing/Page/MarketingIndexPage_NoOrder.swift")
        XCTAssertTrue(code.contains("VideoCache.shared.cachedFileURL(for:"), "必须优先使用本地缓存文件播放")
        XCTAssertTrue(code.contains("VideoCache.shared.download("), "未命中时必须下载缓存")
        XCTAssertTrue(code.contains("playbackURL = remoteURL"), "缓存失败/过慢时必须回落直连流播")
        XCTAssertTrue(code.contains("isActive: modelIndex == selectedIndex"),
                      "只有选中车型允许播放，避免多路解码与串台（D-017-5）")
    }

    func testIntentSkipsLoadingOnSecondAppearance() throws {
        let code = try source("Module/Marketing/Intent/MarketingIndexIntent.swift")
        let start = try XCTUnwrap(code.range(of: "func viewOnAppear()"))
        let end = try XCTUnwrap(code.range(of: "private func refresh()"))
        let appearBody = String(code[start.lowerBound..<end.lowerBound])
        XCTAssertTrue(appearBody.contains("hasLoadedOnce"), "二次进入必须走静默刷新")
        XCTAssertEqual(appearBody.components(separatedBy: "displayLoading()").count - 1, 1,
                       "首屏加载中 viewOnAppear 只能切一次 loading，避免销毁媒体视图导致播放器重建")
        let silentBranch = try XCTUnwrap(appearBody.range(of: "if hasLoadedOnce"))
        let loadingCall = try XCTUnwrap(appearBody.range(of: "displayLoading()"))
        XCTAssertLessThan(silentBranch.lowerBound, loadingCall.lowerBound,
                          "静默刷新分支必须在切 loading 之前返回")
    }

    func testPlayerDoesNotWaitForBufferingOnLocalFile() throws {
        let code = try source("Component/View/LoopingVideoPlayer.swift")
        XCTAssertTrue(code.contains("automaticallyWaitsToMinimizeStalling = !url.isFileURL"),
                      "本地缓存文件必须立即播放，不等待缓冲")
    }

    func testCacheManagerCountsAndClearsVideoCache() throws {
        let code = try source("Utils/CacheManager.swift")
        XCTAssertTrue(code.contains("VideoCache.shared.totalSize"), "设置页缓存大小必须包含视频缓存")
        XCTAssertTrue(code.contains("VideoCache.shared.clear"), "清除缓存必须同时清空视频缓存")
    }
}
