//
//  CommunityTopicPostsSourceScanTests.swift
//  iovTests
//
//  Created by CR IOS-APP-DSN-CR-041 on 2026/12/24.
//

import XCTest
@testable import iov

/// §49.7：纪律扫描（端点集中 CommunityAPI、无 mock 成功实现、路由入口、
/// 卡片 / 详情头部话题 chip 可点击与退化语义、中英 key 齐全）。
final class CommunityTopicPostsSourceScanTests: XCTestCase {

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

    func testTopicPostsEndpointLivesInCommunityAPIAndServiceHasNoMock() throws {
        let api = try source("iov/Data/Http/API/CommunityAPI.swift")
        XCTAssertTrue(api.contains("case topicPosts(topicId: String, page: Int, size: Int)"))
        XCTAssertTrue(api.contains("func commTopicPosts(topicId: String, page: Int, size: Int)"))
        XCTAssertTrue(api.contains("CommPageDTO<CommPostDTO>"))
        XCTAssertTrue(api.contains("APIPath.encodePathSegment(topicId)"),
                      "topicId 作为路径段严格编码")
        XCTAssertTrue(api.contains("\"/topic/\" + APIPath.encodePathSegment(topicId) + \"/posts\""))

        let protocolSource = try source("iov/Domain/Community/CommunityServiceProtocol.swift")
        let realSource = try source("iov/Domain/Community/RealCommunityService.swift")
        XCTAssertTrue(protocolSource.contains("func loadTopicPosts(topicId: String,"))
        XCTAssertTrue(realSource.contains("func loadTopicPosts(topicId: String,"))

        let combined = protocolSource + realSource
        XCTAssertFalse(combined.contains("MockCommunityService"), "无 mock 成功实现")
        XCTAssertFalse(combined.contains("FakeCommunityService"), "无 mock 成功实现")
        XCTAssertFalse(realSource.contains("\"1040"), "服务层不比较业务码字符串")
    }

    func testRouteAndDestinationWired() throws {
        let route = try source("iov/Module/Community/Router/CommunityRoute.swift")
        XCTAssertTrue(route.contains("case communityTopic(topicId: String, name: String?)"))

        let contentView = try source("iov/ContentView.swift")
        XCTAssertTrue(contentView.contains("case let .communityTopic(topicId, name):"))
        XCTAssertTrue(contentView.contains("CommunityTopicView.build(topicId: topicId, name: name)"))
    }

    func testPostCardChipIsClickableWithDegradation() throws {
        let card = try source("iov/Module/Community/Page/CommunityPage_Community.swift")
        XCTAssertTrue(card.contains("var onTapTopic: ((String, String?) -> Void)?"))
        XCTAssertTrue(card.contains("item.clickableTopicId(at: index)"),
                      "仅当 topicRefs 按位置存在且 topicId 非空时可点击")
        XCTAssertTrue(card.contains("L10n.community_topic_posts_title"))
        XCTAssertTrue(card.contains("onTapTopic(topicId, topic)"))

        let header = try source("iov/Module/Community/Sub/Post/View/CommunityPostDetailHeader.swift")
        XCTAssertTrue(header.contains("var onTapTopic: ((String, String?) -> Void)?"))
        XCTAssertTrue(header.contains("post.clickableTopicId(at: index)"))
        XCTAssertTrue(header.contains("onTapTopic(topicId, topic)"))
    }

    func testFeatureFilesAvoidBusinessCodesAndFakeTopicIds() throws {
        for path in [
            "iov/Module/Community/Sub/Topic/View/CommunityTopicView.swift",
            "iov/Module/Community/Sub/Topic/Intent/CommunityTopicIntent.swift",
            "iov/Module/Community/Sub/Topic/Model/CommunityTopicModel.swift"
        ] {
            let content = try source(path)
            XCTAssertFalse(content.contains("\"1040"), "\(path) 不得比较业务码")
            XCTAssertFalse(content.contains("TspApi."), "\(path) 不得直接访问网络层")
            XCTAssertFalse(content.contains("fallbackTopicId"), "\(path) 不得伪造 topicId")
        }

        let intent = try source("iov/Module/Community/Sub/Topic/Intent/CommunityTopicIntent.swift")
        XCTAssertTrue(intent.contains("guard currentGeneration == self.generation"),
                      "迟到响应按代次丢弃")
        XCTAssertTrue(intent.contains("guard self.modelState?.posts?.topicId == self.topicId"),
                      "上下文校验")
        XCTAssertTrue(intent.contains("!isLoadingMore"), "防重复请求")

        let view = try source("iov/Module/Community/Sub/Topic/View/CommunityTopicView.swift")
        XCTAssertTrue(view.contains("CommunityPostCard("))
        XCTAssertTrue(view.contains("L10n.community_topic_posts_empty"))
        XCTAssertTrue(view.contains("L10n.community_topic_posts_title"))
        XCTAssertTrue(view.contains("intent.loadMorePosts()"))
        XCTAssertTrue(view.contains("var topicName: String? = nil"), "页面标题取话题名")
        XCTAssertTrue(view.contains("TopBackTitleBar(title: resolvedTitle"), "标题栏优先展示话题名")
        XCTAssertTrue(view.contains("let trimmed = (topicName ?? \"\")"), "话题名去首尾空白，缺失回退通用标题")

        let build = try source("iov/Module/Community/Sub/Topic/View/CommunityTopicView+Build.swift")
        XCTAssertTrue(build.contains("name: String? = nil"), "路由传入话题名")
        XCTAssertTrue(build.contains("CommunityTopicView(container: buildContainer(topicId: topicId, service: service), topicName: name)"))
    }

    func testLocalizationKeysExistInBothLanguages() throws {
        let l10n = try source("iov/Theme/L10n.swift")
        let zh = try source("zh-Hans.lproj/Localizable.strings")
        let en = try source("en.lproj/Localizable.strings")
        let keys = [
            "community_topic_posts_title",
            "community_topic_posts_empty"
        ]
        for key in keys {
            XCTAssertTrue(l10n.contains("LocalizedStringKey(\"\(key)\")"), "L10n 缺少 \(key)")
            XCTAssertTrue(zh.contains("\"\(key)\""), "zh-Hans 缺少 \(key)")
            XCTAssertTrue(en.contains("\"\(key)\""), "en 缺少 \(key)")
        }
    }
}
