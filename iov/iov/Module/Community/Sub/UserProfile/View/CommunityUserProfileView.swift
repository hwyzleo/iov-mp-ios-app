//
//  CommunityUserProfileView.swift
//  iov
//
//  Created by CR IOS-APP-DSN-CR-034 on 2026/12/12.
//

import SwiftUI

/// 他人主页（IOS-APP-DSN-CR-034 §42.5）：
/// 主页头部（头像 / 昵称 / 关注按钮 / 关注·粉丝·发布计数）+ 该用户已发布帖子分页。
///
/// 浏览匿名可用；关注 / 取关走登录门禁（登录成功后一次性续跑）并二次确认取关；
/// 主页不可见（104002 / 104018）只展示「主页不可见」态，不伪造计数与帖子。
struct CommunityUserProfileView: View {

    @StateObject var container: MviContainer<CommunityUserProfileIntentProtocol, CommunityUserProfileModelStateProtocol>
    @StateObject private var login = CommunityLoginCoordinator()

    private var intent: CommunityUserProfileIntentProtocol { container.intent }
    private var state: CommunityUserProfileModelStateProtocol { container.model }

    /// 取关二次确认
    @State private var isConfirmingUnfollow = false

    var body: some View {
        VStack(spacing: 0) {
            TopBackTitleBar(titleLocal: L10n.community_user_profile_title)

            if let banner = state.bannerError {
                ExploreInlineErrorBanner(message: banner.localizedKey,
                                         canRetry: false,
                                         onRetry: {},
                                         onDismiss: { intent.onDismissBanner() })
                    .padding(.top, 8)
            }

            content
        }
        // 撑满安全区（空态 / 加载态不得回缩为固有高度，否则整页会在屏幕中央塌陷）
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .background(AppTheme.colors.background)
        .navigationBarHidden(true)
        .onAppear { intent.viewOnAppear() }
        .fullScreenCover(isPresented: $login.showLogin, onDismiss: {
            login.handleLoginDismissed()
        }) {
            LoginPage.buildMobileLogin()
        }
        .alert(L10n.community_user_unfollow_confirm, isPresented: $isConfirmingUnfollow) {
            Button(L10n.cancel, role: .cancel) {}
            Button(L10n.community_user_unfollow, role: .destructive) {
                login.requireLogin { intent.unfollow() }
            }
        }
        .modifier(CommunityUserProfileRouter(subjects: state.routerSubject, intent: intent))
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
        case .invisible:
            InvisibleState()
        case let .error(failure):
            ExploreStatusView(icon: "person.crop.circle.badge.questionmark",
                              message: failure.localizedKey,
                              actionTitle: L10n.community_retry,
                              iconColor: AppTheme.colors.warning,
                              action: { intent.retry() })
        case .content:
            if let profile = state.profile {
                profileContent(profile)
            }
        }
    }

    @ViewBuilder
    private func profileContent(_ profile: CommunityUserProfileViewState) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                Header(profile: profile,
                       isSubmittingFollow: state.isSubmittingFollow,
                       onTapFollow: { login.requireLogin { intent.follow() } },
                       onTapUnfollow: { isConfirmingUnfollow = true })

                Text(L10n.community_user_posts_title)
                    .font(AppTheme.fonts.title1)
                    .foregroundColor(AppTheme.colors.textPrimary)
                    .padding(.top, 4)

                postsSection
            }
            .padding(.horizontal, AppTheme.layout.margin)
            .padding(.vertical, 12)
        }
    }

    @ViewBuilder
    private var postsSection: some View {
        if state.posts.isEmpty {
            VStack(spacing: 12) {
                AppIcon(systemName: "square.and.pencil")
                    .font(.system(size: 34))
                    .foregroundColor(AppTheme.colors.textTertiary)
                Text(L10n.community_user_profile_empty_posts)
                    .font(AppTheme.fonts.body)
                    .foregroundColor(AppTheme.colors.textSecondary)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 48)
        } else {
            LazyVStack(spacing: 10) {
                ForEach(state.posts) { item in
                    CommunityPostSummaryRow(item: item) { intent.onTapPost(item.postId) }
                        .onAppear {
                            // 末条出现时按 page 递增追加（去重与防重复由 Intent 保证）
                            guard state.hasMorePosts,
                                  !state.isLoadingMore,
                                  item.postId == state.posts.last?.postId else { return }
                            intent.onLoadMore()
                        }
                }
                if state.hasMorePosts || state.isLoadingMore {
                    HStack {
                        Spacer()
                        if state.isLoadingMore {
                            ProgressView().tint(AppTheme.colors.brand)
                        } else {
                            Text(L10n.my_posts_load_more)
                                .font(AppTheme.fonts.subtext)
                                .foregroundColor(AppTheme.colors.textTertiary)
                        }
                        Spacer()
                    }
                    .padding(.vertical, 12)
                }
            }
        }
    }
}

