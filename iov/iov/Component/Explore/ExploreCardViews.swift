//
//  ExploreCardViews.swift
//  iov
//
//  Created by CR IOS-APP-DSN-CR-012 on 2026/11/26.
//

import SwiftUI
import Kingfisher

// MARK: - 远程图片（安全可选 URL）

struct ExploreRemoteImage: View {
    let image: ExploreImageViewState?
    /// 固定高度；设置 `aspectRatio` 时忽略该值
    var height: CGFloat? = 160
    /// 自适应比例（例如 1 表示正方形），用于网格布局
    var aspectRatio: CGFloat?
    var cornerRadius: CGFloat = AppTheme.layout.radiusMedia
    /// 逐角圆角：多图拼接（宫格）时只给外侧角上圆角，接缝处保持直角
    var cornerRadii: RectangleCornerRadii?
    /// 填满父容器（忽略 `height` / `aspectRatio`）：用于左侧/顶部贴边的封面，高度由所在行决定
    var fillsContainer: Bool
    var accessibilityLabel: String?

    init(image: ExploreImageViewState?,
         height: CGFloat? = 160,
         aspectRatio: CGFloat? = nil,
         cornerRadius: CGFloat = AppTheme.layout.radiusMedia,
         cornerRadii: RectangleCornerRadii? = nil,
         fillsContainer: Bool = false,
         accessibilityLabel: String? = nil) {
        self.image = image
        self.height = height
        self.aspectRatio = aspectRatio
        self.cornerRadius = cornerRadius
        self.cornerRadii = cornerRadii
        self.fillsContainer = fillsContainer
        self.accessibilityLabel = accessibilityLabel
    }

    var body: some View {
        roundedContent
            .accessibilityLabel(Text(accessibilityLabel ?? NSLocalizedString("explore_image_unavailable", comment: "")))
    }

    @ViewBuilder
    private var roundedContent: some View {
        if let cornerRadii = cornerRadii {
            sizedContent
                .frame(maxWidth: .infinity)
                .clipped()
                .clipShape(UnevenRoundedRectangle(cornerRadii: cornerRadii, style: .continuous))
        } else {
            sizedContent
                .frame(maxWidth: .infinity)
                .clipped()
                .cornerRadius(cornerRadius)
        }
    }

    @ViewBuilder
    private var sizedContent: some View {
        if fillsContainer {
            // 高度由父容器（所在行）决定，宽度由外部 `.frame(width:)` 约束
            imageContent
        } else if let aspectRatio = aspectRatio {
            imageContent
                .aspectRatio(aspectRatio, contentMode: .fit)
        } else {
            imageContent
                .frame(height: height ?? 160)
        }
    }

    /// 以透明容器作为布局尺寸，图片只作为 overlay，避免 `scaledToFill` 的固有宽度撑破网格。
    private var imageContent: some View {
        Color.clear
            .overlay {
                if let url = image?.url {
                    KFImage(url)
                        .placeholder { placeholder }
                        .resizable()
                        .scaledToFill()
                } else {
                    placeholder
                }
            }
    }

    private var placeholder: some View {
        ZStack {
            AppTheme.colors.surface2
            AppIcon(systemName: "photo")
                .font(.system(size: AppTheme.layout.iconSize, weight: .medium))
                .foregroundColor(AppTheme.colors.textTertiary)
        }
    }
}

// MARK: - 头像

struct ExploreAvatarView: View {
    let url: URL?
    var size: CGFloat = 28
    /// 描边色：默认取 1px 光泽边框，信息流作者行传品牌淡染
    var borderColor: Color = AppTheme.colors.border

    var body: some View {
        ZStack {
            Circle()
                .fill(AppTheme.colors.surface2)
            if let url = url {
                KFImage(url)
                    .resizable()
                    .scaledToFill()
            } else {
                AppIcon(systemName: "person.fill")
                    .font(.system(size: size * 0.45, weight: .medium))
                    .foregroundColor(AppTheme.colors.textTertiary)
            }
        }
        .frame(width: size, height: size)
        .clipShape(Circle())
        .overlay(Circle().strokeBorder(borderColor, lineWidth: AppTheme.layout.borderWidth))
    }
}

// MARK: - 多图布局

