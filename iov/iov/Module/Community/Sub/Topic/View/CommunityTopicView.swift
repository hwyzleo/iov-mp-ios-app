//
//  CommunityTopicView.swift
//  iov
//
//  Created by CR IOS-APP-DSN-CR-041 on 2026/12/24.
//

import SwiftUI

/// 话题下帖子列表（IOS-APP-DSN-CR-041）。
///
/// 数据只来自 mkt-comm `GET /api/mobile/comm/v1/topic/{topicId}/posts`
///（匿名可读、仅已发布帖子、物理分页、page 0 基）。
/// 分页展示帖子卡片（点击进既有帖子详情）；首屏失败可重试、空列表有空态、加页失败走非阻塞 banner。
struct CommunityTopicView: View {
    @StateObject var container: MviContainer<CommunityTopicIntentProtocol, CommunityTopicModelStateProtocol>
    /// 话题名（页面标题直接展示该名称；缺失 / 空白时回退通用标题）
    var topicName: String? = nil
    /// 关注 / 取关登录门禁（与群帖子 / 社区流一致）
    @StateObject private var login = CommunityLoginCoordinator()

    private var intent: CommunityTopicIntentProtocol { container.intent }
    private var state: CommunityTopicModelStateProtocol { container.model }

    /// 取关二次确认目标作者
    @State private var pendingUnfollowUserId: String?

    var body: some View {
        VStack(spacing: 0) {
            TopBackTitleBar(title: resolvedTitle,
                            titleLocal: resolvedTitle == nil ? L10n.community_topic_posts_title : nil)

            if let failure = state.presentationError {
                ExploreInlineErrorBanner(message: failure.localizedKey,
                                         canRetry: false,
                                         onRetry: {},
                                         onDismiss: { intent.dismissPresentationError() })
                    .padding(.horizontal, AppTheme.layout.margin)
                    .padding(.top, 8)
            }

            content
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .animation(.easeInOut(duration: 0.2), value: state.presentationError)
        .background(AppTheme.colors.background)
        .onAppear { intent.viewOnAppear() }
        .fullScreenCover(isPresented: $login.showLogin, onDismiss: {
            login.handleLoginDismissed()
        }) {
            LoginPage.buildMobileLogin()
        }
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
    }

    // MARK: - 标题

    /// 标题直接使用话题名（去首尾空白）；缺失 / 空白回退通用标题
    private var resolvedTitle: String? {
        let trimmed = (topicName ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }

    // MARK: - 内容

    @ViewBuilder
    private var content: some View {
        switch state.contentState {
        case .loading:
            Spacer()
            ProgressView()
                .progressViewStyle(.circular)
                .tint(AppTheme.colors.brand)
                .scaleEffect(1.6)
            Spacer()
        case let .error(failure):
            ExploreStatusView(icon: "number",
                              message: failure.localizedKey,
                              actionTitle: L10n.community_retry,
                              iconColor: AppTheme.colors.warning,
                              action: { intent.retry() })
        case .content:
            postsContent
        }
    }

    @ViewBuilder
    private var postsContent: some View {
        if let posts = state.posts {
            if posts.items.isEmpty {
                ScrollView {
                    VStack(spacing: 12) {
                        AppIcon(systemName: "number", size: 34, tint: AppTheme.colors.textTertiary)
                        Text(L10n.community_topic_posts_empty)
                            .font(AppTheme.fonts.body)
                            .foregroundColor(AppTheme.colors.textSecondary)
                    }
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 64)
                }
                .scrollIndicators(.hidden)
            } else {
                ScrollView {
                    LazyVStack(spacing: 10) {
                        ForEach(posts.items) { item in
                            CommunityPostCard(item: item,
                                              action: { _ in intent.onTapPost(postId: item.postId) },
                                              onTapAuthor: { intent.onTapUser($0) },
                                              onTapFollow: { userId, followed in requestFollow(userId: userId, isFollowed: followed) },
                                              isFollowBusy: state.followingUserIds.contains(item.userId ?? ""),
                                              onTapTopic: { intent.onTapTopic(topicId: $0, name: $1) })
                        }
                    }
                    .padding(.horizontal, AppTheme.layout.margin)
                    .padding(.top, 10)
                    .padding(.bottom, 24)

                    if posts.hasMore {
                        if state.isLoadingMore {
                            ProgressView()
                                .progressViewStyle(.circular)
                                .tint(AppTheme.colors.brand)
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 12)
                        } else {
                            Button(action: { intent.loadMorePosts() }) {
                                Text(L10n.community_load_more)
                            }
                            .buttonStyle(AppSecondaryButtonStyle())
                            .frame(maxWidth: .infinity)
                            .padding(.horizontal, AppTheme.layout.margin)
                            .padding(.bottom, 24)
                        }
                    }
                }
                .scrollIndicators(.hidden)
            }
        } else {
            Spacer()
        }
    }

    // MARK: - 动作

    /// 关注按钮：未登录先登录并续跑一次；已关注走二次确认后取关
    private func requestFollow(userId: String, isFollowed: Bool) {
        login.requireLogin {
            if isFollowed {
                pendingUnfollowUserId = userId
            } else {
                intent.onTapFollow(userId: userId)
            }
        }
    }
}
