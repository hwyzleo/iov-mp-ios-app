//
//  CommunityFollowSourceScanTests.swift
//  iovTests
//
//  Created by CR IOS-APP-DSN-CR-034 on 2026/12/12.
//

import XCTest
@testable import iov

/// §42.8：关注 / 粉丝 / 他人主页的纪律扫描（端点集中、无 mock、不比较业务码、入口经 Intent、双语文案）。
final class CommunityFollowSourceScanTests: XCTestCase {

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

    private func slice(_ text: String, from: String, to: String) throws -> String {
        guard let start = text.range(of: from) else {
            throw NSError(domain: "SourceScan", code: 1)
        }
        guard let end = text.range(of: to, range: start.upperBound..<text.endIndex) else {
            throw NSError(domain: "SourceScan", code: 2)
        }
        return String(text[start.lowerBound..<end.lowerBound])
    }

    // MARK: - 端点集中与无 mock

    func testFollowEndpointsLiveInTspApi() throws {
        let api = try source("iov/Data/Http/TspApi.swift")

        XCTAssertTrue(api.contains("commFollow(targetUserId:"))
        XCTAssertTrue(api.contains("commUnfollow(targetUserId:"))
        XCTAssertTrue(api.contains("/followers"))
        XCTAssertTrue(api.contains("/following"))
        XCTAssertTrue(api.contains("\"/follow\""))
    }

    func testNoMockOrFakeCommunityServiceInAppSources() throws {
        let paths = [
            "iov/Domain/Community/CommunityServiceProtocol.swift",
            "iov/Domain/Community/RealCommunityService.swift",
            "iov/Module/Community/Sub/UserProfile/Intent/CommunityUserProfileIntent.swift",
            "iov/Module/My/Sub/MyFollowing/Intent/MyFollowingIntent.swift",
            "iov/Module/My/Sub/MyFollowers/Intent/MyFollowersIntent.swift"
        ]
        let sources = try paths.map { try source($0) }.joined(separator: "\n")

        XCTAssertFalse(sources.contains("MockCommunityService"), "不提供 mock 成功实现")
        XCTAssertFalse(sources.contains("FakeCommunityService"), "生产代码不得引用测试替身")
        XCTAssertTrue(sources.contains("RealCommunityService"), "真实实现在 Data 层唯一出口")
    }

    // MARK: - 页面与 Intent 不碰网络 / 不比较业务码

    func testFollowScreensDoNotTouchNetworkOrCodes() throws {
        let paths = [
            "iov/Module/Community/Sub/UserProfile/View/CommunityUserProfileView.swift",
            "iov/Module/Community/Sub/UserProfile/Intent/CommunityUserProfileIntent.swift",
            "iov/Module/Community/Sub/UserProfile/Model/CommunityUserProfileModel.swift",
            "iov/Module/My/Sub/MyFollowing/View/MyFollowingView.swift",
            "iov/Module/My/Sub/MyFollowing/Intent/MyFollowingIntent.swift",
            "iov/Module/My/Sub/MyFollowers/View/MyFollowersView.swift",
            "iov/Module/My/Sub/MyFollowers/Intent/MyFollowersIntent.swift"
        ]
        let sources = try paths.map { try source($0) }.joined(separator: "\n")

        XCTAssertFalse(sources.contains("TspApi."), "页面 / Intent 不得直接访问网络层")
        XCTAssertFalse(sources.contains("commBasePath"), "端点只在 TspApi 内拼接")
        XCTAssertFalse(sources.contains("\"1040"), "不得比较 104xxx 业务码字符串")
        XCTAssertFalse(sources.contains("ProfileVisibility =="), "可见性由服务端事实表达，不本地推断")
    }

    // MARK: - 入口纪律

    func testFollowEntrypointsGoThroughIntent() throws {
        let postView = try source("iov/Module/Community/Sub/Post/View/CommunityPostView.swift")
        XCTAssertTrue(postView.contains("intent.onTapUser("), "帖子 / 评论作者点击必须经 Intent")
        XCTAssertTrue(postView.contains("intent.onTapEdit()"), "既有作者动作不受影响")

        let searchView = try source("iov/Module/Community/Sub/Search/View/CommunitySearchView.swift")
        XCTAssertTrue(searchView.contains("intent.onTapUser(item.userId)"), "搜索结果用户条目经 Intent 进入主页")

        let profileView = try source("iov/Module/Community/Sub/UserProfile/View/CommunityUserProfileView.swift")
        XCTAssertTrue(profileView.contains("intent.follow()"))
        XCTAssertTrue(profileView.contains("intent.unfollow()"))
        XCTAssertTrue(profileView.contains("login.requireLogin"), "关注 / 取关必须走登录门禁")
        XCTAssertTrue(profileView.contains("isConfirmingUnfollow"), "取关必须二次确认")
    }

