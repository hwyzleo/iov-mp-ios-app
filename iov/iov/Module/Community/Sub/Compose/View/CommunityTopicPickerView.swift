//
//  CommunityTopicPickerView.swift
//  iov
//
//  Created by CR IOS-APP-DSN-CR-040 on 2026/12/23.
//

import SwiftUI

/// 话题选择器（sheet 呈现，IOS-APP-DSN-CR-040 §48.4）。
///
/// 分页展示已有话题（话题名 + 帖子数，置顶优先由服务端排序）；
/// 正文已含同名 `#name#` 的话题标记「已添加」且不可选；
/// 支持加载更多、空态 / 错误态重试、插入失败提示（超限 / 已添加 / 名称非法）。
struct CommunityTopicPickerView: View {

    let topics: [CommunityTopicViewState]
    let state: CommunityTopicPickerState
    let hasMore: Bool
    let isLoadingMore: Bool
    let loadMoreError: CommunityFailure?
    let insertionFailure: CommunityTopicInsertionFailure?
    let isAdded: (String) -> Bool
    let onSelect: (CommunityTopicViewState) -> Void
    let onLoadMore: () -> Void
    let onRetry: () -> Void
    let onDismissInsertionError: () -> Void
    let onClose: () -> Void

    var body: some View {
        VStack(spacing: 0) {
            header
            if let failure = insertionFailure {
                ExploreInlineErrorBanner(message: LocalizedStringKey(failure.messageKey),
                                         canRetry: false,
                                         onRetry: {},
                                         onDismiss: onDismissInsertionError)
                    .padding(.horizontal, AppTheme.layout.margin)
                    .padding(.top, 8)
            }
            content
        }
        .background(AppTheme.colors.background)
        .appScreenBackground()
    }

    // MARK: - 头部

    private var header: some View {
        HStack(spacing: 8) {
            Text(L10n.community_topic_title)
                .font(AppTheme.fonts.title1)
                .foregroundColor(AppTheme.colors.textPrimary)
            Spacer(minLength: 0)
            Button(action: onClose) {
                AppIcon(systemName: "xmark", size: 12, tint: AppTheme.colors.textSecondary)
                    .frame(width: 32, height: 32)
                    .background(AppTheme.colors.surface2)
                    .clipShape(Circle())
                    .overlay(
                        Circle().strokeBorder(AppTheme.colors.border,
                                              lineWidth: AppTheme.layout.borderWidth)
                    )
            }
            .buttonStyle(.plain)
            .accessibilityLabel(Text(L10n.community_topic_close))
        }
        .padding(.horizontal, AppTheme.layout.margin)
        .padding(.top, 16)
        .padding(.bottom, 12)
    }

    // MARK: - 内容

    @ViewBuilder
    private var content: some View {
        switch state {
        case .idle, .loading:
            loadingView
        case let .error(failure):
            errorView(failure)
        case .empty:
            emptyView
        case .content:
            topicList
        }
    }

