//
//  ExploreImageGalleryView.swift
//  iov
//
//  Created by CR IOS-APP-DSN-CR-028 on 2026/12/10.
//

import SwiftUI
import Kingfisher

// MARK: - 图集上下文

/// 全屏图集上下文：由信息流卡片 / 帖子详情头部 / 群帖子列表注入，`fullScreenCover(item:)` 直接消费。
///
/// `initialIndex` 在构造时按图集张数钳制，避免越界下标导致 render 崩溃。
struct ExploreImageGalleryContext: Identifiable, Equatable {
    let id: UUID
    let images: [ExploreImageViewState]
    let initialIndex: Int
    let accessibilityLabel: String?

    init(images: [ExploreImageViewState],
         initialIndex: Int = 0,
         accessibilityLabel: String? = nil) {
        self.id = UUID()
        self.images = images
        self.initialIndex = ExploreImageGalleryMath.clampedIndex(initialIndex, count: images.count)
        self.accessibilityLabel = accessibilityLabel
    }
}

// MARK: - 纯逻辑（可单测）

/// 图集几何与状态计算：与 SwiftUI 解耦，便于单元测试（R-028-5）。
enum ExploreImageGalleryMath {
    static let minimumScale: CGFloat = 1
    static let maximumScale: CGFloat = 4
    static let doubleTapScale: CGFloat = 2.5
    /// 缺省宽高比：需求规定缺尺寸回退 4:3
    static let fallbackAspectRatio: CGFloat = 4.0 / 3.0
    /// 判定「已放大」的阈值，避免浮点误差导致手势被误判
    static let zoomedThreshold: CGFloat = 1.01

    /// 初始下标钳制：空集返回 0，负数归零，越界取末张
    static func clampedIndex(_ index: Int, count: Int) -> Int {
        guard count > 0 else { return 0 }
        return min(max(index, 0), count - 1)
    }

    /// 宽高比：宽高均大于 0 才采信，否则回退 4:3
    static func aspectRatio(width: Int?, height: Int?, fallback: CGFloat = ExploreImageGalleryMath.fallbackAspectRatio) -> CGFloat {
        guard let width = width, let height = height, width > 0, height > 0 else {
            return fallback
        }
        return CGFloat(width) / CGFloat(height)
    }

    static func aspectRatio(for image: ExploreImageViewState) -> CGFloat {
        return aspectRatio(width: image.width, height: image.height)
    }

    /// 缩放钳制：1x～4x
    static func clampedScale(_ scale: CGFloat) -> CGFloat {
        guard scale.isFinite else { return minimumScale }
        return min(max(scale, minimumScale), maximumScale)
    }

    /// 双击切换：已放大回 1x，未放大到 2.5x
    static func toggledScale(current: CGFloat) -> CGFloat {
        return current > zoomedThreshold ? minimumScale : doubleTapScale
    }

    /// 放大后可拖动的最大位移：图片按容器尺寸等比适配，多出的部分为可视位移上限
    static func maximumOffset(in size: CGSize, scale: CGFloat) -> CGSize {
        let ratio = max(clampedScale(scale) - 1, 0) / 2
        return CGSize(width: size.width * ratio, height: size.height * ratio)
    }

    /// 位移钳制：未放大时归零，放大时限制在可视范围内
    static func clampedOffset(_ offset: CGSize, in size: CGSize, scale: CGFloat) -> CGSize {
        guard scale > zoomedThreshold else { return .zero }
        let limit = maximumOffset(in: size, scale: scale)
        return CGSize(width: min(max(offset.width, -limit.width), limit.width),
                      height: min(max(offset.height, -limit.height), limit.height))
    }

    /// 页码文案：`i/n`（空集不渲染页码，由调用方保证）
    static func pageText(index: Int, count: Int) -> String {
        return "\(clampedIndex(index, count: count) + 1)/\(count)"
    }
}

// MARK: - 呈现修饰器

extension View {
    /// 统一的全屏图集呈现入口：调用方只需持有 `ExploreImageGalleryContext?`。
    func exploreImageGallery(_ context: Binding<ExploreImageGalleryContext?>) -> some View {
        fullScreenCover(item: context) { ctx in
            ExploreImageGalleryView(images: ctx.images,
                                    initialIndex: ctx.initialIndex,
                                    accessibilityLabel: ctx.accessibilityLabel)
        }
    }
}

// MARK: - 图集容器

/// 全屏图集（R-028-5）：黑色底 + 分页 + 页码 + 关闭；双击 / 捏合放大，放大后可拖动。
///
/// 仅使用系统组件，不引入第三方库；图片不可用时渲染占位，不崩溃、不做强行解包。
struct ExploreImageGalleryView: View {
    let images: [ExploreImageViewState]
    let accessibilityLabel: String?

    @Environment(\.dismiss) private var dismiss

    @State private var currentIndex: Int

    init(images: [ExploreImageViewState],
         initialIndex: Int = 0,
         accessibilityLabel: String? = nil) {
        self.images = images
        self.accessibilityLabel = accessibilityLabel
        _currentIndex = State(initialValue: ExploreImageGalleryMath.clampedIndex(initialIndex, count: images.count))
    }

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()

            if images.isEmpty {
                placeholder(message: L10n.explore_image_unavailable)
            } else {
                pages
            }

