//
//  CommunitySearchSourceScanTests.swift
//  iovTests
//
//  Created by CR IOS-APP-DSN-CR-031 on 2026/12/11.
//

import XCTest
@testable import iov

/// TC-031-6：纪律扫描（无 mock 成功实现、页面不比较业务码、用户 / 话题不可点、双语文案齐全）。
final class CommunitySearchSourceScanTests: XCTestCase {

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

    private func allSearchSources() throws -> String {
        let paths = [
            "iov/Data/Bean/ExploreSearchBean.swift",
            "iov/Domain/Explore/ExploreSearchViewState.swift",
            "iov/Domain/Explore/ExploreSearchMapper.swift",
            "iov/Domain/Explore/ExploreSearchHistoryStore.swift",
            "iov/Module/Community/Sub/Search/CommunitySearchTypes.swift",
            "iov/Module/Community/Sub/Search/Intent/CommunitySearchIntent.swift",
            "iov/Module/Community/Sub/Search/Model/CommunitySearchModel.swift",
            "iov/Module/Community/Sub/Search/Router/CommunitySearchRouter.swift",
            "iov/Module/Community/Sub/Search/View/CommunitySearchView.swift"
        ]
        return try paths.map { try source($0) }.joined(separator: "\n")
    }

    // MARK: - 无 mock 成功实现

    func testNoMockSearchImplementation() throws {
        let sources = try source("iov/Domain/Explore/ExploreServiceProtocol.swift")
            + source("iov/Domain/Explore/RealExploreService.swift")
            + allSearchSources()

        XCTAssertTrue(sources.contains("protocol ExploreServiceProtocol"))
        XCTAssertTrue(sources.contains("final class RealExploreService"))
        XCTAssertFalse(sources.contains("MockExploreService"))
        XCTAssertFalse(sources.contains("FakeExploreService"))
        XCTAssertFalse(sources.contains("MockSearchService"))
    }

    // MARK: - 页面不比较业务码

    func testSearchModuleDoesNotCompareBusinessCodes() throws {
        let sources = try allSearchSources()

        for code in ["105009", "105016", "105017", "\"000000\""] {
            XCTAssertFalse(sources.contains(code), "搜索模块不得比较业务码 \(code)")
        }
        XCTAssertFalse(sources.contains("mapBusinessCode"))
    }

    // MARK: - 用户行可点（CR-034），话题行仍不可点

    func testUserRowIsTappableWhileTopicRowStaysReadOnly() throws {
        let view = try source("iov/Module/Community/Sub/Search/View/CommunitySearchView.swift")

        let userRow = try slice(view, from: "struct SearchUserRow: View", to: "/// 话题结果行")
        XCTAssertTrue(userRow.contains("Button("), "用户条目点击进入他人主页（CR-034）")
        XCTAssertTrue(view.contains("intent.onTapUser(item.userId)"))

        let topicRow = try slice(view, from: "struct SearchTopicRow: View", to: "// MARK: - Tab 文案")
        XCTAssertFalse(topicRow.contains("Button("), "话题仍为只读展示")
        XCTAssertFalse(topicRow.contains("onTapResult"))
    }

    // MARK: - 入口与路由

    func testExplorePageSearchBoxOpensSearchScreen() throws {
        let page = try source("iov/Module/Community/Page/CommunityPage.swift")
        let router = try source("iov/Module/Community/Router/CommunityRouter.swift")
        let intent = try source("iov/Module/Community/Intent/CommunityIntent.swift")
        let model = try source("iov/Module/Community/Model/CommunityModel.swift")

        XCTAssertTrue(page.contains("intent.onTapSearch()"))
        XCTAssertTrue(intent.contains("func onTapSearch()"))
        XCTAssertTrue(model.contains("routeToSearch()"))
        XCTAssertTrue(router.contains("case search"))
        XCTAssertTrue(router.contains("CommunitySearchView.build()"))
    }

    func testSearchRouterRoutesPostsGroupsActivitiesAndUserProfile() throws {
        let router = try source("iov/Module/Community/Sub/Search/Router/CommunitySearchRouter.swift")

        XCTAssertTrue(router.contains("case communityPost(postId: String)"))
        XCTAssertTrue(router.contains("case communityGroup(groupId: String)"))
        XCTAssertTrue(router.contains("case activity(activityId: String)"))
        XCTAssertTrue(router.contains("case userProfile(userId: String)"), "用户条目进入他人主页（CR-034）")
        XCTAssertFalse(router.contains("case topic"), "话题结果仍不提供落地页")
    }

    // MARK: - 双语 key 齐全

    func testSearchLocalizationKeysExistInBothLanguages() throws {
        let keys: [String] = [
            "explore_search_back",
            "explore_search_clear",
            "explore_search_hint",
            "explore_search_keyword_invalid",
            "explore_search_history_title",
            "explore_search_history_clear",
            "explore_search_tab_all",
            "explore_search_tab_posts",
            "explore_search_tab_users",
            "explore_search_tab_topics",
            "explore_search_tab_groups",
            "explore_search_tab_activities",
            "explore_search_view_more",
            "explore_search_domain_unavailable",
            "explore_search_domain_empty",
            "explore_search_empty",
            "explore_search_user_unnamed",
            "explore_search_topic_posts"
        ]

        let zh = try source("zh-Hans.lproj/Localizable.strings")
        let en = try source("en.lproj/Localizable.strings")

        for key in keys {
            XCTAssertTrue(zh.contains("\"\(key)\" = "), "zh-Hans 缺少 \(key)")
            XCTAssertTrue(en.contains("\"\(key)\" = "), "en 缺少 \(key)")
        }

        let l10n = try source("iov/Theme/L10n.swift")
        for key in keys where !key.hasSuffix("topic_posts") {
            XCTAssertTrue(l10n.contains("LocalizedStringKey(\"\(key)\")"), "L10n 缺少 \(key)")
        }
    }

    // MARK: - 辅助

    private func slice(_ text: String, from: String, to: String) throws -> String {
        guard let start = text.range(of: from) else {
            throw NSError(domain: "SourceScan", code: 1)
        }
        guard let end = text.range(of: to, range: start.upperBound..<text.endIndex) else {
            throw NSError(domain: "SourceScan", code: 2)
        }
        return String(text[start.lowerBound..<end.lowerBound])
    }
}