struct ExploreMediaGrid: View {
    let images: [ExploreImageViewState]
    let imageCount: Int
    let layout: ExploreImageLayout
    var accessibilityLabel: String?
    /// 图片点击回调：回传被点击图在 `images` 中的真实下标（CR-028 图集定位用）。
    /// 为 nil 时不挂手势，行为与旧版一致。
    var onTapImage: ((Int) -> Void)?

    private let spacing: CGFloat = 6

    var body: some View {
        content
    }

    @ViewBuilder
    private var content: some View {
        if images.isEmpty {
            ExploreRemoteImage(image: nil,
                               height: 160,
                               accessibilityLabel: accessibilityLabel)
        } else {
            switch layout {
            case .single:
                tappableCell(images[0],
                             index: 0,
                             height: 200,
                             cornerRadius: AppTheme.layout.radiusMedia)
            case .twoColumns:
                // 双图并排：统一 4:3，不再用固定高度造成行高跳动
                HStack(spacing: spacing) {
                    ForEach(Array(images.prefix(2).enumerated()), id: \.offset) { index, image in
                        tappableCell(image,
                                     index: index,
                                     aspectRatio: 4.0 / 3.0,
                                     cornerRadius: AppTheme.layout.radiusMedia)
                    }
                }
            case .oneLargeTwoSmall:
                HStack(spacing: spacing) {
                    tappableCell(images[0],
                                 index: 0,
                                 height: 180,
                                 cornerRadius: AppTheme.layout.radiusMedia)
                    VStack(spacing: spacing) {
                        ForEach(Array(images.dropFirst().prefix(2).enumerated()), id: \.offset) { offset, image in
                            // 大图占 1 张，右侧两张从下标 1 起
                            tappableCell(image,
                                         index: offset + 1,
                                         height: 88,
                                         cornerRadius: AppTheme.layout.radiusMedia)
                        }
                    }
                    .frame(maxWidth: .infinity)
                }
            case .twoByTwo:
                grid(columns: 2, maxCount: 4, aspectRatio: 1)
            case .threeColumns:
                grid(columns: 3, maxCount: 9, aspectRatio: 1)
            case .nineGridWithCount:
                grid(columns: 3, maxCount: 9, aspectRatio: 1, overlayTotal: imageCount > 9 ? imageCount : nil)
            }
        }
    }

    private func grid(columns: Int, maxCount: Int, height: CGFloat? = nil, aspectRatio: CGFloat? = nil, overlayTotal: Int? = nil) -> some View {
        let displayImages = Array(images.prefix(maxCount))
        let radius = AppTheme.layout.radiusMedia
        return LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: spacing), count: columns),
                         spacing: spacing) {
            ForEach(Array(displayImages.enumerated()), id: \.offset) { index, image in
                let cornerRadii = gridCornerRadii(index: index,
                                                 count: displayImages.count,
                                                 columns: columns,
                                                 radius: radius)
                ZStack {
                    tappableCell(image,
                                 index: index,
                                 height: height,
                                 aspectRatio: aspectRatio,
                                 cornerRadii: cornerRadii)
                    if let overlayTotal = overlayTotal, index == displayImages.count - 1 {
                        UnevenRoundedRectangle(cornerRadii: cornerRadii, style: .continuous)
                            .fill(AppTheme.colors.mask)
                        Text("\(overlayTotal)")
                            .font(.headline.weight(.bold))
                            .monospacedDigit()
                            .foregroundColor(AppTheme.colors.textPrimary)
                    }
                }
            }
        }
    }

    /// 宫格仅保留拼接块外侧的圆角：某个角两侧（上/下、左/右）都没有相邻图时才上圆角，
    /// 图片与图片相接的接缝保持直角，避免出现「一颗颗小圆角方块」的碎片感。
    private func gridCornerRadii(index: Int, count: Int, columns: Int, radius: CGFloat) -> RectangleCornerRadii {
        let row = index / columns
        let column = index % columns
        let hasAbove = row > 0
        let hasBelow = index + columns < count
        let hasLeft = column > 0
        let hasRight = column + 1 < columns && index + 1 < count
        return RectangleCornerRadii(topLeading: (!hasAbove && !hasLeft) ? radius : 0,
                                    bottomLeading: (!hasBelow && !hasLeft) ? radius : 0,
                                    bottomTrailing: (!hasBelow && !hasRight) ? radius : 0,
                                    topTrailing: (!hasAbove && !hasRight) ? radius : 0)
    }

    /// 可点击格子：挂手势（非 Button，避免与卡片原有跳转按钮嵌套），并把真实下标回传。
    @ViewBuilder
    private func tappableCell(_ image: ExploreImageViewState,
                              index: Int,
                              height: CGFloat? = nil,
                              aspectRatio: CGFloat? = nil,
                              cornerRadius: CGFloat = AppTheme.layout.radiusMedia,
                              cornerRadii: RectangleCornerRadii? = nil) -> some View {
        if let onTapImage = onTapImage {
            cell(image,
                 height: height,
                 aspectRatio: aspectRatio,
                 cornerRadius: cornerRadius,
                 cornerRadii: cornerRadii)
                .contentShape(Rectangle())
                .onTapGesture { onTapImage(index) }
                .accessibilityAddTraits(.isButton)
                .accessibilityHint(Text(L10n.community_image_gallery_hint))
        } else {
            cell(image,
                 height: height,
                 aspectRatio: aspectRatio,
                 cornerRadius: cornerRadius,
                 cornerRadii: cornerRadii)
        }
    }

    private func cell(_ image: ExploreImageViewState,
                      height: CGFloat? = nil,
                      aspectRatio: CGFloat? = nil,
                      cornerRadius: CGFloat = AppTheme.layout.radiusMedia,
                      cornerRadii: RectangleCornerRadii? = nil) -> some View {
        ExploreRemoteImage(image: image,
                           height: height,
                           aspectRatio: aspectRatio,
                           cornerRadius: cornerRadius,
                           cornerRadii: cornerRadii,
                           accessibilityLabel: accessibilityLabel)
    }
}

