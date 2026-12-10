//
//  ExploreImageGalleryTests.swift
//  iovTests
//
//  Created by CR IOS-APP-DSN-CR-028 on 2026/12/10.
//

import XCTest
@testable import iov

/// §36.6：全屏图集（R-028-5）纯逻辑与纪律扫描。
final class ExploreImageGalleryTests: XCTestCase {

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

    private func image(width: Int? = 1200, height: Int? = 900) -> ExploreImageViewState {
        ExploreImageViewState(url: URL(string: "https://example.com/a.png"),
                              width: width,
                              height: height,
                              mime: "image/png",
                              size: 1024)
    }

    // MARK: - 下标钳制

    func testClampedIndexHandlesEmptyNegativeAndOverflow() {
        XCTAssertEqual(ExploreImageGalleryMath.clampedIndex(0, count: 0), 0, "空图集归零")
        XCTAssertEqual(ExploreImageGalleryMath.clampedIndex(3, count: 0), 0, "空图集归零")
        XCTAssertEqual(ExploreImageGalleryMath.clampedIndex(-2, count: 3), 0, "负数归零")
        XCTAssertEqual(ExploreImageGalleryMath.clampedIndex(1, count: 3), 1, "合法下标保持")
        XCTAssertEqual(ExploreImageGalleryMath.clampedIndex(9, count: 3), 2, "越界取末张")
    }

    func testContextClampsInitialIndexAtConstruction() {
        let images = [image(), image(), image()]
        XCTAssertEqual(ExploreImageGalleryContext(images: images, initialIndex: 99).initialIndex, 2)
        XCTAssertEqual(ExploreImageGalleryContext(images: images, initialIndex: -1).initialIndex, 0)
        XCTAssertEqual(ExploreImageGalleryContext(images: [], initialIndex: 5).initialIndex, 0)
    }

    // MARK: - 宽高比

    func testAspectRatioUsesDeclaredSize() {
        XCTAssertEqual(ExploreImageGalleryMath.aspectRatio(width: 1200, height: 600), 2, accuracy: 0.0001)
        XCTAssertEqual(ExploreImageGalleryMath.aspectRatio(width: 300, height: 400), 0.75, accuracy: 0.0001)
    }

    func testAspectRatioFallsBackToFourThirdsWhenSizeMissingOrInvalid() {
        XCTAssertEqual(ExploreImageGalleryMath.aspectRatio(width: nil, height: 900),
                       ExploreImageGalleryMath.fallbackAspectRatio, accuracy: 0.0001)
        XCTAssertEqual(ExploreImageGalleryMath.aspectRatio(width: 1200, height: nil),
                       ExploreImageGalleryMath.fallbackAspectRatio, accuracy: 0.0001)
        XCTAssertEqual(ExploreImageGalleryMath.aspectRatio(width: 0, height: 0),
                       ExploreImageGalleryMath.fallbackAspectRatio, accuracy: 0.0001)
        XCTAssertEqual(ExploreImageGalleryMath.aspectRatio(width: -1, height: 900),
                       ExploreImageGalleryMath.fallbackAspectRatio, accuracy: 0.0001)
        XCTAssertEqual(ExploreImageGalleryMath.aspectRatio(for: image(width: nil, height: nil)),
                       ExploreImageGalleryMath.fallbackAspectRatio, accuracy: 0.0001)
        XCTAssertEqual(ExploreImageGalleryMath.fallbackAspectRatio, 4.0 / 3.0, accuracy: 0.0001)
    }

    // MARK: - 缩放 / 位移

    func testScaleIsClampedToSupportedRange() {
        XCTAssertEqual(ExploreImageGalleryMath.clampedScale(0.2), 1)
        XCTAssertEqual(ExploreImageGalleryMath.clampedScale(9), 4)
        XCTAssertEqual(ExploreImageGalleryMath.clampedScale(2.5), 2.5)
        XCTAssertEqual(ExploreImageGalleryMath.clampedScale(.nan), 1, "非法值回退最小缩放")
    }

