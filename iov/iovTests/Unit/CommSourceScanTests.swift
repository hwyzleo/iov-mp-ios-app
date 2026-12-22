//
//  CommSourceScanTests.swift
//  iovTests
//
//  Created by CR IOS-APP-DSN-CR-023 on 2026/12/06.
//
//  TC-023-5：纪律扫描（无 mock 成功实现、失败静默降级、视图不变、无硬编码业务码）。
//

import XCTest
@testable import iov

final class CommSourceScanTests: XCTestCase {

    private static let projectRoot: URL = {
        URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()   // Unit
            .deletingLastPathComponent()   // iovTests
            .deletingLastPathComponent()   // iov（工程根）
    }()

    private func source(_ relativePath: String) throws -> String {
        let url = Self.projectRoot.appendingPathComponent(relativePath)
        return try String(contentsOf: url, encoding: .utf8)
    }

    private func communitySources() throws -> String {
        let paths = [
            "iov/Data/Bean/CommBean.swift",
            "iov/Data/Http/API/CommunityAPI.swift",
            "iov/Domain/Community/CommunityProfileServiceProtocol.swift",
            "iov/Domain/Community/RealCommunityProfileService.swift",
            "iov/Domain/Community/CommunityProfileOverlay.swift",
            "iov/Module/My/Intent/MyIntent.swift",
            "iov/Utils/UserManager.swift"
        ]
        return try paths.map { try source($0) }.joined(separator: "\n")
    }

    // MARK: - 无 mock 成功实现

    func testNoMockCommunityProfileService() throws {
        let sources = try communitySources()

        XCTAssertFalse(sources.contains("MockCommunityProfileService"))
        XCTAssertFalse(sources.contains("FakeCommunityProfileService"))
        XCTAssertTrue(sources.contains("final class RealCommunityProfileService"))
        XCTAssertTrue(sources.contains("protocol CommunityProfileServiceProtocol"))
    }

    // MARK: - 失败静默降级（页面不弹错、无错误码字符串）

    func testMyIntentDoesNotSurfaceCommunityErrors() throws {
        let intent = try source("iov/Module/My/Intent/MyIntent.swift")

        XCTAssertTrue(intent.contains("communityProfileLoader.refresh"))
        XCTAssertFalse(intent.contains("displayError(text: \"社区"))
        XCTAssertFalse(intent.contains("ErrorTip("), "社区统计失败不得在「我的」页弹错误")
        XCTAssertFalse(intent.contains("104000"), "Intent 不得比较业务码")
        XCTAssertFalse(intent.contains("104002"))
    }

    func testCommunityDomainNeverComparesBusinessCodes() throws {
        let domain = try source("iov/Domain/Community/RealCommunityProfileService.swift")
            + source("iov/Domain/Community/CommunityProfileOverlay.swift")

        XCTAssertFalse(domain.contains("1040"), "社区业务码不进入客户端映射表（统一 unknown）")
        XCTAssertFalse(domain.contains("100001"))
    }

    // MARK: - 字段映射与视图不变

    func testFieldMappingMatchesDesign() throws {
        let overlay = try source("iov/Domain/Community/CommunityProfileOverlay.swift")

        XCTAssertTrue(overlay.contains("profile.followeeCount"))
        XCTAssertTrue(overlay.contains("profile.followerCount"))
        XCTAssertTrue(overlay.contains("profile.postCount"))
        XCTAssertTrue(overlay.contains("profile.favoriteCount"))
    }

    func testViewLayerUnchanged() throws {
        let page = try source("iov/Module/My/Page/MyPage_Login.swift")
        let types = try source("iov/Module/My/MyTypes.swift")

        XCTAssertFalse(page.contains("CommProfile"), "视图层不直接消费社区 DTO（设计 §6 视图不变）")
        XCTAssertFalse(types.contains("CommProfile"), "UserProfileSnapshot 结构不变（设计 §6）")
    }

    // MARK: - 契约常量

    func testEndpointAndPathVariable() throws {
        let api = try source("iov/Data/Http/API/CommunityAPI.swift")

        XCTAssertTrue(api.contains("static let commBasePath = \"/api/mobile/comm/v1\""))
        XCTAssertTrue(api.contains("commBasePath + \"/user/\" + encoded + \"/profile\""))
    }
}
