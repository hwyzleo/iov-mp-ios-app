//
//  CommunityActivityView.swift
//  iov
//
//  Created by CR IOS-APP-DSN-CR-027 on 2026/12/09.
//

import SwiftUI
import Kingfisher

/// 活动详情（IOS-APP-SPEC设计 §35.4 / §35.10）：
/// 顶部全宽封面背景图（含返回按钮）+ 标题 + 摘要 + 地区/起止时间 + 只读计数 + 正文 + 评论区 + 点赞。
///
/// 浏览匿名可用；发表 / 回复 / 删除评论与点赞走登录门禁（登录成功后一次性续跑）。
/// 活动评论先审后发：本人待审评论带「审核中」标记，评论数只计服务端可见数。
struct CommunityActivityView: View {
    @StateObject var container: MviContainer<CommunityActivityIntentProtocol, CommunityActivityModelStateProtocol>
    @StateObject private var login = CommunityLoginCoordinator()
    @Environment(\.dismiss) private var dismiss

    private var intent: CommunityActivityIntentProtocol { container.intent }
    private var state: CommunityActivityModelStateProtocol { container.model }

    @State private var draft = ""
    @State private var replyTarget: CommunityCommentViewState?
    @State private var pendingDeletion: CommunityCommentViewState?
    @State private var bodyHeight: CGFloat = 1
    @FocusState private var inputFocused: Bool

    var body: some View {
        ZStack(alignment: .top) {
            switch state.contentState {
            case .loading:
                ProgressView()
                    .progressViewStyle(.circular)
                    .tint(AppTheme.colors.brand)
                    .scaleEffect(1.6)
            case .content:
                if let detail = state.detail {
                    content(detail)
                }
            case let .error(failure):
                error(failure)
            }

            if let failure = state.presentationError {
                ExploreInlineErrorBanner(message: failure.localizedKey,
                                         canRetry: false,
                                         onRetry: {},
                                         onDismiss: { intent.dismissPresentationError() })
                    .padding(.horizontal, AppTheme.layout.margin)
                    .padding(.top, 56)
                    .transition(.move(edge: .top).combined(with: .opacity))
            }
        }
        .animation(.easeInOut(duration: 0.2), value: state.presentationError)
        .background(AppTheme.colors.background)
        .onAppear { intent.viewOnAppear() }
        .onChange(of: state.isSubmitting) { submitting in
            guard !submitting, state.presentationError == nil else { return }
            // 提交成功：清空草稿与回复目标
            draft = ""
            replyTarget = nil
            inputFocused = false
        }
        .fullScreenCover(isPresented: $login.showLogin, onDismiss: {
            login.handleLoginDismissed()
        }) {
            LoginPage.buildMobileLogin()
        }
        .alert(item: $pendingDeletion) { comment in
            Alert(title: Text(L10n.community_delete_confirm),
                  primaryButton: .destructive(Text(L10n.community_delete)) {
                      delete(comment)
                  },
                  secondaryButton: .cancel(Text(L10n.cancel)))
        }
        .modifier(CommunityActivityRouter(subjects: state.routerSubject, intent: intent))
    }

    // MARK: - 内容

