//
//  CommunityPage_Community.swift
//  iov
//
//  Created by CR IOS-APP-DSN-CR-026 on 2026/12/08.
//

import SwiftUI
import Kingfisher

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
        /// 点击信息流卡片作者进入他人主页
        let onTapAuthor: (String) -> Void
        /// 点击卡片作者右侧关注按钮（CR-034）
        let onTapFollow: (String, Bool) -> Void
        /// 点击卡片话题 chip（CR-041）：进入话题帖子列表
        var onTapTopic: (String, String?) -> Void = { _, _ in }
        /// 关注 / 取关在途的作者
        let followingUserIds: Set<String>
        let loadMore: () -> Void

        var body: some View {
            VStack(alignment: .leading, spacing: AppTheme.layout.spacing) {
                ExploreComponentHeader(title: title)

                if state.items.isEmpty {
                    CommunityEmptyHint(message: L10n.community_empty_feed)
                } else {
                    ForEach(state.items) { item in
                        CommunityPostCard(item: item,
                                          action: action,
                                          onTapAuthor: onTapAuthor,
                                          onTapFollow: onTapFollow,
                                          isFollowBusy: followingUserIds.contains(item.userId ?? ""),
                                          onTapTopic: onTapTopic)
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

    // MARK: - 社群列表（COMMUNITY_GROUP）

    /// 社群列表组件：组件标题 + 左图右文列表 + 加载更多（物理分页）。
    ///
    /// 版式与活动列表 `IMAGE_TEXT_LIST` 保持一致：群头像贴卡片左边缘，右侧依次为
    /// 群名 / 描述 / 车型与群类型标签 / 成员数。CMS 的 `columns` 不再参与布局
    ///（左图右文为单列列表），保留在 ViewState 中以免改动解码与分页口径。
    struct CommunityGroupList: View {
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
                    LazyVStack(spacing: 10) {
                        ForEach(state.items) { item in
                            CommunityGroupRow(item: item, action: action)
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
    /// 点击作者（头像 / 昵称）进入他人主页（CR-034）；`nil` 时作者行不可点
    var onTapAuthor: ((String) -> Void)?
    /// 点击作者昵称右侧的关注按钮（CR-034）；与 `item.followed` 同时存在时才渲染按钮。
    /// 回调参数：目标作者 userId + 当前是否为已关注（用于视图层决定是否二次确认）。
    var onTapFollow: ((String, Bool) -> Void)?
    /// 该卡片的关注 / 取关请求在途（按钮置灰防重复）
    var isFollowBusy: Bool = false
    /// 点击话题 chip（IOS-APP-DSN-CR-041）：仅当 `topicRefs` 按位置存在且 topicId 非空时触发；
    /// 参数为（topicId, 话题展示名）
    var onTapTopic: ((String, String?) -> Void)?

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
                    topicsRow
                }
            }

            if let location = item.location, !location.normalized.name.isEmpty {
                CommunityPostLocationRow(location: location)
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
        HStack(spacing: 8) {
            authorButton

            Spacer(minLength: 8)

            followButton
        }
    }

    /// 作者行最右侧的关注 / 已关注按钮（居右，不跟在昵称后）。
    ///
    /// 仅在「服务端下发了作者关注态」且「不是本人帖子」时渲染；
    /// 关注态未知（`followed == nil`）时不渲染、不伪造。
    @ViewBuilder
    private var followButton: some View {
        if let followed = item.followed,
           let onTapFollow = onTapFollow,
           let userId = item.userId?.trimmingCharacters(in: .whitespacesAndNewlines),
           !userId.isEmpty,
           userId != currentUserID {
            CommunityFollowButton(followed: followed,
                                  isBusy: isFollowBusy,
                                  action: { onTapFollow(userId, followed) })
        }
    }

    /// 当前登录用户（本人帖子不展示关注按钮）
    private var currentUserID: String? {
        guard let raw = UserManager.getUser()?.userId else { return nil }
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }

    /// 作者区（头像 + 昵称）：有 userId 且提供了回调时可点进入他人主页（时间不在此点击区）
    @ViewBuilder
    private var authorButton: some View {
        if let raw = item.userId?.trimmingCharacters(in: .whitespacesAndNewlines),
           !raw.isEmpty,
           let onTapAuthor = onTapAuthor {
            Button(action: { onTapAuthor(raw) }) {
                authorIdentity
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityHint(Text(L10n.community_user_profile_title))
        } else {
            authorIdentity
        }
    }

    private var authorIdentity: some View {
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
        }
    }

    // MARK: 话题

    private var topicsRow: some View {
        HStack(spacing: 8) {
            ForEach(Array(item.topics.prefix(3).enumerated()), id: \.offset) { index, topic in
                topicChip(topic, index: index)
            }
            Spacer(minLength: 0)
        }
    }

    /// 话题 chip：有对应非空 topicId 且提供了回调时可点（进话题帖子列表）；
    /// 否则仅展示、不可点击（不伪造 topicId、不回退按名字跳转）。
    @ViewBuilder
    private func topicChip(_ topic: String, index: Int) -> some View {
        if let topicId = item.clickableTopicId(at: index), let onTapTopic = onTapTopic {
            Button(action: { onTapTopic(topicId, topic) }) {
                topicChipLabel(topic)
            }
            .buttonStyle(.plain)
            .accessibilityHint(Text(L10n.community_topic_posts_title))
        } else {
            topicChipLabel(topic)
        }
    }

    private func topicChipLabel(_ topic: String) -> some View {
        Text("#\(topic)")
            .font(AppTheme.fonts.subtext)
            .foregroundColor(AppTheme.colors.brand)
            .lineLimit(1)
            .padding(.horizontal, 8)
            .padding(.vertical, 3)
            .background(AppTheme.colors.brand.opacity(0.10))
            .clipShape(RoundedRectangle(cornerRadius: AppTheme.layout.radiusHard, style: .continuous))
    }

    // MARK: 只读指标

    /// 底部信息行：左侧发布时间，右侧评论数 + 点赞数。
    ///
    /// 浏览数不进卡片（浏览量属作者侧 / 运营侧指标，新势力社区卡片普遍不展示）；
    /// 计数缺失不渲染、不用 0 冒充。
    private var footer: some View {
        HStack(spacing: AppTheme.layout.sectionSpacing) {
            if let createdAt = item.createdAt {
                Text(CommunityDateFormatter.string(from: createdAt))
                    .font(AppTheme.fonts.subtext)
                    .monospacedDigit()
                    .foregroundColor(AppTheme.colors.textTertiary)
                    .lineLimit(1)
            }

            Spacer(minLength: AppTheme.layout.compactPadding)

            if let commentCount = item.commentCount {
                metric(icon: "bubble.left", count: commentCount, label: L10n.community_comment)
            }
            if let likeCount = item.likeCount {
                metric(icon: "heart", count: likeCount, label: L10n.community_like)
            }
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

// MARK: - 社群行

/// 社群列表行：左图右文，与活动列表 `IMAGE_TEXT_LIST` 版式同参
/// （封面贴卡片左边缘占满整行高度，文字区单独留白）。
struct CommunityGroupRow: View {
    let item: ExploreGroupItemViewState
    let action: (ExploreTargetViewState) -> Void

    /// 左侧封面宽度 / 最小行高：与活动列表左图右文保持一致
    static let coverWidth: CGFloat = 112
    static let minHeight: CGFloat = 96

    var body: some View {
        Button(action: { action(item.target) }) {
            HStack(alignment: .top, spacing: 12) {
                // 占位封面宽度：封面本体作为背景贴左侧卡片边缘，高度跟随文字内容
                Color.clear
                    .frame(width: Self.coverWidth)

                VStack(alignment: .leading, spacing: 6) {
                    if let name = item.name, !name.isEmpty {
                        Text(name)
                            .font(AppTheme.fonts.body.weight(.semibold))
                            .foregroundColor(AppTheme.colors.textPrimary)
                            .lineLimit(1)
                            .multilineTextAlignment(.leading)
                    }

                    if let description = item.description, !description.isEmpty {
                        Text(description)
                            .font(AppTheme.fonts.subtext)
                            .foregroundColor(AppTheme.colors.textSecondary)
                            .lineLimit(2)
                            .multilineTextAlignment(.leading)
                    }

                    // 标签 / 成员数贴底：行高被最小高度撑开时由 Spacer 吸收剩余空间
                    Spacer(minLength: 4)

                    tagRow
                    memberRow
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.vertical, AppTheme.layout.compactPadding)
                .padding(.trailing, AppTheme.layout.compactPadding)
            }
            .frame(maxWidth: .infinity, minHeight: Self.minHeight, alignment: .leading)
            .background(alignment: .leading) {
                cover
                    .frame(width: Self.coverWidth)
            }
            // 贴边卡：不加内边距，封面才能直抵卡片圆角边缘
            .appBleedCardStyle(radius: AppTheme.layout.radiusCard)
        }
        .buttonStyle(AppCardButtonStyle())
        .accessibilityElement(children: .combine)
        .accessibilityHint(Text(L10n.explore_open_content))
    }

    // MARK: 左侧封面

    /// 群头像作为左侧封面：高度由所在行决定，宽度固定；缺图时保留底色与占位图标
    private var cover: some View {
        Color.clear
            .overlay {
                if let url = item.avatarURL {
                    KFImage(url)
                        .resizable()
                        .scaledToFill()
                } else {
                    ZStack {
                        AppTheme.colors.surface2
                        AppIcon(systemName: "person.3.fill",
                                size: 22,
                                tint: AppTheme.colors.textTertiary)
                    }
                }
            }
            .clipped()
    }

    // MARK: 标签

    /// 车型 / 群类型：两项都缺省时不渲染该行
    @ViewBuilder
    private var tagRow: some View {
        if !tags.isEmpty {
            HStack(spacing: 6) {
                ForEach(tags, id: \.self) { text in
                    Text(text)
                        .font(AppTheme.fonts.subtext)
                        .foregroundColor(AppTheme.colors.brand)
                        .lineLimit(1)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 2)
                        .background(AppTheme.colors.brand.opacity(0.10))
                        .clipShape(RoundedRectangle(cornerRadius: AppTheme.layout.radiusHardSmall,
                                                    style: .continuous))
                }
                Spacer(minLength: 0)
            }
        }
    }

    private var tags: [String] {
        var texts: [String] = []
        if let series = item.vehicleSeriesName, !series.isEmpty {
            texts.append(series)
        }
        if let groupType = item.groupType, !groupType.isEmpty {
            texts.append(CommunityGroupView.groupTypeTitle(groupType))
        }
        return texts
    }

    // MARK: 成员数

    /// 成员数缺失时不渲染（不用 0 冒充）
    @ViewBuilder
    private var memberRow: some View {
        if let memberCount = item.memberCount {
            HStack(spacing: 4) {
                AppIcon(systemName: "person.2", size: 12, tint: AppTheme.colors.textTertiary)
                Text(String(format: NSLocalizedString("community_member_count", comment: ""), memberCount))
                    .font(AppTheme.fonts.subtext)
                    .foregroundColor(AppTheme.colors.textTertiary)
                    .monospacedDigit()
                    .lineLimit(1)
            }
        }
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
