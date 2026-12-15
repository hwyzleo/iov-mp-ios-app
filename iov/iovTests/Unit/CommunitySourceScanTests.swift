//
//  CommunitySourceScanTests.swift
//  iovTests
//
//  Created by CR IOS-APP-DSN-CR-026 on 2026/12/08.
//

import XCTest
@testable import iov

/// §34.10：纪律扫描（无 mock 成功实现、页面不比较业务码、只读范围、双语文案齐全）。
final class CommunitySourceScanTests: XCTestCase {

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

    private func allCommunitySources() throws -> String {
        let paths = [
            "iov/Domain/Community/CommunityFailure.swift",
            "iov/Domain/Community/CommunityServiceProtocol.swift",
            "iov/Domain/Community/RealCommunityService.swift",
            "iov/Domain/Community/CommunityViewState.swift",
            "iov/Domain/Community/CommunityViewStateMapper.swift",
            "iov/Domain/Explore/ExploreViewStateMapper.swift",
            "iov/Module/Community/Intent/CommunityIntent.swift",
            "iov/Module/Community/Model/CommunityModel.swift",
            "iov/Module/Community/Page/CommunityPage.swift",
            "iov/Module/Community/Page/CommunityPage_Community.swift",
            "iov/Module/Community/Sub/Post/View/CommunityPostDetailHeader.swift",
            "iov/Component/Image/ExploreImageGalleryView.swift",
            "iov/Module/Community/Sub/Post/Intent/CommunityPostIntent.swift",
            "iov/Module/Community/Sub/Post/Model/CommunityPostModel.swift",
            "iov/Module/Community/Sub/Post/View/CommunityPostView.swift",
            "iov/Module/Community/Sub/Group/Intent/CommunityGroupIntent.swift",
            "iov/Module/Community/Sub/Group/Model/CommunityGroupModel.swift",
            "iov/Module/Community/Sub/Group/View/CommunityGroupView.swift"
        ]
        return try paths.map { try source($0) }.joined(separator: "\n")
    }

    // MARK: - 无 mock 成功实现

    func testNoMockCommunityService() throws {
        let sources = try source("iov/Domain/Community/CommunityServiceProtocol.swift")
            + source("iov/Domain/Community/RealCommunityService.swift")
            + source("iov/Domain/Community/CommunityLoginCoordinator.swift")

        XCTAssertTrue(sources.contains("protocol CommunityServiceProtocol"))
        XCTAssertTrue(sources.contains("final class RealCommunityService"))
        XCTAssertFalse(sources.contains("MockCommunityService"))
        XCTAssertFalse(sources.contains("FakeCommunityService"))
    }

    // MARK: - 页面不比较业务码

    func testNoBusinessCodeComparisonOutsideClassifier() throws {
        let paths = [
            "iov/Domain/Community/CommunityServiceProtocol.swift",
            "iov/Domain/Community/RealCommunityService.swift",
            "iov/Domain/Community/CommunityViewStateMapper.swift",
            "iov/Module/Community/Intent/CommunityIntent.swift",
            "iov/Module/Community/Model/CommunityModel.swift",
            "iov/Module/Community/Page/CommunityPage_Community.swift",
            "iov/Module/Community/Sub/Post/View/CommunityPostDetailHeader.swift",
            "iov/Component/Image/ExploreImageGalleryView.swift",
            "iov/Module/Community/Sub/Post/Intent/CommunityPostIntent.swift",
            "iov/Module/Community/Sub/Post/Model/CommunityPostModel.swift",
            "iov/Module/Community/Sub/Post/View/CommunityPostView.swift",
            "iov/Module/Community/Sub/Group/Intent/CommunityGroupIntent.swift",
            "iov/Module/Community/Sub/Group/Model/CommunityGroupModel.swift",
            "iov/Module/Community/Sub/Group/View/CommunityGroupView.swift"
        ]
        for path in paths {
            let text = try source(path)
            XCTAssertFalse(text.contains("\"1040"), "\(path) 不得比较 104xxx 业务码")
        }
    }

    // MARK: - 写范围（CR-032 起发帖 / 编辑 / 删除 / 转发与图片上传）