    @ViewBuilder
    private func content(_ detail: ExploreActivityDetailViewState) -> some View {
        GeometryReader { proxy in
            let heroHeight = heroHeight(for: proxy.size.width)

            ZStack(alignment: .topLeading) {
                VStack(spacing: 0) {
                    ScrollView {
                        VStack(spacing: 0) {
                            // 1. 封面作为顶部背景图（全宽、无边框、无圆角，底部渐隐到页面底色）
                            heroImage(detail, width: proxy.size.width, height: heroHeight)

                            VStack(alignment: .leading, spacing: AppTheme.layout.spacing) {
                                // 2. 标题 + 摘要
                                if let title = trimmed(detail.title) {
                                    Text(title)
                                        .font(AppTheme.fonts.bigTitle)
                                        .foregroundColor(AppTheme.colors.textPrimary)
                                        .fixedSize(horizontal: false, vertical: true)
                                }
                                if let summary = trimmed(detail.summary) {
                                    Text(summary)
                                        .font(AppTheme.fonts.body)
                                        .foregroundColor(AppTheme.colors.textSecondary)
                                        .fixedSize(horizontal: false, vertical: true)
                                }

                                // 3. 展示状态 + 地区 + 起止时间 + 只读计数
                                metaSection(detail)

                                // 4. 正文（CMS 已清洗 HTML，无脚本）
                                if let document = ExploreArticleHTMLDocumentBuilder.makeDocument(html: detail.bodyHTML ?? "") {
                                    ExploreArticleHTMLView(html: document,
                                                           isScrollEnabled: false,
                                                           onContentHeightChange: { height in
                                                               guard abs(bodyHeight - height) > 0.5 else { return }
                                                               bodyHeight = height
                                                           })
                                        .frame(maxWidth: .infinity)
                                        .frame(height: max(bodyHeight, 1))
                                }

                                commentSection(detail)
                            }
                            .padding(.horizontal, AppTheme.layout.margin)
                            .padding(.top, 14)
                            .padding(.bottom, 24)
                        }
                    }
                    .scrollIndicators(.hidden)
                    .ignoresSafeArea(edges: .top)

                    bottomBar
                }

                // 返回按钮悬浮在封面顶部（不渲染页面标题，保持封面背景完整）
                backButton
                    .padding(.leading, AppTheme.layout.margin)
                    .padding(.top, 8)
            }
        }
    }

    // MARK: - 顶部封面背景

    /// 封面高度：全宽下 4:3，且不低于 240pt；无封面时同尺寸保留底色，避免标题直接贴屏幕顶
    private func heroHeight(for width: CGFloat) -> CGFloat {
        return max(width * 0.75, 240)
    }

    private func heroImage(_ detail: ExploreActivityDetailViewState,
                           width: CGFloat,
                           height: CGFloat) -> some View {
        let url = detail.cover?.url ?? detail.galleryImages.first?.url
        return ZStack(alignment: .bottom) {
            if let url = url {
                KFImage(url)
                    .resizable()
                    .aspectRatio(contentMode: .fill)
                    .frame(width: width, height: height)
                    .clipped()
                    .accessibilityLabel(Text(detail.title ?? NSLocalizedString("community_activity_title", comment: "")))
            } else {
                AppTheme.colors.surface2
                    .frame(width: width, height: height)
            }

            // 底部渐隐到页面底色，保证下方标题与正文衔接自然
            LinearGradient(colors: [AppTheme.colors.background.opacity(0),
                                    AppTheme.colors.background.opacity(0.55),
                                    AppTheme.colors.background],
                           startPoint: .center,
                           endPoint: .bottom)
                .frame(width: width, height: height * 0.55)
                .allowsHitTesting(false)
        }
        .frame(width: width, height: height)
    }

    private var backButton: some View {
        Button(action: { dismiss() }) {
            AppIcon(systemName: "chevron.left", size: 18, tint: AppTheme.colors.textPrimary)
                .frame(width: 36, height: 36)
                .background(AppTheme.colors.background.opacity(0.65))
                .clipShape(Circle())
                .overlay(
                    Circle()
                        .strokeBorder(AppTheme.colors.border, lineWidth: AppTheme.layout.borderWidth)
                )
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text(NSLocalizedString("community_back", comment: "")))
    }

    private func metaSection(_ detail: ExploreActivityDetailViewState) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(spacing: 8) {
                phaseBadge(detail.phase)

                if let region = trimmed(detail.regionText) {
                    Text(region)
                        .font(AppTheme.fonts.subtext)
                        .foregroundColor(AppTheme.colors.textSecondary)
                        .lineLimit(1)
                }
                Spacer(minLength: 0)
            }

            if let range = timeRangeText(detail) {
                HStack(spacing: 6) {
                    AppIcon(systemName: "calendar", size: 14, tint: AppTheme.colors.textTertiary)
                    Text(range)
                        .font(AppTheme.fonts.subtext)
                        .monospacedDigit()
                        .foregroundColor(AppTheme.colors.textTertiary)
                }
            }