    func testDoubleTapTogglesBetweenFitAndZoom() {
        XCTAssertEqual(ExploreImageGalleryMath.toggledScale(current: 1), ExploreImageGalleryMath.doubleTapScale)
        XCTAssertEqual(ExploreImageGalleryMath.toggledScale(current: 2.5), 1)
        XCTAssertEqual(ExploreImageGalleryMath.toggledScale(current: 4), 1)
    }

    func testOffsetIsResetWhenNotZoomedAndClampedWhenZoomed() {
        let size = CGSize(width: 300, height: 400)
        XCTAssertEqual(ExploreImageGalleryMath.clampedOffset(CGSize(width: 80, height: 80), in: size, scale: 1), .zero)

        let limit = ExploreImageGalleryMath.maximumOffset(in: size, scale: 3)
        XCTAssertEqual(limit.width, 300, accuracy: 0.0001, "3x 时水平可拖动上限为宽度")
        XCTAssertEqual(limit.height, 400, accuracy: 0.0001)

        let clamped = ExploreImageGalleryMath.clampedOffset(CGSize(width: 9_999, height: -9_999), in: size, scale: 3)
        XCTAssertEqual(clamped.width, limit.width, accuracy: 0.0001)
        XCTAssertEqual(clamped.height, -limit.height, accuracy: 0.0001)
    }

    func testPageTextIsOneBased() {
        XCTAssertEqual(ExploreImageGalleryMath.pageText(index: 0, count: 3), "1/3")
        XCTAssertEqual(ExploreImageGalleryMath.pageText(index: 2, count: 3), "3/3")
        XCTAssertEqual(ExploreImageGalleryMath.pageText(index: 9, count: 3), "3/3", "越界也显示末张")
    }

    // MARK: - 纪律扫描

    func testGallerySourceUsesSystemPagingZoomAndClose() throws {
        let gallery = try source("iov/Component/Image/ExploreImageGalleryView.swift")

        XCTAssertTrue(gallery.contains("fullScreenCover(item:"), "统一以 fullScreenCover 呈现")
        XCTAssertTrue(gallery.contains("TabView(selection:"), "分页使用 TabView")
        XCTAssertTrue(gallery.contains(".tabViewStyle(.page"), "必须为 page 分页样式")
        XCTAssertTrue(gallery.contains("MagnificationGesture()"), "必须支持捏合放大")
        XCTAssertTrue(gallery.contains(".onTapGesture(count: 2)"), "必须支持双击放大")
        XCTAssertTrue(gallery.contains("ExploreImageGalleryMath.pageText"), "必须渲染页码")
        XCTAssertTrue(gallery.contains("community_image_gallery_close"), "必须提供关闭按钮")

        for thirdParty in ["SKPhotoBrowser", "JXPhotoBrowser", "YBImageBrowser", "ImageViewer"] {
            XCTAssertFalse(gallery.contains(thirdParty), "不得引入第三方图集库：\(thirdParty)")
        }
    }

    func testGalleryHandlesUnavailableImageWithoutForceUnwrap() throws {
        let gallery = try source("iov/Component/Image/ExploreImageGalleryView.swift")

        XCTAssertTrue(gallery.contains("image.isAvailable"), "不可用图片必须走占位分支")
        XCTAssertTrue(gallery.contains("explore_image_unavailable"), "占位文案与卡片保持一致")
        XCTAssertFalse(gallery.contains("image.url!"), "URL 不得强制解包")
        XCTAssertFalse(gallery.contains("KFImage(image.url!)"), "URL 不得强制解包")
    }

    func testGalleryContextIsIdentifiableForFullScreenCover() throws {
        let gallery = try source("iov/Component/Image/ExploreImageGalleryView.swift")
        XCTAssertTrue(gallery.contains("struct ExploreImageGalleryContext: Identifiable, Equatable"))
        XCTAssertTrue(gallery.contains("let id: UUID"))
    }
}