// MARK: - 组件标题

struct ExploreComponentHeader: View {
    let title: String?

    var body: some View {
        if let title = title, !title.isEmpty {
            HStack(spacing: 8) {
                RoundedRectangle(cornerRadius: AppTheme.layout.radiusHardSmall, style: .continuous)
                    .fill(AppTheme.colors.brand)
                    .frame(width: 3, height: 16)
                Text(title)
                    .font(AppTheme.fonts.title1)
                    .foregroundColor(AppTheme.colors.textPrimary)
                Spacer()
            }
            .accessibilityElement(children: .combine)
        }
    }
}

// MARK: - 文章卡片

/// 信息流卡片：作者行（头像 / 昵称 / 身份徽标 / 时间）+ 标题摘要 + 图集 + 只读互动指标。
/// 作者徽标、点赞与评论数均为 CMS 可选字段，缺失时整段不渲染，不用 0 或推测文案冒充。
struct ExploreArticleCardView: View {
    let item: ExploreArticleCardViewState
    let action: (ExploreTargetViewState) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: AppTheme.layout.spacing) {
            if showsAuthorRow {
                authorRow
            }

            Button(action: { action(item.target) }) {
                VStack(alignment: .leading, spacing: 10) {
                    titleAndSummary

                    if let layout = item.imageLayout, !item.images.isEmpty {
                        ExploreMediaGrid(images: item.images,
                                         imageCount: item.imageCount,
                                         layout: layout,
                                         accessibilityLabel: item.title)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .buttonStyle(AppCardButtonStyle())
            .accessibilityElement(children: .contain)
            .accessibilityHint(Text(L10n.explore_open_content))

            if item.hasInteractionMetrics {
                ExploreCardMetricsBar(likeCount: item.likeCount, commentCount: item.commentCount)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .appCardStyle(radius: AppTheme.layout.radiusCard)
    }

    // MARK: 作者行

    private var showsAuthorRow: Bool {
        return item.authorName != nil
            || item.authorAvatarURL != nil
            || item.authorBadge != nil
            || item.displayAt != nil
    }

    private var authorRow: some View {
        HStack(spacing: 10) {
            ExploreAvatarView(url: item.authorAvatarURL,
                              size: 36,
                              borderColor: AppTheme.colors.brand.opacity(0.45))

            HStack(spacing: 6) {
                if let author = item.authorName {
                    Text(author)
                        .font(AppTheme.fonts.body.weight(.semibold))
                        .foregroundColor(AppTheme.colors.textPrimary)
                        .lineLimit(1)
                }

                if let badge = item.authorBadge {
                    authorBadge(badge)
                }
            }

            Spacer(minLength: AppTheme.layout.compactPadding)

            if let displayAt = item.displayAt {
                Text(ExploreArticleHTMLDocumentBuilder.formatCardDate(displayAt, locale: .current))
                    .font(AppTheme.fonts.subtext)
                    .monospacedDigit()
                    .foregroundColor(AppTheme.colors.textTertiary)
                    .lineLimit(1)
            }
        }
    }

    private func authorBadge(_ text: String) -> some View {
        HStack(spacing: 3) {
            AppIcon(systemName: "checkmark.seal.fill", size: 10)
            Text(text)
                .font(AppTheme.fonts.subtext.weight(.semibold))
        }
        .foregroundColor(AppTheme.colors.brand)
        .padding(.horizontal, 6)
        .padding(.vertical, 2)
        .background(AppTheme.colors.brand.opacity(0.12))
        .clipShape(RoundedRectangle(cornerRadius: AppTheme.layout.radiusHardSmall, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: AppTheme.layout.radiusHardSmall, style: .continuous)
                .strokeBorder(AppTheme.colors.brand.opacity(0.30), lineWidth: AppTheme.layout.borderWidth)
        )
    }

    // MARK: 正文

    private var titleAndSummary: some View {
        VStack(alignment: .leading, spacing: 6) {
            if let title = item.title, !title.isEmpty {
                Text(title)
                    .font(AppTheme.fonts.title1)
                    .foregroundColor(AppTheme.colors.textPrimary)
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)
            }

            if let summary = item.summary, !summary.isEmpty {
                Text(summary)
                    .font(AppTheme.fonts.body)
                    .foregroundColor(AppTheme.colors.textSecondary)
                    .lineLimit(3)
                    .multilineTextAlignment(.leading)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

// MARK: - 只读互动指标

/// 信息流卡片底部指标：点赞 / 评论。仅只读展示 CMS 提供的计数，不提供本地写入。
struct ExploreCardMetricsBar: View {
    let likeCount: Int?
    let commentCount: Int?

    var body: some View {
        HStack(spacing: AppTheme.layout.sectionSpacing) {
            if let likeCount = likeCount {
                metric(icon: "heart", count: likeCount, label: L10n.explore_like)
            }
            if let commentCount = commentCount {
                metric(icon: "bubble.left", count: commentCount, label: L10n.explore_comment)
            }
            Spacer(minLength: 0)
        }
        .accessibilityElement(children: .contain)
    }

    private func metric(icon: String, count: Int, label: LocalizedStringKey) -> some View {
        HStack(spacing: 6) {
            AppIcon(systemName: icon, size: 15)
            Text("\(count)")
                .font(AppTheme.fonts.subtext)
                .monospacedDigit()
        }
        .foregroundColor(AppTheme.colors.textSecondary)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(label))
        .accessibilityValue(Text("\(count)"))
    }
}

// MARK: - 卡片详情文章行（CR-013 追加）

/// 卡片详情文章列表的行状态：将卡片状态收敛为「左侧封面 + 右侧标题/摘要/作者」。
/// 纯数据，可在不依赖 SwiftUI 的情况下校验可见性与回退规则。
struct ExploreCardArticleRowModel: Equatable {
    let thumbnail: ExploreImageViewState?
    let title: String?
    let summary: String?
    let authorName: String?
    let authorAvatarURL: URL?

    init(item: ExploreArticleCardViewState) {
        // 左侧封面取详情图集首图；首图不可用时不拿后续图顶替，避免图文错位
        if let first = item.images.first, first.isAvailable {
            thumbnail = first
        } else {
            thumbnail = nil
        }
        title = Self.nonEmpty(item.title)
        summary = Self.nonEmpty(item.summary)
        authorName = Self.nonEmpty(item.authorName)
        authorAvatarURL = item.authorAvatarURL
    }

    var showsThumbnail: Bool { thumbnail != nil }

    var showsAuthorRow: Bool { authorName != nil || authorAvatarURL != nil }

    private static func nonEmpty(_ text: String?) -> String? {
        guard let value = text?.trimmingCharacters(in: .whitespacesAndNewlines),
              !value.isEmpty else {
            return nil
        }
        return value
    }
}

/// 卡片详情文章列表行：左封面（4:3 固定尺寸）+ 右侧标题/摘要/作者。
/// 右侧内容高度受缩略图高度约束，标题 1 行、摘要 2 行、作者贴底，避免行高被文字撞开。
struct ExploreCardArticleRow: View {
    let item: ExploreArticleCardViewState
    let action: (ExploreTargetViewState) -> Void

    /// 左侧封面固定尺寸，右侧内容不得改变行高
    static let thumbnailWidth: CGFloat = 112
    static let thumbnailHeight: CGFloat = 84

    @Environment(\.sizeCategory) private var sizeCategory

    private var model: ExploreCardArticleRowModel { ExploreCardArticleRowModel(item: item) }

    /// 无封面或开启无障碍大字号时不钳制高度，避免文字被截断
    private var fixedContentHeight: CGFloat? {
        guard model.showsThumbnail, !sizeCategory.isAccessibilityCategory else { return nil }
        return Self.thumbnailHeight
    }

    var body: some View {
        Button(action: { action(item.target) }) {
            HStack(alignment: .top, spacing: 12) {
                if let thumbnail = model.thumbnail {
                    ExploreRemoteImage(image: thumbnail,
                                       height: Self.thumbnailHeight,
                                       cornerRadius: AppTheme.layout.radiusMedia,
                                       accessibilityLabel: model.title)
                        .frame(width: Self.thumbnailWidth, height: Self.thumbnailHeight)
                        .clipped()
                }

                VStack(alignment: .leading, spacing: 4) {
                    if let title = model.title {
                        Text(title)
                            .font(AppTheme.fonts.body.weight(.semibold))
                            .foregroundColor(AppTheme.colors.textPrimary)
                            .lineLimit(1)
                            .multilineTextAlignment(.leading)
                    }

                    if let summary = model.summary {
                        Text(summary)
                            .font(AppTheme.fonts.subtext)
                            .foregroundColor(AppTheme.colors.textSecondary)
                            .lineLimit(2)
                            .multilineTextAlignment(.leading)
                    }

                    // 作者行贴底：高度被钳制时 Spacer 吸收剩余空间
                    Spacer(minLength: 4)

                    if model.showsAuthorRow {
                        HStack(spacing: 6) {
                            if let avatar = model.authorAvatarURL {
                                ExploreAvatarView(url: avatar, size: 20)
                            }
                            if let author = model.authorName {
                                Text(author)
                                    .font(AppTheme.fonts.subtext)
                                    .foregroundColor(AppTheme.colors.textSecondary)
                                    .lineLimit(1)
                            }
                            Spacer(minLength: 0)
                        }
                    }
                }
                .frame(maxWidth: .infinity,
                       minHeight: model.showsThumbnail ? Self.thumbnailHeight : 0,
                       alignment: .topLeading)
                .frame(height: fixedContentHeight, alignment: .topLeading)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .appSurface()
            .contentShape(RoundedRectangle(cornerRadius: AppTheme.layout.radiusCard,
                                           style: .continuous))
        }
        .buttonStyle(AppCardButtonStyle())
        .accessibilityElement(children: .contain)
        .accessibilityHint(Text(L10n.explore_open_content))
    }
}

// MARK: - 卡片详情顶部媒体（CR-013 追加）

/// 卡片详情顶部图集：单图直显，多图改为手动横向轮播（不自动播放）。
/// 不再按 `imageLayout` 平铺，分页、刷新仍由 ViewState 驱动。
struct ExploreMediaCarousel: View {
    let images: [ExploreImageViewState]
    var accessibilityLabel: String?

    @State private var currentIndex = 0

    var body: some View {
        if images.count == 1, let image = images.first {
            slide(image)
        } else if images.count > 1 {
            ZStack(alignment: .bottomLeading) {
                TabView(selection: $currentIndex) {
                    ForEach(Array(images.enumerated()), id: \.offset) { index, image in
                        slide(image)
                            .tag(index)
                    }
                }
                .tabViewStyle(.page(indexDisplayMode: .never))
                .frame(height: AppTheme.layout.heroHeight)
                .clipShape(RoundedRectangle(cornerRadius: AppTheme.layout.radiusMedia, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: AppTheme.layout.radiusMedia, style: .continuous)
                        .strokeBorder(AppTheme.colors.border, lineWidth: AppTheme.layout.borderWidth)
                )

                indicators
            }
            .onChange(of: images.count) { count in
                if currentIndex >= count {
                    currentIndex = 0
                }
            }
            .accessibilityElement(children: .contain)
            .accessibilityValue(Text("\(min(currentIndex + 1, images.count))/\(images.count)"))
            .accessibilityAdjustableAction { direction in
                switch direction {
                case .increment:
                    currentIndex = min(currentIndex + 1, images.count - 1)
                case .decrement:
                    currentIndex = max(currentIndex - 1, 0)
                @unknown default:
                    break
                }
            }
        }
    }

    @ViewBuilder
    private func slide(_ image: ExploreImageViewState) -> some View {
        ExploreRemoteImage(image: image,
                           height: AppTheme.layout.heroHeight,
                           cornerRadius: AppTheme.layout.radiusMedia,
                           accessibilityLabel: accessibilityLabel)
            .overlay(
                RoundedRectangle(cornerRadius: AppTheme.layout.radiusMedia, style: .continuous)
                    .strokeBorder(AppTheme.colors.border, lineWidth: AppTheme.layout.borderWidth)
            )
    }

    private var indicators: some View {
        HStack(spacing: 6) {
            ForEach(0..<images.count, id: \.self) { index in
                AppIndicatorBar(isActive: index == currentIndex, activeWidth: 18)
                    .animation(.spring(), value: currentIndex)
            }
        }
        .padding(.leading, 16)
        .padding(.bottom, 12)
    }
}

#if DEBUG
struct ExploreCardViews_Previews: PreviewProvider {

    private static func image(_ index: Int?) -> ExploreImageViewState {
        let url = index.flatMap { URL(string: "https://example.com/\($0).png") }
        return ExploreImageViewState(url: url, width: 640, height: 480, mime: "image/png", size: 1024)
    }

    private static let layouts: [(ExploreImageLayout, Int)] = [
        (.single, 1),
        (.twoColumns, 2),
        (.oneLargeTwoSmall, 3),
        (.twoByTwo, 4),
        (.threeColumns, 9),
        (.nineGridWithCount, 12),
        (.single, 1)
    ]

    static var previews: some View {
        ScrollView {
            VStack(spacing: 20) {
                ExploreComponentHeader(title: "组件标题")
                ForEach(Array(layouts.enumerated()), id: \.offset) { pair in
                    let index = pair.offset
                    let entry = pair.element
                    let images = (1...max(entry.1, 1)).map { image($0) }
                    ExploreMediaGrid(images: index == layouts.count - 1 ? [image(nil)] : images,
                                     imageCount: entry.1,
                                     layout: entry.0,
                                     accessibilityLabel: "预览")
                }
                // 卡片详情顶部：多图轮播（CR-013 追加）
                ExploreMediaCarousel(images: [image(1), image(2), image(3)],
                                          accessibilityLabel: "卡片图集预览")

                // 卡片详情文章行：固定左图 + 右文（CR-013 追加）
                ExploreCardArticleRow(
                    item: ExploreArticleCardViewState(
                        id: "preview-row",
                        sortNo: 1,
                        title: "开源汽车——旅途的最佳伴侣与长途自驾体验分享",
                        summary: "趁春节假期，一家四口回了趟四川老家，沿途体验了智能驾驶与户外露营装备的实际表现。",
                        authorName: "hwyz_leo",
                        authorAvatarURL: nil,
                        authorBadge: nil,
                        displayAt: Date(),
                        images: [image(1), image(2)],
                        imageCount: 2,
                        imageLayout: .twoColumns,
                        likeCount: nil,
                        commentCount: nil,
                        target: .invalid
                    ),
                    action: { _ in }
                )

                ExploreArticleCardView(
                    item: ExploreArticleCardViewState(
                        id: "preview",
                        sortNo: 1,
                        title: "开源汽车——旅途的最佳伴侣",
                        summary: "趁春节假期，一家四口回了趟四川老家。",
                        authorName: "hwyz_leo",
                        authorAvatarURL: nil,
                        authorBadge: "车主",
                        displayAt: Date(),
                        images: [image(1), image(2)],
                        imageCount: 2,
                        imageLayout: .twoColumns,
                        likeCount: 128,
                        commentCount: 34,
                        target: .invalid
                    ),
                    action: { _ in }
                )
            }
            .padding()
        }
        .background(AppTheme.colors.background)
        .preferredColorScheme(.dark)
        .environment(\.sizeCategory, .accessibilityExtraLarge)
    }
}
#endif
