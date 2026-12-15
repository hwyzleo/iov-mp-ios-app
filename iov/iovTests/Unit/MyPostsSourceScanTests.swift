//
//  MyPostsSourceScanTests.swift
//  iovTests
//
//  Created by CR IOS-APP-DSN-CR-033 on 2026/12/11.
//

import XCTest
@testable import iov

/// CR-033：纪律扫描（无 mock 成功实现、页面不直连网络 / 不比较业务码、入口与路由唯一、双语文案齐全）。
final class MyPostsSourceScanTests: XCTestCase {

    private static let projectRoot: URL = {
        URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()   // Unit
            .deletingLastPathComponent()   // iovTests
            .deletingLastPathComponent()   // 工程根
    }()

    private let modulePaths = [
        "iov/Module/My/Sub/MyPosts/MyPostsTypes.swift",
        "iov/Module/My/Sub/MyPosts/Intent/MyPostsIntentProtocol.swift",
        "iov/Module/My/Sub/MyPosts/Intent/MyPostsIntent.swift",
        "iov/Module/My/Sub/MyPosts/Model/MyPostsModelProtocol.swift",
        "iov/Module/My/Sub/MyPosts/Model/MyPostsModel.swift",
        "iov/Module/My/Sub/MyPosts/Router/MyPostsRouter.swift",
        "iov/Module/My/Sub/MyPosts/View/MyPostsView.swift",
        "iov/Module/My/Sub/MyPosts/View/MyPostsView+Build.swift"
    ]

    private func source(_ relativePath: String) throws -> String {
        let url = Self.projectRoot.appendingPathComponent(relativePath)
        return try String(contentsOf: url, encoding: .utf8)
    }

    private func moduleSources() throws -> String {
        return try modulePaths.map { try source($0) }.joined(separator: "\n")
    }

    // MARK: - 模块结构

    func testMyPostsModuleFilesExist() {
        let fileManager = FileManager.default
        for path in modulePaths {
            let url = Self.projectRoot.appendingPathComponent(path)
            XCTAssertTrue(fileManager.fileExists(atPath: url.path), "缺少文件：\(path)")
        }
    }

    // MARK: - 服务层纪律

    func testServiceExposesUserPostsWithoutMockImplementation() throws {
        let domain = try source("iov/Domain/Community/CommunityServiceProtocol.swift")
            + source("iov/Domain/Community/RealCommunityService.swift")

        XCTAssertTrue(domain.contains("func loadUserPosts(userId: String"))
        XCTAssertTrue(domain.contains("CommunityUserPostsViewState"))
        XCTAssertFalse(domain.contains("MockCommunityService"))
        XCTAssertFalse(domain.contains("FakeCommunityService"))
    }

    func testMapperUsesPagePlusOneTimesSizeRule() throws {
        let mapper = try source("iov/Domain/Community/CommunityViewStateMapper.swift")

        XCTAssertTrue(mapper.contains("static func mapUserPosts"))
        XCTAssertTrue(mapper.contains("hasMoreUserPosts(page: page, size: size, total: total)"))
        XCTAssertTrue(mapper.contains("multipliedReportingOverflow(by: size)"))
    }

    // MARK: - 页面纪律

    func testMyPostsModuleDoesNotTouchNetworkOrBusinessCodes() throws {
        let sources = try moduleSources()

        XCTAssertFalse(sources.contains("TspApi"), "页面模块不得直连网络层")
        XCTAssertFalse(sources.contains("\"1040"), "不得比较业务码")
        XCTAssertFalse(sources.contains("\"7013"), "不得比较业务码")
        XCTAssertFalse(sources.contains("Mock"), "不得回流 mock 数据")
    }

    func testViewReusesCommunityPostDetailAndDateFormatter() throws {
        let view = try source("iov/Module/My/Sub/MyPosts/View/MyPostsView.swift")
        let row = try source("iov/Component/Community/CommunityPostSummaryRow.swift")
        let router = try source("iov/Module/My/Sub/MyPosts/Router/MyPostsRouter.swift")

        XCTAssertTrue(view.contains("CommunityPostSummaryRow(item: item)"), "复用共享帖子摘要行（CR-034）")
        XCTAssertTrue(row.contains("CommunityDateFormatter.string(from: createdAt)"))
        XCTAssertTrue(router.contains("CommunityPostView.build(postId: postId)"), "点击行复用社区帖子详情")
    }

    // MARK: - 入口纪律

    func testOnlyStatsWithLandingPagesAreTappable() throws {
        let login = try source("iov/Module/My/Page/MyPage_Login.swift")

        XCTAssertTrue(login.contains("tapFollowingAction"))
        XCTAssertTrue(login.contains("tapFollowersAction"))
        XCTAssertTrue(login.contains("tapPostsAction"))
        XCTAssertTrue(login.contains("StatItem(count: user.followingCount, labelKey: \"following\", action: tapFollowingAction)"),
                      "「关注」统计项可点（CR-034）")
        XCTAssertTrue(login.contains("StatItem(count: user.followerCount, labelKey: \"followers\", action: tapFollowersAction)"),
                      "「粉丝」统计项可点（CR-034）")
        XCTAssertTrue(login.contains("StatItem(count: user.postCount, labelKey: \"posts\", action: tapPostsAction)"),
                      "「发布」统计项可点")
        XCTAssertTrue(login.contains("StatItem(count: user.collectionCount, labelKey: \"favorites\")"),
                      "「收藏」统计项仍为纯展示（本期无落地页）")
    }

    func testMyPageWiresPostsEntryToRouter() throws {
        let page = try source("iov/Module/My/Page/MyPage.swift")
        let intent = try source("iov/Module/My/Intent/MyIntent.swift")
        let model = try source("iov/Module/My/Model/MyModel.swift")
        let router = try source("iov/Module/My/MyRouter.swift")

        XCTAssertTrue(page.contains("tapPostsAction: { intent.onTapMyPosts() }"))
        XCTAssertTrue(intent.contains("modelRouter?.routeToMyPosts()"))
        XCTAssertTrue(model.contains("routerSubject.screen.send(.myPosts)"))
        XCTAssertTrue(router.contains("case myPosts"))
        XCTAssertTrue(router.contains("MyPostsView.build()"))
    }

    // MARK: - 文案

    func testLocalizationKeysExistInBothLanguages() throws {
        let l10n = try source("iov/Theme/L10n.swift")
        XCTAssertTrue(l10n.contains("my_posts_title"))
        XCTAssertTrue(l10n.contains("my_posts_empty"))
        XCTAssertTrue(l10n.contains("my_posts_load_more"))

        let keys = ["my_posts_title", "my_posts_empty", "my_posts_load_more"]
        for language in ["zh-Hans", "en"] {
            let strings = try source("\(language).lproj/Localizable.strings")
            for key in keys {
                XCTAssertTrue(strings.contains("\"\(key)\""), "\(language) 缺少文案：\(key)")
            }
        }

        let view = try source("iov/Module/My/Sub/MyPosts/View/MyPostsView.swift")
        XCTAssertFalse(view.contains("\"我发布的帖子\""), "文案必须走本地化 key，不硬编码")
    }
}