    func testMyPageFollowEntriesWiredToRouter() throws {
        let login = try source("iov/Module/My/Page/MyPage_Login.swift")
        let page = try source("iov/Module/My/Page/MyPage.swift")
        let intent = try source("iov/Module/My/Intent/MyIntent.swift")
        let model = try source("iov/Module/My/Model/MyModel.swift")
        let router = try source("iov/Module/My/MyRouter.swift")

        XCTAssertTrue(login.contains("tapFollowingAction"))
        XCTAssertTrue(login.contains("tapFollowersAction"))
        XCTAssertTrue(login.contains("StatItem(count: user.collectionCount, labelKey: \"favorites\")"),
                      "收藏仍为纯展示（本期不做收藏列表）")
        XCTAssertTrue(page.contains("tapFollowingAction: { intent.onTapMyFollowing() }"))
        XCTAssertTrue(page.contains("tapFollowersAction: { intent.onTapMyFollowers() }"))
        XCTAssertTrue(intent.contains("routeToMyFollowing()"))
        XCTAssertTrue(intent.contains("routeToMyFollowers()"))
        XCTAssertTrue(model.contains(".myFollowing"))
        XCTAssertTrue(model.contains(".myFollowers"))
        XCTAssertTrue(router.contains("MyFollowingView.build()"))
        XCTAssertTrue(router.contains("MyFollowersView.build()"))
    }

    /// 回归守卫：空态 / 加载态不回缩为固有高度，否则整页会在屏幕中央塌陷（上下大片黑边）
    func testFollowPagesFillScreenHeight() throws {
        let paths = [
            "iov/Module/My/Sub/MyFollowers/View/MyFollowersView.swift",
            "iov/Module/My/Sub/MyFollowing/View/MyFollowingView.swift",
            "iov/Module/My/Sub/MyPosts/View/MyPostsView.swift",
            "iov/Module/Community/Sub/UserProfile/View/CommunityUserProfileView.swift"
        ]
        for path in paths {
            let source = try source(path)
            XCTAssertTrue(source.contains(".frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)"),
                          "\(path) 必须撑满安全区（空态 / 加载态也不得塌陷）")
            let emptyBlock = source.range(of: "if state.items.isEmpty") ?? source.range(of: "if state.posts.isEmpty")
            XCTAssertNotNil(emptyBlock, "\(path) 应保留空态分支")
        }
    }

    /// 帖子列表（社区流 / 群帖子 / 搜索结果）作者头像也应进入他人主页
    func testPostListAuthorEntrypointsGoThroughIntent() throws {
        let card = try source("iov/Module/Community/Page/CommunityPage_Community.swift")
        XCTAssertTrue(card.contains("var onTapAuthor: ((String) -> Void)?"), "帖子卡作者区提供可点回调")
        XCTAssertTrue(card.contains("onTapAuthor(raw)"), "作者区点击回调传 userId")
        XCTAssertTrue(card.contains("authorButton"), "作者行须走可点封装（时间不在此点击区）")

        let page = try source("iov/Module/Community/Page/CommunityPage.swift")
        XCTAssertTrue(page.contains("onTapAuthor: { intent.onTapUser($0) }"), "社区流作者点击经 Intent")

        let groupView = try source("iov/Module/Community/Sub/Group/View/CommunityGroupView.swift")
        XCTAssertTrue(groupView.contains("onTapAuthor: { intent.onTapUser($0) }"), "群帖子作者点击经 Intent")

        let searchView = try source("iov/Module/Community/Sub/Search/View/CommunitySearchView.swift")
        XCTAssertTrue(searchView.contains("onTapAuthor: { intent.onTapUser($0) }"), "搜索结果帖子作者点击经 Intent")
    }

    func testProfileListRowsRouteToUserProfile() throws {
        let followingRouter = try source("iov/Module/My/Sub/MyFollowing/Router/MyFollowingRouter.swift")
        let followersRouter = try source("iov/Module/My/Sub/MyFollowers/Router/MyFollowersRouter.swift")
        let postRouter = try source("iov/Module/Community/Sub/Post/Router/CommunityPostRouter.swift")
        let searchRouter = try source("iov/Module/Community/Sub/Search/Router/CommunitySearchRouter.swift")
        let communityRouter = try source("iov/Module/Community/Router/CommunityRouter.swift")
        let groupRouter = try source("iov/Module/Community/Sub/Group/Router/CommunityGroupRouter.swift")

        for router in [followingRouter, followersRouter, postRouter, searchRouter, communityRouter, groupRouter] {
            XCTAssertTrue(router.contains("case userProfile(userId: String)"))
            XCTAssertTrue(router.contains("CommunityUserProfileView.build(userId: userId)"))
        }
    }

    // MARK: - 卡片版式（作者右侧关注按钮 / 时间下移 / 计数右侧 / 去掉浏览数）