            chrome
        }
        .accessibilityElement(children: .contain)
    }

    // MARK: 分页

    private var pages: some View {
        TabView(selection: $currentIndex) {
            ForEach(Array(images.enumerated()), id: \.offset) { index, image in
                ExploreImageGalleryPage(image: image,
                                        accessibilityLabel: accessibilityLabel,
                                        isActive: index == currentIndex)
                    .tag(index)
            }
        }
        .tabViewStyle(.page(indexDisplayMode: .never))
        .ignoresSafeArea()
        .onChange(of: images.count) { count in
            currentIndex = ExploreImageGalleryMath.clampedIndex(currentIndex, count: count)
        }
    }

    // MARK: 覆盖层

    private var chrome: some View {
        VStack {
            HStack {
                Button(action: { dismiss() }) {
                    AppIcon(systemName: "xmark",
                            size: 18,
                            tint: AppTheme.colors.textPrimary)
                        .frame(width: 40, height: 40)
                        .background(AppTheme.colors.mask)
                        .clipShape(Circle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(Text(L10n.community_image_gallery_close))

                Spacer(minLength: 0)
            }
            .padding(.horizontal, AppTheme.layout.margin)
            .padding(.top, AppTheme.layout.compactPadding)

            Spacer(minLength: 0)

            if !images.isEmpty {
                Text(ExploreImageGalleryMath.pageText(index: currentIndex, count: images.count))
                    .font(AppTheme.fonts.subtext.weight(.semibold))
                    .monospacedDigit()
                    .foregroundColor(AppTheme.colors.textPrimary)
                    .padding(.horizontal, 14)
                    .padding(.vertical, 6)
                    .background(AppTheme.colors.mask)
                    .clipShape(RoundedRectangle(cornerRadius: AppTheme.layout.radiusBadge, style: .continuous))
                    .padding(.bottom, AppTheme.layout.sectionSpacing)
                    .accessibilityLabel(Text(L10n.community_image_gallery_page))
                    .accessibilityValue(Text(ExploreImageGalleryMath.pageText(index: currentIndex, count: images.count)))
            }
        }
    }

    private func placeholder(message: LocalizedStringKey) -> some View {
        VStack(spacing: 10) {
            AppIcon(systemName: "photo", size: 34, tint: AppTheme.colors.textTertiary)
            Text(message)
                .font(AppTheme.fonts.subtext)
                .foregroundColor(AppTheme.colors.textTertiary)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

// MARK: - 单页

/// 单个图集页：双击放大 / 捏合放大 / 放大后拖动；页码切换时重置缩放，避免带着上一张的位移。
private struct ExploreImageGalleryPage: View {
    let image: ExploreImageViewState
    let accessibilityLabel: String?
    let isActive: Bool

    @State private var scale: CGFloat = ExploreImageGalleryMath.minimumScale
    @State private var baseScale: CGFloat = ExploreImageGalleryMath.minimumScale
    @State private var offset: CGSize = .zero
    @State private var baseOffset: CGSize = .zero

    var body: some View {
        GeometryReader { proxy in
            ZStack {
                Color.black

                if image.isAvailable {
                    KFImage(image.url)
                        .placeholder { imagePlaceholder }
                        .resizable()
                        .scaledToFit()
                        .scaleEffect(scale)
                        .offset(offset)
                        .gesture(dragGesture(in: proxy.size),
                                 including: scale > ExploreImageGalleryMath.zoomedThreshold ? .all : .none)
                        .simultaneousGesture(magnificationGesture(in: proxy.size))
                        .onTapGesture(count: 2) { toggleZoom() }
                        .animation(.easeInOut(duration: 0.18), value: scale)
                } else {
                    // 图片不可用：只渲染占位，不挂手势（R-028-5 不崩溃）
                    imagePlaceholder
                }
            }
            .frame(width: proxy.size.width, height: proxy.size.height)
            .clipped()
        }
        .accessibilityLabel(Text(accessibilityLabel ?? NSLocalizedString("explore_image_unavailable", comment: "")))
        .onChange(of: isActive) { active in
            if !active { resetZoom() }
        }
    }

    private var imagePlaceholder: some View {
        VStack(spacing: 10) {
            AppIcon(systemName: "photo", size: 34, tint: AppTheme.colors.textTertiary)
            Text(L10n.explore_image_unavailable)
                .font(AppTheme.fonts.subtext)
                .foregroundColor(AppTheme.colors.textTertiary)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    // MARK: 手势

    private func dragGesture(in size: CGSize) -> some Gesture {
        DragGesture()
            .onChanged { value in
                guard scale > ExploreImageGalleryMath.zoomedThreshold else { return }
                offset = ExploreImageGalleryMath.clampedOffset(
                    CGSize(width: baseOffset.width + value.translation.width,
                           height: baseOffset.height + value.translation.height),
                    in: size,
                    scale: scale)
            }
            .onEnded { _ in
                baseOffset = offset
            }
    }

    private func magnificationGesture(in size: CGSize) -> some Gesture {
        MagnificationGesture()
            .onChanged { value in
                scale = ExploreImageGalleryMath.clampedScale(baseScale * value)
            }
            .onEnded { _ in
                scale = ExploreImageGalleryMath.clampedScale(scale)
                baseScale = scale
                offset = ExploreImageGalleryMath.clampedOffset(offset, in: size, scale: scale)
                baseOffset = offset
            }
    }

    private func toggleZoom() {
        scale = ExploreImageGalleryMath.toggledScale(current: scale)
        baseScale = scale
        if scale <= ExploreImageGalleryMath.zoomedThreshold {
            offset = .zero
            baseOffset = .zero
        }
    }

    private func resetZoom() {
        scale = ExploreImageGalleryMath.minimumScale
        baseScale = ExploreImageGalleryMath.minimumScale
        offset = .zero
        baseOffset = .zero
    }
}