    private var loadingView: some View {
        ProgressView()
            .progressViewStyle(.circular)
            .tint(AppTheme.colors.brand)
            .scaleEffect(1.3)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func errorView(_ failure: CommunityFailure) -> some View {
        VStack(spacing: 12) {
            Text(failure.localizedKey)
                .font(AppTheme.fonts.body)
                .foregroundColor(AppTheme.colors.textSecondary)
                .multilineTextAlignment(.center)
            Button(action: onRetry) {
                Text(L10n.community_retry)
                    .font(AppTheme.fonts.body.weight(.semibold))
                    .foregroundColor(AppTheme.colors.onBrand)
                    .padding(.horizontal, 20)
                    .frame(height: 40)
                    .background(AppTheme.colors.brand)
                    .clipShape(RoundedRectangle(cornerRadius: AppTheme.layout.radiusCard, style: .continuous))
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, AppTheme.layout.margin)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var emptyView: some View {
        Text(L10n.community_topic_empty)
            .font(AppTheme.fonts.body)
            .foregroundColor(AppTheme.colors.textTertiary)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private var topicList: some View {
        ScrollView {
            LazyVStack(spacing: 10) {
                ForEach(topics) { topic in
                    topicRow(topic)
                        .onAppear {
                            if topic.id == topics.last?.id {
                                triggerLoadMoreIfNeeded()
                            }
                        }
                }
                footer
            }
            .padding(.horizontal, AppTheme.layout.margin)
            .padding(.top, 4)
            .padding(.bottom, 24)
        }
        .scrollIndicators(.hidden)
    }

    private func topicRow(_ topic: CommunityTopicViewState) -> some View {
        let added = isAdded(topic.name)
        return Button(action: {
            if !added { onSelect(topic) }
        }) {
            HStack(alignment: .top, spacing: 10) {
                Text("#")
                    .font(.system(size: 17, weight: .bold))
                    .foregroundColor(AppTheme.colors.brand)
                    .frame(width: 22, alignment: .center)

                VStack(alignment: .leading, spacing: 4) {
                    HStack(spacing: 6) {
                        Text(topic.name)
                            .font(AppTheme.fonts.body.weight(.semibold))
                            .foregroundColor(AppTheme.colors.textPrimary)
                            .lineLimit(1)
                        if topic.top {
                            Text(L10n.community_topic_pinned)
                                .font(AppTheme.fonts.subtext)
                                .foregroundColor(AppTheme.colors.brand)
                                .padding(.horizontal, 6)
                                .padding(.vertical, 2)
                                .background(AppTheme.colors.brand.opacity(0.14))
                                .clipShape(RoundedRectangle(cornerRadius: AppTheme.layout.radiusBadge,
                                                            style: .continuous))
                        }
                    }
                    if let description = topic.description, !description.isEmpty {
                        Text(description)
                            .font(AppTheme.fonts.subtext)
                            .foregroundColor(AppTheme.colors.textSecondary)
                            .lineLimit(2)
                    }
                }

                Spacer(minLength: 0)

                VStack(alignment: .trailing, spacing: 4) {
                    if added {
                        Text(L10n.community_topic_added)
                            .font(AppTheme.fonts.subtext.weight(.semibold))
                            .foregroundColor(AppTheme.colors.textTertiary)
                    }
                    if let postCount = topic.postCount {
                        Text(String(format: NSLocalizedString("community_topic_post_count", comment: ""),
                                    postCount))
                            .font(AppTheme.fonts.subtext)
                            .monospacedDigit()
                            .foregroundColor(AppTheme.colors.textTertiary)
                    }
                }
            }
            .padding(12)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(AppTheme.colors.surface2)
            .clipShape(RoundedRectangle(cornerRadius: AppTheme.layout.radiusCard, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: AppTheme.layout.radiusCard, style: .continuous)
                    .strokeBorder(AppTheme.colors.border, lineWidth: AppTheme.layout.borderWidth)
            )
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .disabled(added)
        .opacity(added ? 0.55 : 1)
        .accessibilityLabel(Text(topic.name))
    }

    @ViewBuilder
    private var footer: some View {
        if isLoadingMore {
            ProgressView()
                .progressViewStyle(.circular)
                .tint(AppTheme.colors.brand)
                .padding(.vertical, 12)
        } else if let failure = loadMoreError {
            VStack(spacing: 6) {
                Text(failure.localizedKey)
                    .font(AppTheme.fonts.subtext)
                    .foregroundColor(AppTheme.colors.textSecondary)
                Button(action: onLoadMore) {
                    Text(L10n.community_topic_load_more)
                        .font(AppTheme.fonts.subtext.weight(.semibold))
                        .foregroundColor(AppTheme.colors.brand)
                }
                .buttonStyle(.plain)
            }
            .padding(.vertical, 10)
        } else if hasMore {
            Button(action: onLoadMore) {
                Text(L10n.community_topic_load_more)
                    .font(AppTheme.fonts.subtext.weight(.semibold))
                    .foregroundColor(AppTheme.colors.brand)
                    .frame(maxWidth: .infinity)
                    .frame(height: 40)
                    .background(AppTheme.colors.surface2)
                    .clipShape(RoundedRectangle(cornerRadius: AppTheme.layout.radiusCard, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: AppTheme.layout.radiusCard, style: .continuous)
                            .strokeBorder(AppTheme.colors.border, lineWidth: AppTheme.layout.borderWidth)
                    )
            }
            .buttonStyle(.plain)
        }
    }

    private func triggerLoadMoreIfNeeded() {
        guard hasMore, !isLoadingMore, loadMoreError == nil else { return }
        onLoadMore()
    }
}
