//
//  ActivitySourceScanTests.swift
//  iovTests
//
//  Created by CR IOS-APP-DSN-CR-027 on 2026/12/09.
//

import XCTest
@testable import iov

/// §35.7：活动详情纪律扫描（无 mock 成功实现、页面不比较业务码、端点集中在网络层、双语文案齐全）。
final class ActivitySourceScanTests: XCTestCase {

    private static let projectRoot: URL = {
        URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()   // Unit
            .deletingLastPathComponent()   // iovTests
            .deletingLastPathComponent()   // 工程根
    }()

    private func source(_ relativePath: String) throws -> String {
        let url = Self.projectRoot.appendingPathComponent(relativePath)
        return try String(contentsOf: url, encoding: .utf8)
    }

    private func activityModuleSources() throws -> String {
        let paths = [
            "iov/Module/Community/Sub/Activity/Intent/CommunityActivityIntent.swift",
            "iov/Module/Community/Sub/Activity/Model/CommunityActivityModel.swift",
            "iov/Module/Community/Sub/Activity/View/CommunityActivityView.swift",
            "iov/Module/Community/Sub/Activity/CommunityActivityTypes.swift"
        ]
        return try paths.map { try source($0) }.joined(separator: "\n")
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
            let key = String(parts[1])
            var value = String(parts[3])
            if value.hasSuffix(";") { value.removeLast() }
            if value.hasSuffix("\"") { value.removeLast() }
            result[key] = value
        }
        return result
    }

    // MARK: - 无 mock 成功实现

    func testNoMockActivityService() throws {
        let sources = try source("iov/Domain/Explore/ExploreServiceProtocol.swift")
            + source("iov/Domain/Explore/RealExploreService.swift")
            + source("iov/Domain/Community/CommunityServiceProtocol.swift")
            + source("iov/Domain/Community/RealCommunityService.swift")

        XCTAssertTrue(sources.contains("func loadActivityDetail"))
        XCTAssertTrue(sources.contains("func loadComments(bizType"))
        XCTAssertTrue(sources.contains("func like(targetType"))
        XCTAssertFalse(sources.contains("MockActivityService"))
        XCTAssertFalse(sources.contains("MockActivityDetail"))
    }

    // MARK: - 端点集中在网络层

    func testActivityEndpointsLiveInTspApiOnly() throws {
        let api = try source("iov/Data/Http/API/ExploreAPI.swift") + source("iov/Data/Http/API/CommunityAPI.swift")
        XCTAssertTrue(api.contains("/api/mobile/activity/v1/activities/"))
        XCTAssertTrue(api.contains("\"/comment/list\""))
        XCTAssertTrue(api.contains("\"/interaction/stat\""))
        XCTAssertTrue(api.contains("\"/like\""))

        let module = try activityModuleSources()
        XCTAssertFalse(module.contains("/api/mobile/"), "页面/Intent 不得硬编码端点")
    }

    // MARK: - 不比较业务码

    func testActivityModuleDoesNotCompareBusinessCodes() throws {
        let module = try activityModuleSources()
        XCTAssertFalse(module.contains("105019"))
        XCTAssertFalse(module.contains("104030"))
        XCTAssertFalse(module.contains("104031"))
        XCTAssertFalse(module.contains("104017"))
        XCTAssertFalse(module.contains("000000"), "业务码比较集中在 Domain 单一入口")
    }

    // MARK: - 互动语义

    func testActivityModuleUsesActivityBizTypeConstants() throws {
        let intent = try source("iov/Module/Community/Sub/Activity/Intent/CommunityActivityIntent.swift")
        XCTAssertTrue(intent.contains("CommunityActivityConstants.bizType"))
        XCTAssertTrue(intent.contains("CommunityActivityConstants.likeTargetType"))
        XCTAssertFalse(intent.contains("\"ACTIVITY\""), "目标类型必须来自常量，避免散落字面量")
    }

    func testPendingBadgeRequiresOwnershipCheck() throws {
        let viewState = try source("iov/Domain/Community/CommunityViewState.swift")
        XCTAssertTrue(viewState.contains("func showsPendingBadge(currentUserId:"))
        XCTAssertTrue(viewState.contains("status == \"PENDING\""))
    }

    // MARK: - 本地化

    func testActivityLocalizationKeysExistInBothLanguages() throws {
        let en = try strings(at: "en.lproj/Localizable.strings")
        let zh = try strings(at: "zh-Hans.lproj/Localizable.strings")
        let keys = [
            "community_activity_title",
            "community_activity_phase_upcoming",
            "community_activity_phase_ongoing",
            "community_activity_phase_ended",
            "community_activity_phase_unknown",
            "community_activity_like",
            "community_activity_liked",
            "community_activity_like_count",
            "community_activity_comment_count",
            "community_activity_comments_title",
            "community_activity_comments_closed",
            "community_activity_pending_review"
        ]
        for key in keys {
            XCTAssertNotNil(en[key], "缺少英文文案：\(key)")
            XCTAssertNotNil(zh[key], "缺少中文文案：\(key)")
            XCTAssertFalse(en[key]?.isEmpty ?? true)
            XCTAssertFalse(zh[key]?.isEmpty ?? true)
        }
    }
}