// MARK: - 组件

extension CommunityUserProfileView {

    /// 主页头部：头像 / 昵称 / 关注按钮 / 三项计数（计数为只读展示）
    struct Header: View {
        let profile: CommunityUserProfileViewState
        let isSubmittingFollow: Bool
        let onTapFollow: () -> Void
        let onTapUnfollow: () -> Void

        var body: some View {
            VStack(alignment: .leading, spacing: 18) {
                HStack(alignment: .center, spacing: 14) {
                    ExploreAvatarView(url: profile.avatarURL,
                                      size: 64,
                                      borderColor: AppTheme.colors.brand.opacity(0.45))

                    VStack(alignment: .leading, spacing: 8) {
                        if let nickname = profile.nickname {
                            Text(nickname)
                                .font(AppTheme.fonts.title1)
                                .foregroundColor(AppTheme.colors.textPrimary)
                                .lineLimit(2)
                        } else {
                            Text(L10n.explore_search_user_unnamed)
                                .font(AppTheme.fonts.title1)
                                .foregroundColor(AppTheme.colors.textSecondary)
                                .lineLimit(1)
                        }

                        if profile.showsFollowButton {
                            followButton
                        }
                    }

                    Spacer(minLength: 0)
                }

                HStack(spacing: 0) {
                    StatItem(count: profile.followeeCount, labelKey: "following")
                    StatItem(count: profile.followerCount, labelKey: "followers")
                    StatItem(count: profile.postCount, labelKey: "posts")
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .appCardStyle()
        }

        @ViewBuilder
        private var followButton: some View {
            if isSubmittingFollow {
                ProgressView()
                    .progressViewStyle(.circular)
                    .tint(AppTheme.colors.brand)
                    .frame(width: 96, height: 34)
            } else if profile.followed {
                Button(action: onTapUnfollow) {
                    Text(L10n.community_user_following)
                        .font(AppTheme.fonts.subtext.weight(.semibold))
                        .foregroundColor(AppTheme.colors.brand)
                        .frame(width: 96, height: 34)
                        .overlay(
                            RoundedRectangle(cornerRadius: AppTheme.layout.radiusBadge, style: .continuous)
                                .strokeBorder(AppTheme.colors.brand, lineWidth: AppTheme.layout.borderWidth)
                        )
                }
                .buttonStyle(.plain)
            } else {
                Button(action: onTapFollow) {
                    Text(L10n.community_user_follow)
                        .font(AppTheme.fonts.subtext.weight(.semibold))
                        .foregroundColor(AppTheme.colors.onBrand)
                        .frame(width: 96, height: 34)
                        .background(AppTheme.colors.brand)
                        .clipShape(RoundedRectangle(cornerRadius: AppTheme.layout.radiusBadge, style: .continuous))
                }
                .buttonStyle(.plain)
            }
        }
    }

    /// 只读统计项（与「我的」页统计项视觉一致，但不提供点击）
    struct StatItem: View {
        let count: Int
        let labelKey: String

        var body: some View {
            VStack(spacing: 4) {
                Text("\(count)")
                    .font(.system(size: 18, weight: .bold))
                    .foregroundColor(AppTheme.colors.textPrimary)
                    .monospacedDigit()
                Text(LocalizedStringKey(labelKey))
                    .font(AppTheme.fonts.subtext)
                    .foregroundColor(AppTheme.colors.textSecondary)
            }
            .frame(maxWidth: .infinity)
        }
    }

    /// 主页不可见：只展示事实，不伪造计数 / 帖子 / 关注入口
    struct InvisibleState: View {
        var body: some View {
            VStack(spacing: AppTheme.layout.spacing) {
                ZStack {
                    Circle()
                        .fill(AppTheme.colors.surface2)
                    Circle()
                        .strokeBorder(AppTheme.colors.border, lineWidth: AppTheme.layout.borderWidth)
                    AppIcon(systemName: "eye.slash")
                        .font(.system(size: 28, weight: .medium))
                        .foregroundColor(AppTheme.colors.textTertiary)
                }
                .frame(width: 72, height: 72)

                Text(L10n.community_user_profile_invisible)
                    .font(AppTheme.fonts.body)
                    .foregroundColor(AppTheme.colors.textSecondary)
                    .multilineTextAlignment(.center)
                    .fixedSize(horizontal: false, vertical: true)
                    .padding(.horizontal, AppTheme.layout.margin)
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(AppTheme.colors.background)
        }
    }
}

#if DEBUG
struct CommunityUserProfileView_Previews: PreviewProvider {
    static var previews: some View {
        CommunityUserProfileView.build(userId: "preview-user")
    }
}
#endif