    func testPostCardLayoutMovesTimeToFooterAndDropsViewCount() throws {
        let file = try source("iov/Module/Community/Page/CommunityPage_Community.swift")
        let card = try slice(file, from: "struct CommunityPostCard: View", to: "struct CommunityGroupRow")

        XCTAssertFalse(card.contains("item.viewCount"), "卡片不再渲染浏览数")
        XCTAssertFalse(card.contains("community_view"), "卡片不再使用浏览数文案")

        let header = try source("iov/Module/Community/Sub/Post/View/CommunityPostDetailHeader.swift")
        XCTAssertFalse(header.contains("post.viewCount"), "详情头部不再渲染浏览数")
        XCTAssertFalse(header.contains("community_view"), "详情头部不再使用浏览数文案")

        let footer = try slice(card, from: "private var footer", to: "private func metric")
        XCTAssertTrue(footer.contains("CommunityDateFormatter.string(from: createdAt)"),
                      "时间移到卡片底部左侧")
        let commentIndex = footer.range(of: "community_comment")?.lowerBound
        let likeIndex = footer.range(of: "community_like")?.lowerBound
        XCTAssertNotNil(commentIndex)
        XCTAssertNotNil(likeIndex)
        if let commentIndex = commentIndex, let likeIndex = likeIndex {
            XCTAssertTrue(commentIndex < likeIndex, "底部右侧顺序为评论数 → 点赞数")
        }
        XCTAssertTrue(footer.contains("Spacer(minLength: AppTheme.layout.compactPadding)"),
                      "时间为左、计数为右")
        XCTAssertFalse(footer.contains("community_view"))
    }

    func testPostCardFollowButtonSitsNextToNicknameAndNeedsKnownState() throws {
        let file = try source("iov/Module/Community/Page/CommunityPage_Community.swift")
        let card = try slice(file, from: "struct CommunityPostCard: View", to: "struct CommunityGroupRow")

        XCTAssertTrue(card.contains("var onTapFollow: ((String, Bool) -> Void)?"), "昵称右侧关注按钮回调（含当前关注态）")
        XCTAssertTrue(card.contains("if let followed = item.followed"), "关注态未知（nil）时不渲染按钮，不伪造")
        XCTAssertTrue(card.contains("userId != currentUserID"), "本人帖子不展示关注按钮")
        XCTAssertTrue(card.contains("CommunityFollowButton(followed: followed"),
                      "卡片复用统一关注按钮组件")
        let button = try source("iov/Component/Community/CommunityFollowButton.swift")
        XCTAssertTrue(button.contains("community_user_following"))
        XCTAssertTrue(button.contains("community_user_follow"))

        let authorRow = try slice(card, from: "private var authorRow", to: "private var followButton")
        let authorIndex = authorRow.range(of: "authorButton")?.lowerBound
        let spacerIndex = authorRow.range(of: "Spacer(")?.lowerBound
        let followIndex = authorRow.range(of: "followButton")?.lowerBound
        XCTAssertNotNil(authorIndex)
        XCTAssertNotNil(spacerIndex)
        XCTAssertNotNil(followIndex)
        if let authorIndex = authorIndex, let spacerIndex = spacerIndex, let followIndex = followIndex {
            XCTAssertTrue(authorIndex < spacerIndex && spacerIndex < followIndex,
                          "关注按钮居右（作者区 — Spacer — 关注按钮），不跟在昵称后")
        }
    }

    func testGroupPostsWireCardFollowThroughIntentAndLoginGate() throws {
        let view = try source("iov/Module/Community/Sub/Group/View/CommunityGroupView.swift")

        XCTAssertTrue(view.contains("onTapFollow: { userId, followed in requestFollow(userId, isFollowed: followed) }"))
        XCTAssertTrue(view.contains("isFollowBusy: state.followingUserIds.contains"))
        XCTAssertTrue(view.contains("login.requireLogin"), "未登录先登录并续跑")
        XCTAssertTrue(view.contains("pendingUnfollowUserId"), "取关必须二次确认")
    }

    func testCommunityFeedWiresCardFollowThroughIntentAndLoginGate() throws {
        let page = try source("iov/Module/Community/Page/CommunityPage.swift")
        let feed = try source("iov/Module/Community/Page/CommunityPage_Community.swift")

        XCTAssertTrue(feed.contains("let onTapFollow: (String, Bool) -> Void"), "社区流组件透传关注回调")
        XCTAssertTrue(feed.contains("isFollowBusy: followingUserIds.contains(item.userId ?? \"\")"))
        XCTAssertTrue(page.contains("onTapFollow: requestFollow"), "社区流卡片关注经外层门禁")
        XCTAssertTrue(page.contains("requestFollow(_ userId: String, isFollowed: Bool)"))
        XCTAssertTrue(page.contains("login.requireLogin"), "未登录先登录并续跑")
        XCTAssertTrue(page.contains("pendingUnfollowUserId"), "取关必须二次确认")
        XCTAssertTrue(page.contains("state.followError"), "关注失败非阻塞提示")
        XCTAssertTrue(page.contains("intent.onTapFollow(userId: userId)"))
    }

