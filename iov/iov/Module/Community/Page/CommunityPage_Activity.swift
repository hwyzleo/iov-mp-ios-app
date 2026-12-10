//
//  CommunityPage_Activity.swift
//  iov
//
//  Created by CR IOS-APP-DSN-CR-030 on 2026/12/10.
//

import SwiftUI

extension CommunityPage {

    // MARK: - 活动列表（ACTIVITY_FEED）

    /// 活动列表组件：组件标题 + 按 style 渲染的条目列表 + 加载更多（页码物理分页）。
    ///
    /// 纪律（MKT-CMS-DSN-CR-009 / §38）：
    /// - 条目由服务端读取时生成，客户端只做展示，不推测 phase / 计数；
    /// - `interactionsUnavailable` 或计数缺失时展示「-」，不渲染 0、不伪造读数；
    /// - `style` 由映射层收敛（非法回退自适应网格），视图只消费已收敛的样式。
    struct ActivityFeed: View {
        let componentId: String
        /// 组件标题（CMS 配置 title，随响应平铺下发）；为空时不渲染标题行
        let title: String?
        let state: ExploreActivityFeedComponentViewState
        let isLoadingMore: Bool
        let action: (ExploreTargetViewState) -> Void
        let loadMore: () -> Void

        var body: some View {
            VStack(alignment: .leading, spacing: AppTheme.layout.spacing) {
                ExploreComponentHeader(title: title)

                if state.items.isEmpty {
                    // 组件内空态：不进入整页空态（页面空态与频道栏由 CommunityPage 负责）
                    CommunityEmptyHint(message: L10n.explore_activity_empty)
                } else {
                    content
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

        @ViewBuilder
        private var content: some View {
            switch state.style {
            case let .adaptiveGrid(columns):
                LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 10),
                                         count: max(columns, 2)),
                          spacing: 10) {
                    ForEach(state.items) { item in
                        ActivityCard(item: item, layout: .grid, action: action)
                    }
                }
            case .horizontalScroll:
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(alignment: .top, spacing: 10) {
                        ForEach(state.items) { item in
                            ActivityCard(item: item, layout: .horizontal, action: action)
                                .frame(width: 240)
                        }
                    }
                }
            case .imageTextList:
                LazyVStack(spacing: 10) {
                    ForEach(state.items) { item in
                        ActivityCard(item: item, layout: .list, action: action)
                    }
                }
            }
        }
    }

    // MARK: - 活动条目卡片

    struct ActivityCard: View {
        let item: ExploreActivityItemViewState
        let layout: ActivityCardLayout
        let action: (ExploreTargetViewState) -> Void

        var body: some View {
            Button(action: { action(item.target) }) {
                switch layout {
                case .grid, .horizontal:
                    stackedContent
                case .list:
                    rowContent
                }
            }
            .buttonStyle(AppCardButtonStyle())
            .accessibilityElement(children: .combine)
            .accessibilityHint(Text(L10n.explore_open_content))
        }

        /// 网格 / 横向滚动：封面在上，文字与元信息在下
        private var stackedContent: some View {
            VStack(alignment: .leading, spacing: 8) {
                ExploreRemoteImage(image: item.cover,
                                   aspectRatio: 4.0 / 3.0,
                                   cornerRadius: AppTheme.layout.radiusBadge,
                                   accessibilityLabel: item.title)

                titleAndSummary

                metaRow

                if let range = ActivityFeedTimeRange.text(start: item.startAt, end: item.endAt) {
                    timeText(range)
                }

                if item.showsMetrics {
                    ActivityMetricRow(likeCount: item.likeCount,
                                      commentCount: item.commentCount,
                                      interactionsUnavailable: item.interactionsUnavailable)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(AppTheme.layout.compactPadding)
            .appCardStyle(radius: AppTheme.layout.radiusCard)
        }

        /// 左图右文：封面贴卡片左边缘并占满整行高度，文字区单独留白
        private var rowContent: some View {
            HStack(alignment: .top, spacing: 12) {
                // 占位封面宽度：封面本体作为背景贴左侧卡片边缘，高度跟随文字内容
                Color.clear
                    .frame(width: Self.rowCoverWidth)

                VStack(alignment: .leading, spacing: 6) {
                    titleAndSummary
                    metaRow

                    // 左图右文宽度有限：时间只到日期粒度，避免被截断
                    if let range = ActivityFeedTimeRange.text(start: item.startAt,
                                                             end: item.endAt,
                                                             style: .dateOnly) {
                        timeText(range)
                    }

                    if item.showsMetrics {
                        ActivityMetricRow(likeCount: item.likeCount,
                                          commentCount: item.commentCount,
                                          interactionsUnavailable: item.interactionsUnavailable)
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.vertical, AppTheme.layout.compactPadding)
                .padding(.trailing, AppTheme.layout.compactPadding)
            }
            .frame(maxWidth: .infinity, minHeight: Self.rowMinHeight, alignment: .leading)
            .background(alignment: .leading) {
                ExploreRemoteImage(image: item.cover,
                                   cornerRadius: 0,
                                   fillsContainer: true,
                                   accessibilityLabel: item.title)
                    .frame(width: Self.rowCoverWidth)
            }
            // 贴边卡：不加内边距，封面才能直抵卡片圆角边缘
            .appBleedCardStyle(radius: AppTheme.layout.radiusCard)
        }

        /// 左图右文的封面宽度 / 最小行高
        private static let rowCoverWidth: CGFloat = 112
        private static let rowMinHeight: CGFloat = 96

        private var titleAndSummary: some View {
            VStack(alignment: .leading, spacing: 4) {
                if let title = item.title, !title.isEmpty {
                    Text(title)
                        .font(AppTheme.fonts.body.weight(.semibold))
                        .foregroundColor(AppTheme.colors.textPrimary)
                        .lineLimit(2)
                        .multilineTextAlignment(.leading)
                        .fixedSize(horizontal: false, vertical: true)
                }

                if let summary = item.summary, !summary.isEmpty {
                    Text(summary)
                        .font(AppTheme.fonts.subtext)
                        .foregroundColor(AppTheme.colors.textSecondary)
                        .lineLimit(layout == .list ? 2 : 2)
                        .multilineTextAlignment(.leading)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
        }

        /// phase 徽标 + 地区
        private var metaRow: some View {
            HStack(spacing: 6) {
                Text(item.phase.localizedKey)
                    .font(AppTheme.fonts.subtext.weight(.semibold))
                    .foregroundColor(item.phase.foregroundColor)
                    .padding(.horizontal, 8)
                    .padding(.vertical, 2)
                    .background(item.phase.badgeColor)
                    .clipShape(RoundedRectangle(cornerRadius: AppTheme.layout.radiusHardSmall,
                                                style: .continuous))

                if let region = item.regionText, !region.isEmpty {
                    Text(region)
                        .font(AppTheme.fonts.subtext)
                        .foregroundColor(AppTheme.colors.textTertiary)
                        .lineLimit(1)
                }

                Spacer(minLength: 0)
            }
        }

        private func timeText(_ text: String) -> some View {
            HStack(spacing: 4) {
                AppIcon(systemName: "calendar", size: 12, tint: AppTheme.colors.textTertiary)
                Text(text)
                    .font(AppTheme.fonts.subtext)
                    .monospacedDigit()
                    .foregroundColor(AppTheme.colors.textTertiary)
                    .lineLimit(1)
            }
        }
    }

    /// 活动卡片版式：网格 / 横向滚动 / 左图右文
    enum ActivityCardLayout: Equatable {
        case grid
        case horizontal
        case list
    }
}

// MARK: - 只读计数

/// 活动条目只读计数：点赞 / 评论。
///
/// `interactionsUnavailable == true` 或计数缺失时展示「-」占位，绝不渲染 0
///（0 是真实读数，不可用于表达「计数不可用」）。
struct ActivityMetricRow: View {
    let likeCount: Int?
    let commentCount: Int?
    let interactionsUnavailable: Bool

    var body: some View {
        HStack(spacing: AppTheme.layout.sectionSpacing) {
            if showsLike {
                metric(icon: "heart",
                       value: metricValue(likeCount),
                       label: L10n.community_activity_like)
            }
            if showsComment {
                metric(icon: "bubble.left",
                       value: metricValue(commentCount),
                       label: L10n.community_activity_comments_title)
            }
            Spacer(minLength: 0)
        }
        .accessibilityElement(children: .contain)
    }

    private var showsLike: Bool {
        return interactionsUnavailable || likeCount != nil || commentCount == nil
    }

    private var showsComment: Bool {
        return interactionsUnavailable || commentCount != nil || likeCount == nil
    }

    private func metricValue(_ count: Int?) -> String {
        guard !interactionsUnavailable, let count = count else {
            return NSLocalizedString("explore_activity_metric_unavailable", comment: "")
        }
        return "\(count)"
    }

    private func metric(icon: String, value: String, label: LocalizedStringKey) -> some View {
        HStack(spacing: 5) {
            AppIcon(systemName: icon, size: 13)
            Text(value)
                .font(AppTheme.fonts.subtext)
                .monospacedDigit()
        }
        .foregroundColor(AppTheme.colors.textSecondary)
        .accessibilityElement(children: .ignore)
        .accessibilityLabel(Text(label))
        .accessibilityValue(Text(value))
    }
}

// MARK: - 起止时间

/// 活动起止时间展示（纯函数，便于单测）。
///
/// 只展示服务端给到的时刻，缺一端时只显示单值；两端都缺失时返回 nil（不渲染占位行）。
/// 分隔符使用区域中性的 en dash，避免把中文文案硬编码进视图。
enum ActivityFeedTimeRange {

    /// 时间粒度：网格 / 横向滚动到分钟；左图右文宽度有限，只到日期
    enum Style {
        case full
        case dateOnly
    }

    static func text(start: Date?,
                     end: Date?,
                     style: Style = .full,
                     locale: Locale = .current) -> String? {
        let formatter = DateFormatter()
        formatter.locale = locale
        formatter.dateFormat = style == .dateOnly ? "yyyy-MM-dd" : "yyyy-MM-dd HH:mm"
        let startText = start.map { formatter.string(from: $0) }
        let endText = end.map { formatter.string(from: $0) }
        switch (startText, endText) {
        case let (startText?, endText?):
            return "\(startText) – \(endText)"
        case let (startText?, nil):
            return startText
        case let (nil, endText?):
            return endText
        default:
            return nil
        }
    }
}
