//
//  CommunityPage_Community.swift
//  iov
//
//  Created by CR IOS-APP-DSN-CR-026 on 2026/12/08.
//

import SwiftUI

extension CommunityPage {

    // MARK: - 社区流（COMMUNITY_FEED）

    /// 社区流组件：组件标题 + 帖子卡列表 + 加载更多（游标分页）。
    struct CommunityFeed: View {
        let componentId: String
        /// 组件标题（CMS 配置 title，随响应平铺下发）；为空时不渲染标题行
        let title: String?
        let state: ExploreCommunityFeedComponentViewState
        let isLoadingMore: Bool
        let action: (ExploreTargetViewState) -> Void
        let loadMore: () -> Void

        var body: some View {
            VStack(alignment: .leading, spacing: AppTheme.layout.spacing) {
                ExploreComponentHeader(title: title)

                if state.items.isEmpty {
                    CommunityEmptyHint(message: L10n.community_empty_feed)
                } else {
                    ForEach(state.items) { item in
                        CommunityPostCard(item: item, action: action)
                    }
                }

                if state.hasMore {
                    if isLoadingMore {
                        ProgressView()
                            .progressViewStyle(.circular)
                            .tint(AppTheme.colors.brand)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 12)
                    } else {
                        Button(action: loadMore) {
                            Text(L10n.community_load_more)
                        }
                        .buttonStyle(AppSecondaryButtonStyle())
                        .frame(maxWidth: .infinity)
                    }
                }
            }
        }
    }

    // MARK: - 社群宫格（COMMUNITY_GROUP）

    /// 社群宫格组件：组件标题 + 网格 + 加载更多（物理分页）。
    struct CommunityGroupGrid: View {
        let componentId: String
        /// 组件标题（CMS 配置 title）；为空时不渲染标题行
        let title: String?
        let state: ExploreCommunityGroupComponentViewState
        let isLoadingMore: Bool
        let action: (ExploreTargetViewState) -> Void
        let loadMore: () -> Void

        var body: some View {
            VStack(alignment: .leading, spacing: AppTheme.layout.spacing) {
                ExploreComponentHeader(title: title)

                if state.items.isEmpty {
                    CommunityEmptyHint(message: L10n.community_empty_group)
                } else {
                    LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 10),
                                             count: max(state.columns, 2)),
                              spacing: 10) {
                        ForEach(state.items) { item in
                            CommunityGroupCell(item: item, action: action)
                        }
                    }
                }

                if state.hasMore {
                    if isLoadingMore {
                        ProgressView()
                            .progressViewStyle(.circular)
                            .tint(AppTheme.colors.brand)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 12)
                    } else {
                        Button(action: loadMore) {
                            Text(L10n.community_load_more)
                        }
                        .buttonStyle(AppSecondaryButtonStyle())
                        .frame(maxWidth: .infinity)
                    }
                }
            }
        }
    }

    // MARK: - 空态提示

    struct CommunityEmptyHint: View {
        let message: LocalizedStringKey

        var body: some View {
            Text(message)
                .font(AppTheme.fonts.subtext)
                .foregroundColor(AppTheme.colors.textTertiary)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 20)
                .background(AppTheme.surfaces.card)
                .clipShape(RoundedRectangle(cornerRadius: AppTheme.layout.radiusCard, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: AppTheme.layout.radiusCard, style: .continuous)
                        .strokeBorder(AppTheme.colors.border, lineWidth: AppTheme.layout.borderWidth)
                )
        }
    }
}

// MARK: - 帖子卡片

/// 社区帖子卡：作者行（可缺省）、正文、图片区、话题 chips、只读计数、时间。
///
/// 纪律：作者为 nil 时不渲染昵称头像（不回退 userId）；计数缺失时不渲染（不用 0 冒充）；
/// 图片/头像 URL 非法已由映射层丢弃，这里有图才渲染。
///
/// CR-028：图片区单独挂手势打开全屏图集并定位到点击张，正文 / 话题仍跳帖子详情
/// （探索页社区流与群帖子列表两处复用保持一致）。
struct CommunityPostCard: View {
    let item: ExplorePostItemViewState
    let action: (ExploreTargetViewState) -> Void

    /// 图集呈现状态：点击图片时写入，非空即全屏打开
    @State private var gallery: ExploreImageGalleryContext?