    func testDetailHeaderShowsFollowButtonNextToAuthor() throws {
        let header = try source("iov/Module/Community/Sub/Post/View/CommunityPostDetailHeader.swift")
        XCTAssertTrue(header.contains("var onTapFollow: ((String, Bool) -> Void)?"))
        XCTAssertTrue(header.contains("if let followed = post.followed"), "关注态未知不渲染按钮")
        XCTAssertTrue(header.contains("userId != currentUserID"), "本人帖子不展示")
        XCTAssertTrue(header.contains("CommunityFollowButton(followed: followed"))
        let authorRow = try slice(header, from: "private var authorRow", to: "/// 作者行最右侧关注按钮")
        XCTAssertTrue(authorRow.contains("onTapAuthor?()"))
        let spacerIndex = authorRow.range(of: "Spacer(")?.lowerBound
        let followIndex = authorRow.range(of: "followButton")?.lowerBound
        XCTAssertNotNil(spacerIndex)
        XCTAssertNotNil(followIndex)
        if let spacerIndex = spacerIndex, let followIndex = followIndex {
            XCTAssertTrue(spacerIndex < followIndex, "详情头部关注按钮居右（Spacer — 关注按钮）")
        }
    }

    func testDetailPageWiresFollowThroughIntentAndLoginGate() throws {
        let view = try source("iov/Module/Community/Sub/Post/View/CommunityPostView.swift")
        XCTAssertTrue(view.contains("onTapFollow: requestFollow"))
        XCTAssertTrue(view.contains("isFollowBusy: state.followingUserIds.contains"))
        XCTAssertTrue(view.contains("private func requestFollow(_ userId: String, isFollowed: Bool)"))
        XCTAssertTrue(view.contains("login.requireLogin"))
        XCTAssertTrue(view.contains("pendingUnfollowUserId"))
        XCTAssertTrue(view.contains("intent.onTapFollow(userId: userId)"))
    }

    func testSearchPostsWireCardFollowThroughIntentAndLoginGate() throws {
        let view = try source("iov/Module/Community/Sub/Search/View/CommunitySearchView.swift")
        XCTAssertTrue(view.contains("onTapFollow: requestFollow"))
        XCTAssertTrue(view.contains("isFollowBusy: state.followingUserIds.contains"))
        XCTAssertTrue(view.contains("func requestFollow(_ userId: String, isFollowed: Bool)"))
        XCTAssertTrue(view.contains("login.requireLogin"))
        XCTAssertTrue(view.contains("pendingUnfollowUserId"))
        XCTAssertTrue(view.contains("state.followError"))
    }

    // MARK: - 双语 key 齐全

    func testFollowLocalizationKeysExistInBothLanguages() throws {
        let keys = [
            "community_user_profile_title",
            "community_user_follow",
            "community_user_following",
            "community_user_unfollow",
            "community_user_unfollow_confirm",
            "community_user_profile_invisible",
            "community_user_profile_empty_posts",
            "community_user_posts_title",
            "my_following_title",
            "my_followers_title",
            "my_follow_list_empty",
            "my_follow_list_follow",
            "my_follow_list_follow_back"
        ]

        let zh = try source("zh-Hans.lproj/Localizable.strings")
        let en = try source("en.lproj/Localizable.strings")
        let l10n = try source("iov/Theme/L10n.swift")

        for key in keys {
            XCTAssertTrue(zh.contains("\"\(key)\" = "), "zh-Hans 缺少 \(key)")
            XCTAssertTrue(en.contains("\"\(key)\" = "), "en 缺少 \(key)")
            XCTAssertTrue(l10n.contains("LocalizedStringKey(\"\(key)\")"), "L10n 缺少 \(key)")
        }
    }

    func testLocalizableStringsKeySetsMatch() throws {
        func keys(_ text: String) -> Set<String> {
            let pattern = try! NSRegularExpression(pattern: "^\"([^\"]+)\"\\s*=", options: [.anchorsMatchLines])
            let range = NSRange(text.startIndex..<text.endIndex, in: text)
            return Set(pattern.matches(in: text, range: range).compactMap { match in
                guard let range = Range(match.range(at: 1), in: text) else { return nil }
                return String(text[range])
            })
        }

        let zh = keys(try source("zh-Hans.lproj/Localizable.strings"))
        let en = keys(try source("en.lproj/Localizable.strings"))

        XCTAssertEqual(zh, en, "两套 Localizable.strings key 集合必须一致")
    }
}
