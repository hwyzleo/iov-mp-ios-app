//
//  CommunityPostView.swift
//  iov
//
//  Created by CR IOS-APP-DSN-CR-026 on 2026/12/08.
//

import SwiftUI

/// 帖子详情（IOS-APP-SPEC设计 §34.7）：
/// 顶部栏 + 作者行 + 正文 + 图片 + 话题 + 只读计数 + 时间 + 根评论 + 回复展开 + 评论输入。
///
/// 浏览匿名可用；发表 / 回复 / 删除评论走登录门禁（登录成功后一次性续跑）。
struct CommunityPostView: View {
    @StateObject var container: MviContainer<CommunityPostIntentProtocol, CommunityPostModelStateProtocol>
    @StateObject private var login = CommunityLoginCoordinator()

    private var intent: CommunityPostIntentProtocol { container.intent }
    private var state: CommunityPostModelStateProtocol { container.model }

    @State private var draft = ""
    @State private var replyTarget: CommunityCommentViewState?
    @State private var pendingDeletion: CommunityCommentViewState?
    /// 帖子删除二次确认（CR-032）
    @State private var isConfirmingPostDeletion = false
    /// 作者取关二次确认（CR-034）
    @State private var pendingUnfollowUserId: String?
    /// 帖子已删除提示（提示约 1 秒后关闭详情页）
    @State private var showsDeletedToast = false
    @FocusState private var inputFocused: Bool