            if state.displayedLikeCount != nil || state.displayedCommentCount != nil {
                HStack(spacing: AppTheme.layout.spacing) {
                    if let likeCount = state.displayedLikeCount {
                        Label(String(format: NSLocalizedString("community_activity_like_count", comment: ""), likeCount),
                              systemImage: "heart")
                            .labelStyle(.titleAndIcon)
                    }
                    if let commentCount = state.displayedCommentCount {
                        Label(String(format: NSLocalizedString("community_activity_comment_count", comment: ""), commentCount),
                              systemImage: "bubble.left")
                            .labelStyle(.titleAndIcon)
                    }
                }
                .font(AppTheme.fonts.subtext)
                .foregroundColor(AppTheme.colors.textTertiary)
            }
        }
    }

    private func phaseBadge(_ phase: ExploreActivityPhase) -> some View {
        Text(phase.localizedKey)
            .font(AppTheme.fonts.subtext.weight(.semibold))
            .foregroundColor(phase.foregroundColor)
            .padding(.horizontal, 10)
            .padding(.vertical, 4)
            .background(phase.badgeColor)
            .clipShape(RoundedRectangle(cornerRadius: AppTheme.layout.radiusBadge, style: .continuous))
    }

    // MARK: - 评论

    private func commentSection(_ detail: ExploreActivityDetailViewState) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            if let count = state.displayedCommentCount {
                Text(String(format: NSLocalizedString("community_comment_section", comment: ""), count))
                    .font(AppTheme.fonts.title1)
                    .foregroundColor(AppTheme.colors.textPrimary)
            } else {
                Text(L10n.community_activity_comments_title)
                    .font(AppTheme.fonts.title1)
                    .foregroundColor(AppTheme.colors.textPrimary)
            }

            if let failure = state.commentsError, state.comments.isEmpty {
                VStack(alignment: .leading, spacing: 8) {
                    Text(failure.localizedKey)
                        .font(AppTheme.fonts.subtext)
                        .foregroundColor(AppTheme.colors.textTertiary)
                    Button(action: { intent.retryComments() }) {
                        Text(L10n.community_retry)
                            .font(AppTheme.fonts.subtext.weight(.semibold))
                    }
                    .buttonStyle(.plain)
                    .foregroundColor(AppTheme.colors.brand)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.vertical, 12)
            } else if state.comments.isEmpty {
                Text(L10n.community_empty_comments)
                    .font(AppTheme.fonts.subtext)
                    .foregroundColor(AppTheme.colors.textTertiary)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 20)
            } else {
                ForEach(state.comments) { comment in
                    rootComment(comment)
                    if state.expandedReplyRootIds.contains(comment.id) {
                        replies(for: comment)
                    }
                }

                if state.commentsHasMore {
                    if state.isLoadingComments {
                        ProgressView()
                            .progressViewStyle(.circular)
                            .tint(AppTheme.colors.brand)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 8)
                    } else {
                        Button(action: { intent.loadMoreComments() }) {
                            Text(L10n.community_load_more)
                        }
                        .buttonStyle(.plain)
                        .font(AppTheme.fonts.subtext.weight(.semibold))
                        .foregroundColor(AppTheme.colors.brand)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 8)
                    }
                }
            }
        }
    }

    private func rootComment(_ comment: CommunityCommentViewState) -> some View {
        CommunityCommentRow(comment: comment,
                            currentUserId: UserManager.getUser()?.userId,
                            isDeleting: state.deletingCommentIds.contains(comment.id),
                            showsPendingBadge: comment.showsPendingBadge(currentUserId: UserManager.getUser()?.userId),
                            onReply: {
                                replyTarget = comment
                                inputFocused = true
                            },
                            onDelete: { pendingDeletion = comment })
        .overlay(alignment: .bottomLeading) {
            if comment.replyCount > 0 {
                Button(action: { intent.toggleReplies(rootId: comment.id) }) {
                    HStack(spacing: 4) {
                        Text(state.expandedReplyRootIds.contains(comment.id)
                             ? L10n.community_collapse_replies
                             : LocalizedStringKey(String(format: NSLocalizedString("community_expand_replies", comment: ""),
                                                         comment.replyCount)))
                        AppIcon(systemName: state.expandedReplyRootIds.contains(comment.id)
                                ? "chevron.up" : "chevron.down",
                                size: 12)
                    }
                    .font(AppTheme.fonts.subtext)
                    .foregroundColor(AppTheme.colors.brand)
                }
                .buttonStyle(.plain)
                .padding(.leading, 46)
                .padding(.bottom, -18)
            }
        }
        .padding(.bottom, comment.replyCount > 0 ? 18 : 0)
    }

    @ViewBuilder
    private func replies(for comment: CommunityCommentViewState) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            if let page = state.replyPages[comment.id] {
                ForEach(page.items) { reply in
                    CommunityCommentRow(comment: reply,
                                        currentUserId: UserManager.getUser()?.userId,
                                        isReply: true,
                                        isDeleting: state.deletingCommentIds.contains(reply.id),
                                        showsPendingBadge: reply.showsPendingBadge(currentUserId: UserManager.getUser()?.userId),
                                        onReply: nil,
                                        onDelete: { pendingDeletion = reply })
                }

                if page.hasMore {
                    if state.loadingReplyRootIds.contains(comment.id) {
                        ProgressView()
                            .progressViewStyle(.circular)
                            .tint(AppTheme.colors.brand)
                    } else {
                        Button(action: { intent.loadMoreReplies(rootId: comment.id) }) {
                            Text(L10n.community_more_replies)
                                .font(AppTheme.fonts.subtext)
                        }
                        .buttonStyle(.plain)
                        .foregroundColor(AppTheme.colors.brand)
                    }
                }
            } else if state.loadingReplyRootIds.contains(comment.id) {
                ProgressView()
                    .progressViewStyle(.circular)
                    .tint(AppTheme.colors.brand)
                    .padding(.leading, 46)
            } else if let failure = state.replyErrors[comment.id] {
                Text(failure.localizedKey)
                    .font(AppTheme.fonts.subtext)
                    .foregroundColor(AppTheme.colors.warning)
                    .padding(.leading, 46)
            }
        }
        .padding(.leading, 46)
        .padding(.top, 4)
    }

    // MARK: - 底部操作条（点赞 + 评论输入）

    private var bottomBar: some View {
        VStack(spacing: 6) {
            if let target = replyTarget {
                HStack(spacing: 6) {
                    Text(String(format: NSLocalizedString("community_reply_to", comment: ""),
                                target.authorName ?? NSLocalizedString("community_someone", comment: "")))
                        .font(AppTheme.fonts.subtext)
                        .foregroundColor(AppTheme.colors.textSecondary)
                        .lineLimit(1)
                    Spacer(minLength: 0)
                    Button(action: { replyTarget = nil }) {
                        AppIcon(systemName: "xmark.circle.fill", size: 16, tint: AppTheme.colors.textTertiary)
                    }
                    .buttonStyle(.plain)
                }
                .padding(.horizontal, AppTheme.layout.margin)
            }

            HStack(spacing: 10) {
                likeButton

                if state.canComment {
                    HStack(spacing: 10) {
                        TextField(L10n.community_comment_placeholder, text: $draft, axis: .vertical)
                            .font(AppTheme.fonts.body)
                            .foregroundColor(AppTheme.colors.textPrimary)
                            .tint(AppTheme.colors.brand)
                            .lineLimit(1...4)
                            .focused($inputFocused)
                            .padding(.horizontal, 12)
                            .padding(.vertical, 9)
                            .background(AppTheme.colors.surface2)
                            .clipShape(RoundedRectangle(cornerRadius: AppTheme.layout.radiusCard, style: .continuous))
                            .overlay(
                                RoundedRectangle(cornerRadius: AppTheme.layout.radiusCard, style: .continuous)
                                    .strokeBorder(AppTheme.colors.border, lineWidth: AppTheme.layout.borderWidth)
                            )

                        Button(action: send) {
                            if state.isSubmitting {
                                ProgressView()
                                    .progressViewStyle(.circular)
                                    .tint(AppTheme.colors.brand)
                                    .frame(width: 56, height: 44)
                            } else {
                                Text(L10n.community_send)
                                    .font(AppTheme.fonts.body.weight(.semibold))
                                    .foregroundColor(AppTheme.colors.onBrand)
                                    .frame(width: 64, height: 44)
                                    .background(AppTheme.colors.brand)
                                    .clipShape(RoundedRectangle(cornerRadius: AppTheme.layout.radiusCard, style: .continuous))
                            }
                        }
                        .buttonStyle(.plain)
                        .disabled(state.isSubmitting || draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                        .opacity(draft.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty ? 0.5 : 1)
                    }
                } else {
                    Spacer(minLength: 0)
                    Text(L10n.community_activity_comments_closed)
                        .font(AppTheme.fonts.subtext)
                        .foregroundColor(AppTheme.colors.textTertiary)
                }
            }
            .padding(.horizontal, AppTheme.layout.margin)
            .padding(.vertical, 8)
        }
        .background(AppTheme.colors.surface1)
        .overlay(alignment: .top) {
            Rectangle()
                .fill(AppTheme.colors.border)
                .frame(height: 1)
        }
    }

    private var likeButton: some View {
        Button(action: toggleLike) {
            HStack(spacing: 4) {
                if state.isLiking {
                    ProgressView()
                        .progressViewStyle(.circular)
                        .tint(AppTheme.colors.brand)
                        .scaleEffect(0.7)
                } else {
                    AppIcon(systemName: state.displayedLiked ? "heart.fill" : "heart",
                            size: 20,
                            tint: state.displayedLiked ? AppTheme.colors.danger : AppTheme.colors.textSecondary)
                }
                if let count = state.displayedLikeCount {
                    Text("\(count)")
                        .font(AppTheme.fonts.subtext)
                        .monospacedDigit()
                        .foregroundColor(state.displayedLiked ? AppTheme.colors.danger : AppTheme.colors.textSecondary)
                }
            }
            .frame(minWidth: 44, minHeight: 44)
        }
        .buttonStyle(.plain)
        .disabled(!state.canLike || state.isLiking)
        .opacity(state.canLike ? 1 : 0.4)
        .accessibilityLabel(state.displayedLiked ? L10n.community_activity_liked : L10n.community_activity_like)
    }

    // MARK: - 动作

    private func send() {
        let content = draft.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !content.isEmpty else { return }
        let parentId = replyTarget?.id
        login.requireLogin {
            intent.submitComment(content: content, parentId: parentId)
        }
    }

    private func delete(_ comment: CommunityCommentViewState) {
        login.requireLogin {
            intent.deleteComment(commentId: comment.id)
        }
    }

    private func toggleLike() {
        guard state.canLike else { return }
        login.requireLogin {
            intent.toggleLike()
        }
    }

    // MARK: - 展示辅助

    private func timeRangeText(_ detail: ExploreActivityDetailViewState) -> String? {
        let formatter = DateFormatter()
        formatter.locale = .current
        formatter.dateFormat = "yyyy-MM-dd HH:mm"
        let start = detail.startAt.map { formatter.string(from: $0) }
        let end = detail.endAt.map { formatter.string(from: $0) }
        switch (start, end) {
        case let (start?, end?):
            return "\(start) - \(end)"
        case let (start?, nil):
            return start
        case let (nil, end?):
            return end
        default:
            return nil
        }
    }

    private func trimmed(_ text: String?) -> String? {
        guard let value = text?.trimmingCharacters(in: .whitespacesAndNewlines),
              !value.isEmpty else {
            return nil
        }
        return value
    }

    // MARK: - 错误

    private func error(_ failure: CommunityFailure) -> some View {
        VStack(spacing: 0) {
            TopBackTitleBar(titleLocal: L10n.community_activity_title)
            ExploreStatusView(icon: "calendar.badge.exclamationmark",
                              message: failure.localizedKey,
                              actionTitle: L10n.community_retry,
                              iconColor: AppTheme.colors.warning,
                              action: { intent.retry() })
        }
        .appScreenBackground()
    }
}