    func testPostWriteEndpointsLiveInTspApi() throws {
        let api = try source("iov/Data/Http/TspApi.swift")
        XCTAssertTrue(api.contains("/api/mobile/comm/v1"))
        XCTAssertTrue(api.contains("\"/post/\""))
        XCTAssertTrue(api.contains("/comment"))
        XCTAssertTrue(api.contains("/group/"))

        // 发帖 / 编辑 / 删除 / 转发 + 图片上传端点均集中在 TspApi（页面不得自拼 URL）
        XCTAssertTrue(api.contains("commPostCreate"))
        XCTAssertTrue(api.contains("commPostUpdate"))
        XCTAssertTrue(api.contains("commPostDelete"))
        XCTAssertTrue(api.contains("commPostRepost"))
        XCTAssertTrue(api.contains("commImageUploadGenerate"))
        XCTAssertTrue(api.contains("commImageUploadComplete"))
        XCTAssertTrue(api.contains("commImagePutBinary"))

        // 关注由 CR-034 引入（他人主页 + 关注/取关 + 我的关注/粉丝列表）；收藏仍不做
        XCTAssertFalse(api.contains("commFavorite"), "本期不做收藏")
        XCTAssertTrue(api.contains("commFollow"), "CR-034 引入关注接口")
        XCTAssertTrue(api.contains("commUnfollow"), "CR-034 引入取关接口")
        // 点赞由 CR-027（活动详情）引入：`commLike` 的 targetType 由 Activity Intent 常量约束为 ACTIVITY，
        // 帖子 / 社区流不提供点赞入口（见 testNoInteractionEntrypointsInViews）
    }

    func testComposeEntrypointsGoThroughIntent() throws {
        let page = try source("iov/Module/Community/Page/CommunityPage.swift")
        XCTAssertTrue(page.contains("intent.onTapPublish()"), "发布键必须经 Intent 进入发帖页")

        let postView = try source("iov/Module/Community/Sub/Post/View/CommunityPostView.swift")
        XCTAssertTrue(postView.contains("intent.onTapEdit()"), "编辑入口必须经 Intent")
        XCTAssertTrue(postView.contains("intent.onTapRepost()"), "转发入口必须经 Intent")
        XCTAssertTrue(postView.contains("intent.deletePost()"), "删除必须经 Intent")
        XCTAssertTrue(postView.contains("CommunityAuthorRule.isAuthor"), "作者本人判定必须走唯一入口")

        // 页面不得自己拼发帖 / 上传请求，也不得自己比较 104xxx 业务码
        let composeView = try source("iov/Module/Community/Sub/Compose/View/CommunityComposeView.swift")
        XCTAssertFalse(composeView.contains("TspApi."), "Compose 视图不得直接访问网络层")
        XCTAssertFalse(composeView.contains("\"1040"), "Compose 视图不得比较 104xxx 业务码")
    }

    func testNoInteractionEntrypointsInViews() throws {
        let views = try source("iov/Module/Community/Page/CommunityPage_Community.swift")
            + source("iov/Module/Community/Sub/Post/View/CommunityPostView.swift")
            + source("iov/Module/Community/Sub/Post/View/CommunityPostDetailHeader.swift")
            + source("iov/Module/Community/Sub/Group/View/CommunityGroupView.swift")
            + source("iov/Component/Image/ExploreImageGalleryView.swift")

        XCTAssertFalse(views.contains("onTapLike"), "不提供点赞入口")
        XCTAssertFalse(views.contains("onTapFavorite"), "不提供收藏入口")
        // 关注入口由 CR-034 引入（作者右侧按钮 / 他人主页），纪律改为「关注态未知不渲染、必须经 Intent」
        XCTAssertTrue(views.contains("onTapFollow"), "CR-034 引入卡片关注入口")
        XCTAssertTrue(views.contains("item.followed"), "关注按钮只在服务端下发关注态时渲染")
    }

    // MARK: - 发布版本变化必须重建页面子树

    func testExplorePageSubtreeIsKeyedByReleaseId() throws {
        let page = try source("iov/Module/Community/Page/CommunityPage.swift")
        // CR-030：内容态仍以 releaseId 作为视图身份（下沉到 contentIdentity），
        // 空态 / 错误态各自固定身份，不得因此影响发布版本重建
        XCTAssertTrue(page.contains(".id(contentIdentity)"),
                      "页面子树必须以发布版本作为身份，否则刷新后轮播等子视图会复用旧内容")
        XCTAssertTrue(page.contains("return page?.releaseId ?? \"explore-content\""),
                      "内容态身份必须是 releaseId")
        XCTAssertTrue(page.contains("case .empty:") && page.contains("return \"explore-empty\""),
                      "空态身份固定，不得与内容态混用")
    }

    // MARK: - 目标解析

