//
//  CommunityPostDetailViewTests.swift
//  iovTests
//
//  Created by CR IOS-APP-DSN-CR-028 on 2026/12/10.
//

import XCTest
@testable import iov

/// §36.4～§36.6：信息流卡片点击分流、详情头部（正文不限行 / 全宽大图 / 无卡片框）纪律扫描。
final class CommunityPostDetailViewTests: XCTestCase {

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

    private func section(of text: String, from start: String, to end: String) throws -> String {
        guard let startRange = text.range(of: start),
              let endRange = text.range(of: end, range: startRange.upperBound..<text.endIndex) else {
            throw NSError(domain: "CommunityPostDetailViewTests", code: 1,
                          userInfo: [NSLocalizedDescriptionKey: "找不到 \(start) / \(end) 片段"])
        }
        return String(text[startRange.lowerBound..<endRange.lowerBound])
    }

    // MARK: - 信息流卡片：图片与详情分流

    func testPostCardSplitsImageTapFromDetailTap() throws {
        let page = try source("iov/Module/Community/Page/CommunityPage_Community.swift")
        let card = try section(of: page, from: "struct CommunityPostCard: View {", to: "// MARK: - 社群行")

        XCTAssertTrue(card.contains("ExploreMediaGrid("), "信息流仍使用多图布局")
        XCTAssertTrue(card.contains("onTapImage: { index in"), "图片区必须回传点击张")
        XCTAssertTrue(card.contains("openGallery(at: index)"), "点击图片打开图集并定位")
        XCTAssertTrue(card.contains("ExploreImageGalleryContext(images: item.images"), "图集以帖子图集为数据源")
        XCTAssertTrue(card.contains(".exploreImageGallery($gallery)"), "卡片必须挂全屏图集")
        XCTAssertTrue(card.contains("action(item.target)"), "正文 / 话题仍跳帖子详情")
        XCTAssertTrue(card.contains("private func detailButton"), "详情点击区独立成按钮")
        XCTAssertTrue(card.contains(".lineLimit(6)"), "信息流仍保留正文截断（INV-028-2）")
    }

    func testMediaGridReportsRealIndexForEachLayout() throws {
        let views = try source("iov/Component/Explore/ExploreCardViews.swift")
        let grid = try section(of: views, from: "struct ExploreMediaGrid: View {", to: "// MARK: - 组件标题")

        XCTAssertTrue(grid.contains("var onTapImage: ((Int) -> Void)?"), "多图布局必须支持点击回调")
        XCTAssertTrue(grid.contains("tappableCell(images[0],\n                             index: 0"), "单图 / 一大两小首图下标为 0")
        XCTAssertTrue(grid.contains("index: offset + 1"), "一大两小右侧两张从下标 1 起")
        XCTAssertTrue(grid.contains(".onTapGesture { onTapImage(index) }"), "手势必须回传真实下标")
        XCTAssertTrue(grid.contains("accessibilityAddTraits(.isButton)"), "图片点击区需声明按钮语义")
    }

    // MARK: - 详情头部

    func testPostDetailViewUsesDedicatedHeader() throws {
        let view = try source("iov/Module/Community/Sub/Post/View/CommunityPostView.swift")
        XCTAssertTrue(view.contains("CommunityPostDetailHeader(post:"), "详情页必须使用独立头部")
        XCTAssertFalse(view.contains("CommunityPostCard(item:"), "详情页不得再复用信息流卡片")
    }

    func testDetailHeaderShowsFullContentWithoutLineLimit() throws {
        let header = try source("iov/Module/Community/Sub/Post/View/CommunityPostDetailHeader.swift")
        let contentSection = try section(of: header,
                                         from: "if let content = post.content, !content.isEmpty {",
                                         to: "if !post.images.isEmpty {")

        XCTAssertTrue(contentSection.contains("Text(content)"), "正文以全文渲染")
        XCTAssertFalse(contentSection.contains("lineLimit"), "正文不得截断（R-028-2）")
        XCTAssertFalse(header.contains("lineLimit(6)"), "详情头部不得沿用信息流 6 行截断")
    }

    func testDetailHeaderRendersImagesInOrderWithAspectRatio() throws {
        let header = try source("iov/Module/Community/Sub/Post/View/CommunityPostDetailHeader.swift")

        XCTAssertTrue(header.contains("ForEach(Array(post.images.enumerated())"), "图片按图集顺序逐张渲染")
        XCTAssertTrue(header.contains("ExploreImageGalleryMath.aspectRatio(for: image)"), "按 width/height 比例展示")
        XCTAssertTrue(header.contains("openGallery(at: index)"), "图片点击进入图集并定位该张")
        XCTAssertTrue(header.contains("CommunityPostDetailHeader"),
                      "头部类型存在")
        XCTAssertFalse(header.contains("ExploreMediaGrid"), "详情不得使用九宫格 / 拼块（R-028-3）")
    }

    func testDetailHeaderDropsCardChromeAndUsesDividers() throws {
        let header = try source("iov/Module/Community/Sub/Post/View/CommunityPostDetailHeader.swift")

        XCTAssertFalse(header.contains("appCardStyle"), "详情不得套卡片框（R-028-4）")
        XCTAssertTrue(header.contains("AppTheme.layout.borderWidth"), "分层需使用细分割线")
        XCTAssertTrue(header.contains("Rectangle()"), "分割线为细线")
        XCTAssertFalse(header.contains("L10n.community_view"), "浏览数不进详情（CR-034 口径）")
        XCTAssertFalse(header.contains("post.viewCount"), "详情不再渲染浏览数")
        XCTAssertTrue(header.contains("L10n.community_like"), "点赞数保留")
        XCTAssertTrue(header.contains("L10n.community_comment"), "评论数保留")
        XCTAssertTrue(header.contains("CommunityDateFormatter.string(from: createdAt)"), "时间独立成行")
    }

    func testDetailHeaderKeepsOptionalFieldsHonest() throws {
        let header = try source("iov/Module/Community/Sub/Post/View/CommunityPostDetailHeader.swift")

        XCTAssertTrue(header.contains("if let likeCount = post.likeCount"), "计数缺失不渲染")
        XCTAssertTrue(header.contains("if let commentCount = post.commentCount"), "计数缺失不渲染")
        XCTAssertTrue(header.contains("if let createdAt = post.createdAt"), "时间缺失不渲染")
        XCTAssertFalse(header.contains("?? 0"), "缺失计数不用 0 冒充（INV-028-1）")
    }
}