    @Environment(\.dismiss) private var dismiss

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
        .onChange(of: state.didDeletePost) { deleted in
            guard deleted else { return }
            withAnimation { showsDeletedToast = true }
            DispatchQueue.main.asyncAfter(deadline: .now() + 1.2) {
                dismiss()
            }
        }
        .overlay(alignment: .bottom) {
            if showsDeletedToast {
                CommunityToastView(message: L10n.community_post_delete_toast)
                    .padding(.bottom, 96)
                    .transition(.opacity)
            }
        }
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
    }

    // MARK: - 内容

    @ViewBuilder
    private func content(_ detail: CommunityPostDetailViewState) -> some View {
        VStack(spacing: 0) {
            TopBackTitleBar(titleLocal: L10n.community_post_title)

            ScrollView {
                VStack(alignment: .leading, spacing: AppTheme.layout.spacing) {
                    // CR-028：详情头部独立布局（正文不限行 + 全宽逐张大图 + 分层分割线，不套卡片框）
                    // CR-034：作者行昵称右侧关注按钮（登录门禁 + 取关二次确认由本页承担）
                    CommunityPostDetailHeader(post: detail.post,
                                              accessibilityLabel: detail.post.content,
                                              onTapAuthor: authorTap(detail.post.userId),
                                              onTapFollow: requestFollow,
                                              isFollowBusy: state.followingUserIds.contains(detail.post.userId ?? ""),
                                              onTapTopic: { intent.onTapTopic(topicId: $0, name: $1) })
                        .alert(L10n.community_user_unfollow_confirm,
                               isPresented: Binding(get: { pendingUnfollowUserId != nil },
                                                    set: { if !$0 { pendingUnfollowUserId = nil } })) {
                            Button(L10n.cancel, role: .cancel) { pendingUnfollowUserId = nil }
                            Button(L10n.community_user_unfollow, role: .destructive) {
                                if let userId = pendingUnfollowUserId {
                                    intent.onTapFollow(userId: userId)
                                }
                                pendingUnfollowUserId = nil
                            }
                        }

                    postActions(detail.post)

                    if let groupId = detail.post.groupId {
                        groupChip(groupId)
                    }

                    commentSection(detail)
                }
                .padding(.horizontal, AppTheme.layout.margin)
                .padding(.top, 12)
                .padding(.bottom, 24)
            }
            .scrollIndicators(.hidden)

            inputBar
        }
        .appScreenBackground()
    }

    /// 作者本人操作区（CR-032）：转发对所有人可见，编辑 / 删除仅作者本人
    private func postActions(_ post: ExplorePostItemViewState) -> some View {
        let currentUserId = UserManager.getUser()?.userId
        let isAuthor = CommunityAuthorRule.isAuthor(postUserId: post.userId, currentUserId: currentUserId)
        return HStack(spacing: 10) {
            actionButton(title: L10n.community_post_repost,
                         icon: "arrow.2.squarepath",
                         tint: AppTheme.colors.brand) {
                login.requireLogin { intent.onTapRepost() }
            }

            if isAuthor {
                actionButton(title: L10n.community_post_edit,
                             icon: "square.and.pencil",
                             tint: AppTheme.colors.textPrimary) {
                    login.requireLogin { intent.onTapEdit() }
                }

                if state.isDeletingPost {
                    ProgressView()
                        .progressViewStyle(.circular)
                        .tint(AppTheme.colors.danger)
                        .frame(height: 32)
                        .padding(.horizontal, 12)
                } else {
                    actionButton(title: L10n.community_post_delete,
                                 icon: "trash",
                                 tint: AppTheme.colors.danger) {
                        isConfirmingPostDeletion = true
                    }
                }
            }

            Spacer(minLength: 0)
        }
        .alert(isPresented: $isConfirmingPostDeletion) {
            Alert(title: Text(L10n.community_post_delete_confirm),
                  primaryButton: .destructive(Text(L10n.community_post_delete)) {
                      login.requireLogin { intent.deletePost() }
                  },
                  secondaryButton: .cancel(Text(L10n.cancel)))
        }
        .padding(.top, 4)
    }

    private func actionButton(title: LocalizedStringKey,
                              icon: String,
                              tint: Color,
                              action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 6) {
                AppIcon(systemName: icon, size: 14, tint: tint)
                Text(title)
                    .font(AppTheme.fonts.subtext.weight(.semibold))
                    .foregroundColor(tint)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .background(AppTheme.colors.surface2)
            .clipShape(RoundedRectangle(cornerRadius: AppTheme.layout.radiusBadge, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: AppTheme.layout.radiusBadge, style: .continuous)
                    .strokeBorder(AppTheme.colors.border, lineWidth: AppTheme.layout.borderWidth)
            )
        }
        .buttonStyle(.plain)
    }

    private func groupChip(_ groupId: String) -> some View {
        Button(action: { intent.onTapGroup(groupId: groupId) }) {
            HStack(spacing: 6) {
                AppIcon(systemName: "person.3.fill", size: 14)
                Text(L10n.community_group_label)
                    .font(AppTheme.fonts.subtext)
                AppIcon(systemName: "chevron.right", size: 12)
            }
            .foregroundColor(AppTheme.colors.brand)
            .padding(.horizontal, 10)
            .padding(.vertical, 6)
            .background(AppTheme.colors.brand.opacity(0.10))
            .clipShape(RoundedRectangle(cornerRadius: AppTheme.layout.radiusBadge, style: .continuous))
        }
        .buttonStyle(.plain)
    }

    private func commentSection(_ detail: CommunityPostDetailViewState) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            Text(String(format: NSLocalizedString("community_comment_section", comment: ""),
                        state.displayedCommentCount))
                .font(AppTheme.fonts.title1)
                .foregroundColor(AppTheme.colors.textPrimary)

            if detail.comments.isEmpty {
                Text(L10n.community_empty_comments)
                    .font(AppTheme.fonts.subtext)
                    .foregroundColor(AppTheme.colors.textTertiary)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 20)
            } else {
                ForEach(detail.comments) { comment in
                    rootComment(comment)
                    if state.expandedReplyRootIds.contains(comment.id) {
                        replies(for: comment)
                    }
                }
            }
        }
    }

    private func rootComment(_ comment: CommunityCommentViewState) -> some View {
        CommunityCommentRow(comment: comment,
                            currentUserId: UserManager.getUser()?.userId,
                            isDeleting: state.deletingCommentIds.contains(comment.id),
                            onTapAuthor: authorTap(comment.userId),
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
                                        onTapAuthor: authorTap(reply.userId),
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

    // MARK: - 输入栏

    private var inputBar: some View {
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
                            .frame(width: 44, height: 44)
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

    // MARK: - 动作

    /// 详情头部关注按钮：未登录先登录并续跑一次；已关注走二次确认后取关（CR-034）
    private func requestFollow(_ userId: String, isFollowed: Bool) {
        login.requireLogin {
            if isFollowed {
                pendingUnfollowUserId = userId
            } else {
                intent.onTapFollow(userId: userId)
            }
        }
    }

    /// 作者 / 评论作者点击：userId 缺失时不提供可点行为（不回退 userId）
    private func authorTap(_ userId: String?) -> (() -> Void)? {
        guard let raw = userId?.trimmingCharacters(in: .whitespacesAndNewlines), !raw.isEmpty else { return nil }
        return { intent.onTapUser(raw) }
    }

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

    // MARK: - 错误

    private func error(_ failure: CommunityFailure) -> some View {
        VStack(spacing: 0) {
            TopBackTitleBar(titleLocal: L10n.community_post_title)
            ExploreStatusView(icon: "bubble.left.and.exclamationmark.bubble.right",
                              message: failure.localizedKey,
                              actionTitle: L10n.community_retry,
                              iconColor: AppTheme.colors.warning,
                              action: { intent.retry() })
        }
        .appScreenBackground()
    }
}

// MARK: - 评论行

struct CommunityCommentRow: View {
    let comment: CommunityCommentViewState
    let currentUserId: String?
    var isReply = false
    var isDeleting = false
    /// 待审标记：仅本人可见（服务端只对本人生成 PENDING，展示层再校验归属）
    var showsPendingBadge = false
    /// 点击作者进入他人主页（CR-034）
    var onTapAuthor: (() -> Void)?
    let onReply: (() -> Void)?
    let onDelete: (() -> Void)?

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            ExploreAvatarView(url: comment.authorAvatarURL, size: isReply ? 24 : 32)
                .padding(.leading, isReply ? 32 : 0)
                .onTapGesture { onTapAuthor?() }

            VStack(alignment: .leading, spacing: 4) {
                HStack(spacing: 6) {
                    if let author = comment.authorName {
                        Text(author)
                            .font(AppTheme.fonts.subtext.weight(.semibold))
                            .foregroundColor(AppTheme.colors.textPrimary)
                            .lineLimit(1)
                            .onTapGesture { onTapAuthor?() }
                    }
                    if let createdAt = comment.createdAt {
                        Text(CommunityDateFormatter.string(from: createdAt))
                            .font(AppTheme.fonts.subtext)
                            .monospacedDigit()
                            .foregroundColor(AppTheme.colors.textTertiary)
                    }
                    if showsPendingBadge {
                        Text(L10n.community_activity_pending_review)
                            .font(AppTheme.fonts.subtext)
                            .foregroundColor(AppTheme.colors.warning)
                            .padding(.horizontal, 6)
                            .padding(.vertical, 2)
                            .background(AppTheme.colors.warning.opacity(0.12))
                            .clipShape(RoundedRectangle(cornerRadius: AppTheme.layout.radiusHardSmall, style: .continuous))
                    }
                    Spacer(minLength: 0)
                }

                if let content = comment.content, !content.isEmpty {
                    Text(content)
                        .font(AppTheme.fonts.body)
                        .foregroundColor(AppTheme.colors.textPrimary)
                        .fixedSize(horizontal: false, vertical: true)
                }

                HStack(spacing: AppTheme.layout.spacing) {
                    if let onReply = onReply {
                        Button(action: onReply) {
                            Text(L10n.community_reply)
                                .font(AppTheme.fonts.subtext)
                        }
                        .buttonStyle(.plain)
                        .foregroundColor(AppTheme.colors.textSecondary)
                    }

                    if comment.canDelete(currentUserId: currentUserId), let onDelete = onDelete {
                        if isDeleting {
                            ProgressView()
                                .progressViewStyle(.circular)
                                .tint(AppTheme.colors.brand)
                                .scaleEffect(0.6)
                        } else {
                            Button(action: onDelete) {
                                Text(L10n.community_delete)
                                    .font(AppTheme.fonts.subtext)
                            }
                            .buttonStyle(.plain)
                            .foregroundColor(AppTheme.colors.danger)
                        }
                    }
                    Spacer(minLength: 0)
                }
            }
        }
    }
}