    var body: some View {
        VStack(alignment: .leading, spacing: AppTheme.layout.spacing) {
            if showsAuthorRow {
                authorRow
            }

            VStack(alignment: .leading, spacing: 10) {
                if let content = item.content, !content.isEmpty {
                    detailButton {
                        Text(content)
                            .font(AppTheme.fonts.body)
                            .foregroundColor(AppTheme.colors.textPrimary)
                            .lineLimit(6)
                            .multilineTextAlignment(.leading)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }

                if let layout = item.imageLayout, !item.images.isEmpty {
                    ExploreMediaGrid(images: item.images,
                                     imageCount: item.imageCount,
                                     layout: layout,
                                     accessibilityLabel: item.content,
                                     onTapImage: { index in
                                         openGallery(at: index)
                                     })
                }

                if !item.topics.isEmpty {
                    detailButton {
                        topicsRow
                    }
                }
            }

            footer
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .appCardStyle(radius: AppTheme.layout.radiusCard)
        .exploreImageGallery($gallery)
    }

    /// 跳详情的点击区（正文 / 话题）：与图片区的图集手势分离
    private func detailButton<Content: View>(@ViewBuilder content: () -> Content) -> some View {
        Button(action: { action(item.target) }) {
            content()
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(Rectangle())
        }
        .buttonStyle(AppCardButtonStyle())
        .accessibilityHint(Text(L10n.community_open_post))
    }

    private func openGallery(at index: Int) {
        guard !item.images.isEmpty else { return }
        gallery = ExploreImageGalleryContext(images: item.images,
                                             initialIndex: index,
                                             accessibilityLabel: item.content)
    }

    // MARK: 作者行

    private var showsAuthorRow: Bool {
        return item.authorName != nil || item.authorAvatarURL != nil || item.createdAt != nil
    }

    private var authorRow: some View {
        HStack(spacing: 10) {
            ExploreAvatarView(url: item.authorAvatarURL,
                              size: 36,
                              borderColor: AppTheme.colors.brand.opacity(0.45))

            if let author = item.authorName {
                Text(author)
                    .font(AppTheme.fonts.body.weight(.semibold))
                    .foregroundColor(AppTheme.colors.textPrimary)
                    .lineLimit(1)
            }

            Spacer(minLength: AppTheme.layout.compactPadding)

            if let createdAt = item.createdAt {
                Text(CommunityDateFormatter.string(from: createdAt))
                    .font(AppTheme.fonts.subtext)
                    .monospacedDigit()
                    .foregroundColor(AppTheme.colors.textTertiary)
                    .lineLimit(1)
            }
        }
    }

    // MARK: 话题

    private var topicsRow: some View {
        HStack(spacing: 8) {
            ForEach(item.topics.prefix(3), id: \.self) { topic in
                Text("#\(topic)")
                    .font(AppTheme.fonts.subtext)
                    .foregroundColor(AppTheme.colors.brand)
                    .lineLimit(1)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 3)
                    .background(AppTheme.colors.brand.opacity(0.10))
                    .clipShape(RoundedRectangle(cornerRadius: AppTheme.layout.radiusHard, style: .continuous))
            }
            Spacer(minLength: 0)
        }
    }

    // MARK: 只读指标

    private var footer: some View {
        HStack(spacing: AppTheme.layout.sectionSpacing) {
            if let viewCount = item.viewCount {
                metric(icon: "eye", count: viewCount, label: L10n.community_view)
            }
            if let likeCount = item.likeCount {
                metric(icon: "heart", count: likeCount, label: L10n.community_like)
            }
            if let commentCount = item.commentCount {
                metric(icon: "bubble.left", count: commentCount, label: L10n.community_comment)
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

// MARK: - 社群格子

struct CommunityGroupCell: View {
    let item: ExploreGroupItemViewState
    let action: (ExploreTargetViewState) -> Void

    var body: some View {
        Button(action: { action(item.target) }) {
            VStack(alignment: .center, spacing: 8) {
                ExploreAvatarView(url: item.avatarURL, size: 56)

                if let name = item.name, !name.isEmpty {
                    Text(name)
                        .font(AppTheme.fonts.subtext.weight(.semibold))
                        .foregroundColor(AppTheme.colors.textPrimary)
                        .multilineTextAlignment(.center)
                        .lineLimit(1)
                        .minimumScaleFactor(0.85)
                }

                if let memberCount = item.memberCount {
                    Text(String(format: NSLocalizedString("community_member_count", comment: ""), memberCount))
                        .font(AppTheme.fonts.subtext)
                        .foregroundColor(AppTheme.colors.textTertiary)
                        .monospacedDigit()
                        .lineLimit(1)
                } else if let series = item.vehicleSeriesName, !series.isEmpty {
                    Text(series)
                        .font(AppTheme.fonts.subtext)
                        .foregroundColor(AppTheme.colors.textTertiary)
                        .lineLimit(1)
                }
            }
            .padding(AppTheme.layout.compactPadding)
            .frame(maxWidth: .infinity)
            .background(AppTheme.surfaces.card)
            .clipShape(RoundedRectangle(cornerRadius: AppTheme.layout.radiusCard, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: AppTheme.layout.radiusCard, style: .continuous)
                    .strokeBorder(AppTheme.colors.border, lineWidth: AppTheme.layout.borderWidth)
            )
        }
        .buttonStyle(AppCardButtonStyle())
        .accessibilityElement(children: .combine)
    }
}

// MARK: - 时间格式

/// 社区时间展示：今天显示时分，其余显示日期（不做服务端时区推断，统一按本地时区）
enum CommunityDateFormatter {
    private static let sameDay: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateFormat = "HH:mm"
        return formatter
    }()

    private static let otherDay: DateFormatter = {
        let formatter = DateFormatter()
        formatter.dateFormat = "yyyy-MM-dd HH:mm"
        return formatter
    }()

    static func string(from date: Date) -> String {
        if Calendar.current.isDateInToday(date) {
            return sameDay.string(from: date)
        }
        return otherDay.string(from: date)
    }
}