    func testCommunityTargetsAreRoutedExplicitly() throws {
        let resolver = try source("iov/Domain/Explore/ExploreTargetResolver.swift")
        XCTAssertTrue(resolver.contains("case communityPost(postId:"))
        XCTAssertTrue(resolver.contains("case communityGroup(groupId:"))

        let router = try source("iov/Module/Community/Router/CommunityRouter.swift")
        XCTAssertTrue(router.contains("CommunityPostView.build(postId:"))
        XCTAssertTrue(router.contains("CommunityGroupView.build(groupId:"))
    }

    // MARK: - 组件标题

    func testCommunityComponentsRenderConfiguredTitle() throws {
        let page = try source("iov/Module/Community/Page/CommunityPage.swift")
        // communityFeed / communityGroup（CR-026）+ activityFeed（CR-030）都必须传递组件标题
        XCTAssertEqual(page.components(separatedBy: "title: component.title").count - 1, 3,
                       "社区流 / 社群宫格 / 活动列表都必须把组件标题传给视图")

        let views = try source("iov/Module/Community/Page/CommunityPage_Community.swift")
            + source("iov/Module/Community/Page/CommunityPage_Activity.swift")
        XCTAssertEqual(views.components(separatedBy: "ExploreComponentHeader(title: title)").count - 1, 3,
                       "社区流 / 社群宫格 / 活动列表都必须渲染组件标题（为空时不显示）")
    }

    // MARK: - 探索页内容层只依赖值入参（刷新/分页不重绘缺陷的回归护栏）

    /// SwiftUI 只在子视图入参变化时重绘 body。
    /// 内容层若持有 `CommunityModelStateProtocol` 引用，模型刷新后入参指针不变 → 内容被跳过重绘，
    /// 表现为「下拉刷新成功但页面不变」「分页追加后列表不更新」。
    func testExploreContentViewsTakeValueSnapshotsInsteadOfModelReference() throws {
        let page = try source("iov/Module/Community/Page/CommunityPage.swift")

        let contentView = try section(of: page,
                                      from: "struct ContentView: View {",
                                      to: "struct ChannelBar: View {")
        XCTAssertFalse(contentView.contains("CommunityModelStateProtocol"),
                       "ContentView 不得持有模型引用，必须以值入参")
        XCTAssertTrue(contentView.contains("let page: ExplorePageViewState?"),
                      "ContentView 必须以页面快照作为入参")
        XCTAssertTrue(contentView.contains("lastUpdateTime: lastRefreshedAt"),
                      "下拉头部时间戳必须由模型值驱动")

        let content = try section(of: page,
                                  from: "struct Content: View {",
                                  to: "// MARK: - 状态视图")
        XCTAssertFalse(content.contains("CommunityModelStateProtocol"),
                       "Content 不得持有模型引用，必须以值入参")
        XCTAssertTrue(content.contains("let loadingMoreComponentIds: Set<String>"),
                      "分页加载态必须以值入参，保证追加后重绘")
    }

    private func section(of text: String, from start: String, to end: String) throws -> String {
        guard let startRange = text.range(of: start),
              let endRange = text.range(of: end, range: startRange.upperBound..<text.endIndex) else {
            throw NSError(domain: "CommunitySourceScanTests", code: 1,
                          userInfo: [NSLocalizedDescriptionKey: "找不到 \(start) / \(end) 片段"])
        }
        return String(text[startRange.lowerBound..<endRange.lowerBound])
    }

    // MARK: - 双语文案

    func testCommunityLocalizationKeysExistInBothLanguages() throws {
        let model = try source("iov/Theme/L10n.swift")
        let usedKeys = regexMatches(pattern: "L10n\\.(community_[a-z_]+)", in: try allCommunitySources())
        let declaredKeys = regexMatches(pattern: "L10n\\.(community_[a-z_]+)", in: model)
        let keys = Set(usedKeys + declaredKeys)
        XCTAssertFalse(keys.isEmpty)

        let zh = try source("zh-Hans.lproj/Localizable.strings")
        let en = try source("en.lproj/Localizable.strings")
        for key in keys {
            XCTAssertTrue(zh.contains("\"\(key)\""), "zh-Hans 缺少 \(key)")
            XCTAssertTrue(en.contains("\"\(key)\""), "en 缺少 \(key)")
        }
    }

    private func regexMatches(pattern: String, in text: String) -> [String] {
        guard let regex = try? NSRegularExpression(pattern: pattern) else { return [] }
        let range = NSRange(text.startIndex..<text.endIndex, in: text)
        return regex.matches(in: text, range: range).compactMap { match in
            guard let keyRange = Range(match.range(at: 1), in: text) else { return nil }
            return String(text[keyRange])
        }
    }
}
