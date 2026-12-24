//
//  CommunityPostDetailHeader.swift
//  iov
//
//  Created by CR IOS-APP-DSN-CR-028 on 2026/12/10.
//

import SwiftUI

/// 帖子详情头部（IOS-APP-SPEC设计 §36.5 / R-028-2～R-028-4）：
/// 作者行 → 正文（不限行）→ 全宽逐张大图 → 话题 → 只读计数 → 时间。
///
/// 与信息流卡片刻意分离（INV-028-2）：不使用信息流的多图网格（九宫格 / 拼块），
/// 不套列表卡片容器；改用全宽分层 + 间距 + 细分割线组织。
/// 图片按 `width/height` 比例展示（缺尺寸回退 4:3），点击进图集并定位到该张。
struct CommunityPostDetailHeader: View {
    let post: ExplorePostItemViewState
    /// 图集文案（沿用正文，仅用于无障碍标签）
    var accessibilityLabel: String?
    /// 点击作者进入他人主页（CR-034；作者 userID 缺失时由调用方传 nil）
    var onTapAuthor: (() -> Void)?
    /// 点击作者昵称右侧关注按钮（CR-034）；参数：作者 userId + 当前是否已关注
    var onTapFollow: ((String, Bool) -> Void)?
    /// 关注 / 取关在途（按钮 loading 且禁用）
    var isFollowBusy: Bool = false
    /// 点击话题 chip（IOS-APP-DSN-CR-041）：仅当 `topicRefs` 按位置存在且 topicId 非空时触发；
    /// 参数为（topicId, 话题展示名）
    var onTapTopic: ((String, String?) -> Void)?

    @State private var gallery: ExploreImageGalleryContext?

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            if showsAuthorRow {
                authorRow

                divider
            }

            if let content = post.content, !content.isEmpty {
                // 正文不限行：详情必须展示全文（R-028-2）
                Text(content)
                    .font(AppTheme.fonts.body)
                    .foregroundColor(AppTheme.colors.textPrimary)
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }

            if !post.images.isEmpty {
                imagesSection
            }

            if !post.topics.isEmpty {
                topicsRow
            }

            if let location = post.location, !location.normalized.name.isEmpty {
                CommunityPostLocationRow(location: location)
            }

            if hasMetrics {
                divider
                metricsRow
            }

            if let createdAt = post.createdAt {
                Text(CommunityDateFormatter.string(from: createdAt))
                    .font(AppTheme.fonts.subtext)
                    .monospacedDigit()
                    .foregroundColor(AppTheme.colors.textTertiary)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .exploreImageGallery($gallery)
    }

    // MARK: - 作者行

    private var showsAuthorRow: Bool {
        return post.authorName != nil || post.authorAvatarURL != nil
    }

    private var authorRow: some View {
        HStack(spacing: 8) {
            HStack(spacing: 10) {
                ExploreAvatarView(url: post.authorAvatarURL,
                                  size: 36,
                                  borderColor: AppTheme.colors.brand.opacity(0.45))

                if let author = post.authorName {
                    Text(author)
                        .font(AppTheme.fonts.body.weight(.semibold))
                        .foregroundColor(AppTheme.colors.textPrimary)
                        .lineLimit(1)
                }
            }
            .contentShape(Rectangle())
            .onTapGesture { onTapAuthor?() }

            Spacer(minLength: 8)

            followButton
        }
    }

    /// 作者行最右侧关注按钮（居右）：仅当服务端下发作者关注态、非本人帖子且提供回调时渲染
    @ViewBuilder
    private var followButton: some View {
        if let followed = post.followed,
           let onTapFollow = onTapFollow,
           let userId = post.userId?.trimmingCharacters(in: .whitespacesAndNewlines),
           !userId.isEmpty,
           userId != currentUserID {
            CommunityFollowButton(followed: followed,
                                  isBusy: isFollowBusy,
                                  action: { onTapFollow(userId, followed) })
        }
    }

    private var currentUserID: String? {
        guard let raw = UserManager.getUser()?.userId else { return nil }
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }

    // MARK: - 图集（全宽逐张）

    private var imagesSection: some View {
        VStack(spacing: 8) {
            ForEach(Array(post.images.enumerated()), id: \.offset) { index, image in
                Button(action: { openGallery(at: index) }) {
                    ExploreRemoteImage(image: image,
                                       aspectRatio: ExploreImageGalleryMath.aspectRatio(for: image),
                                       cornerRadius: AppTheme.layout.radiusBadge,
                                       accessibilityLabel: accessibilityLabel ?? post.content)
                }
                .buttonStyle(.plain)
                .accessibilityHint(Text(L10n.community_image_gallery_hint))
            }
        }
        .frame(maxWidth: .infinity)
    }

    private func openGallery(at index: Int) {
        guard !post.images.isEmpty else { return }
        gallery = ExploreImageGalleryContext(images: post.images,
                                             initialIndex: index,
                                             accessibilityLabel: accessibilityLabel ?? post.content)
    }

    // MARK: - 话题

    private var topicsRow: some View {
        HStack(spacing: 8) {
            ForEach(Array(post.topics.prefix(3).enumerated()), id: \.offset) { index, topic in
                topicChip(topic, index: index)
            }
            Spacer(minLength: 0)
        }
    }

    /// 话题 chip：有对应非空 topicId 且提供了回调时可点（进话题帖子列表）；
    /// 否则仅展示、不可点击（不伪造 topicId、不回退按名字跳转）。
    @ViewBuilder
    private func topicChip(_ topic: String, index: Int) -> some View {
        if let topicId = post.clickableTopicId(at: index), let onTapTopic = onTapTopic {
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

    // MARK: - 只读指标

    private var hasMetrics: Bool {
        return post.likeCount != nil || post.commentCount != nil
    }

    /// 只读计数：仅点赞数 + 评论数（浏览数不进展示，与信息流卡片同口径；仅作者侧 / 运营侧使用）
    private var metricsRow: some View {
        HStack(spacing: AppTheme.layout.sectionSpacing) {
            if let likeCount = post.likeCount {
                metric(icon: "heart", count: likeCount, label: L10n.community_like)
            }
            if let commentCount = post.commentCount {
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

    // MARK: - 分层分割线

    private var divider: some View {
        Rectangle()
            .fill(AppTheme.colors.border)
            .frame(height: AppTheme.layout.borderWidth)
    }
}
