//
//  CommunitySearchView.swift
//  iov
//
//  Created by CR IOS-APP-DSN-CR-031 on 2026/12/11.
//

import SwiftUI

/// 探索页聚合搜索页（CR-031 / 设计 §39）。
///
/// 交互：顶部胶囊搜索框 → 独立搜索页；综合 Tab 五域首屏拼接（每域 3 条 +「查看更多」），
/// 分域 Tab 独立分页；本地搜索历史（最多 10 条、去重、可清空）。
struct CommunitySearchView: View {

    @StateObject var container: MviContainer<CommunitySearchIntentProtocol, CommunitySearchModelStateProtocol>
    private var intent: CommunitySearchIntentProtocol { container.intent }
    private var state: CommunitySearchModelStateProtocol { container.model }

    @Environment(\.dismiss) private var dismiss
    @FocusState private var isFieldFocused: Bool
    /// 帖子卡片作者关注 / 取关登录门禁（CR-034）
    @StateObject private var login = CommunityLoginCoordinator()
    /// 取关二次确认目标作者
    @State private var pendingUnfollowUserId: String?

    var body: some View {
        VStack(spacing: 0) {
            searchBar

            if state.isKeywordInvalid {
                Text(L10n.explore_search_keyword_invalid)
                    .font(AppTheme.fonts.subtext)
                    .foregroundColor(AppTheme.colors.warning)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(.horizontal, AppTheme.layout.margin)
                    .padding(.bottom, 8)
            }

            if state.submittedKeyword != nil {
                tabBar
            }

            content
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        }
        .background(AppTheme.colors.background)
        .overlay(alignment: .top) {
            if let error = state.presentationError {
                ExploreInlineErrorBanner(message: error.localizedKey,
                                         canRetry: true,
                                         onRetry: { intent.retry() },
                                         onDismiss: { intent.dismissPresentationError() })
                    .padding(.horizontal, AppTheme.layout.margin)
                    .padding(.top, 8)
                    .transition(.move(edge: .top).combined(with: .opacity))
            }

            if let failure = state.followError {
                ExploreInlineErrorBanner(message: failure.localizedKey,
                                         canRetry: false,
                                         onRetry: {},
                                         onDismiss: { intent.dismissFollowError() })
                    .padding(.horizontal, AppTheme.layout.margin)
                    .padding(.top, 8)
                    .transition(.move(edge: .top).combined(with: .opacity))
            }
        }
        .animation(.easeInOut(duration: 0.2), value: state.presentationError)
        .animation(.easeInOut(duration: 0.2), value: state.followError)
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
        .onAppear {
            intent.viewOnAppear()
        }
    }
}

// MARK: - 搜索栏

private extension CommunitySearchView {

    var searchBar: some View {
        HStack(spacing: 12) {
            Button(action: { dismiss() }) {
                AppIcon(systemName: "chevron.left",
                        size: 20,
                        tint: AppTheme.colors.textPrimary)
                    .frame(width: 44, height: 44)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(Text(L10n.explore_search_back))

            HStack(spacing: 10) {
                AppIcon(systemName: "magnifyingglass",
                        size: 18,
                        tint: AppTheme.colors.textSecondary)

                TextField(LocalizedStringKey("search_explore_placeholder"),
                          text: Binding(get: { state.query },
                                        set: { intent.updateQuery($0) }))
                    .font(AppTheme.fonts.body)
                    .foregroundColor(AppTheme.colors.textPrimary)
                    .tint(AppTheme.colors.brand)
                    .focused($isFieldFocused)
                    .submitLabel(.search)
                    .autocorrectionDisabled()
                    .textInputAutocapitalization(.never)
                    .onSubmit { intent.submit(keyword: state.query) }

                if !state.query.isEmpty {
                    Button(action: { intent.clearQuery() }) {
                        AppIcon(systemName: "xmark.circle.fill",
                                size: 16,
                                tint: AppTheme.colors.textTertiary)
                            .frame(width: 28, height: 28)
                            .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(Text(L10n.explore_search_clear))
                }
            }
            .padding(.horizontal, 12)
            .frame(minHeight: 44)
            .background(AppTheme.colors.surface2)
            .clipShape(RoundedRectangle(cornerRadius: AppTheme.layout.radiusPanel, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: AppTheme.layout.radiusPanel, style: .continuous)
                    .strokeBorder(AppTheme.colors.border, lineWidth: AppTheme.layout.borderWidth)
            )
        }
        .padding(.horizontal, AppTheme.layout.margin)
        .padding(.top, 8)
        .padding(.bottom, 12)
    }

    var tabBar: some View {
        ScrollView(.horizontal, showsIndicators: false) {
            HStack(spacing: AppTheme.layout.sectionSpacing) {
                ForEach(ExploreSearchTab.allCases) { tab in
                    let selected = tab == state.selectedTab
                    Button(action: { intent.selectTab(tab) }) {
                        VStack(spacing: 6) {
                            Text(tab.titleKey)
                                .font(selected ? AppTheme.fonts.title1 : AppTheme.fonts.body)
                                .foregroundColor(selected ? AppTheme.colors.textPrimary
                                                          : AppTheme.colors.textSecondary)
                            AppIndicatorBar(isActive: selected,
                                            activeWidth: 20,
                                            height: 4,
                                            inactiveColor: .clear,
                                            glowing: true)
                        }
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(selected ? .isSelected : [])
                }
            }
            .padding(.horizontal, AppTheme.layout.margin)
            .padding(.top, 4)
            .padding(.bottom, 10)
            .animation(.easeInOut(duration: 0.18), value: state.selectedTab)
        }
    }
}

// MARK: - 内容区

private extension CommunitySearchView {

    @ViewBuilder
    var content: some View {
        switch state.contentState {
        case .idle:
            historySection
        case .loading:
            ProgressView()
                .progressViewStyle(.circular)
                .tint(AppTheme.colors.brand)
                .frame(maxWidth: .infinity, maxHeight: .infinity)
        case let .error(failure):
            ExploreStatusView(icon: "exclamationmark.triangle",
                              message: failure.localizedKey,
                              actionTitle: L10n.explore_retry,
                              iconColor: AppTheme.colors.warning,
                              action: { intent.retry() })
        case .empty:
            ExploreStatusView(icon: "magnifyingglass",
                              message: L10n.explore_search_empty,
                              actionTitle: L10n.explore_retry,
                              action: { intent.retry() })
        case .content:
            results
        }
    }

    // MARK: - 搜索历史

    @ViewBuilder
    var historySection: some View {
        if state.history.isEmpty {
            VStack(spacing: AppTheme.layout.spacing) {
                Spacer()
                AppIcon(systemName: "magnifyingglass",
                        size: 28,
                        tint: AppTheme.colors.textTertiary)
                Text(L10n.explore_search_hint)
                    .font(AppTheme.fonts.body)
                    .foregroundColor(AppTheme.colors.textSecondary)
                    .multilineTextAlignment(.center)
                    .padding(.horizontal, AppTheme.layout.margin * 2)
                Spacer()
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
        } else {
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    HStack {
                        Text(L10n.explore_search_history_title)
                            .font(AppTheme.fonts.title1)
                            .foregroundColor(AppTheme.colors.textPrimary)
                        Spacer()
                        Button(action: { intent.clearHistory() }) {
                            Text(L10n.explore_search_history_clear)
                                .font(AppTheme.fonts.subtext)
                                .foregroundColor(AppTheme.colors.textTertiary)
                        }
                        .buttonStyle(.plain)
                    }

                    VStack(spacing: 0) {
                        ForEach(Array(state.history.enumerated()), id: \.offset) { index, keyword in
                            Button(action: {
                                isFieldFocused = false
                                intent.submit(keyword: keyword)
                            }) {
                                HStack(spacing: 12) {
                                    AppIcon(systemName: "clock.arrow.circlepath",
                                            size: 16,
                                            tint: AppTheme.colors.textTertiary)
                                    Text(keyword)
                                        .font(AppTheme.fonts.body)
                                        .foregroundColor(AppTheme.colors.textPrimary)
                                        .lineLimit(1)
                                    Spacer(minLength: 0)
                                    AppIcon(systemName: "arrow.up.left",
                                            size: 14,
                                            tint: AppTheme.colors.textTertiary)
                                }
                                .padding(.vertical, 12)
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(.plain)

                            if index < state.history.count - 1 {
                                Rectangle()
                                    .fill(AppTheme.colors.border)
                                    .frame(height: AppTheme.layout.borderWidth)
                            }
                        }
                    }
                    .padding(.horizontal, AppTheme.layout.compactPadding)
                    .appCardStyle(radius: AppTheme.layout.radiusCard)
                }
                .padding(.horizontal, AppTheme.layout.margin)
                .padding(.top, 8)
            }
            .scrollIndicators(.hidden)
        }
    }

    // MARK: - 结果

    var results: some View {
        ScrollView {
            VStack(spacing: AppTheme.layout.sectionSpacing) {
                if let domains = state.domains {
                    switch state.selectedTab {
                    case .all:
                        allSections(domains)
                    case .posts:
                        postsList(domains.posts, limit: nil)
                    case .users:
                        usersList(domains.users, limit: nil)
                    case .topics:
                        topicsList(domains.topics, limit: nil)
                    case .groups:
                        groupsList(domains.groups, limit: nil)
                    case .activities:
                        activitiesList(domains.activities, limit: nil)
                    }
                }
                Spacer().frame(height: 80)
            }
            .padding(.horizontal, AppTheme.layout.margin)
            .padding(.top, 8)
        }
        .scrollIndicators(.hidden)
    }

    @ViewBuilder
    func allSections(_ domains: ExploreSearchDomainsViewState) -> some View {
        section(.posts,
                domain: domains.posts,
                showsMore: domains.posts.items.count > ExploreSearchTab.previewItemLimit || domains.posts.hasMore) {
            postsList(domains.posts, limit: ExploreSearchTab.previewItemLimit)
        }
        section(.users,
                domain: domains.users,
                showsMore: domains.users.items.count > ExploreSearchTab.previewItemLimit || domains.users.hasMore) {
            usersList(domains.users, limit: ExploreSearchTab.previewItemLimit)
        }
        section(.topics,
                domain: domains.topics,
                showsMore: domains.topics.items.count > ExploreSearchTab.previewItemLimit || domains.topics.hasMore) {
            topicsList(domains.topics, limit: ExploreSearchTab.previewItemLimit)
        }
        section(.groups,
                domain: domains.groups,
                showsMore: domains.groups.items.count > ExploreSearchTab.previewItemLimit || domains.groups.hasMore) {
            groupsList(domains.groups, limit: ExploreSearchTab.previewItemLimit)
        }
        section(.activities,
                domain: domains.activities,
                showsMore: domains.activities.items.count > ExploreSearchTab.previewItemLimit || domains.activities.hasMore) {
            activitiesList(domains.activities, limit: ExploreSearchTab.previewItemLimit)
        }
    }

    /// 综合 Tab 的域级分节：标题 + 「查看更多」；域状态（不可用 / 暂无内容 / 列表）在内容闭包内表达
    @ViewBuilder
    func section<Item: Equatable>(_ tab: ExploreSearchTab,
                                  domain: ExploreSearchDomainViewState<Item>,
                                  showsMore: Bool,
                                  @ViewBuilder content: () -> some View) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 8) {
                RoundedRectangle(cornerRadius: AppTheme.layout.radiusHardSmall, style: .continuous)
                    .fill(AppTheme.colors.brand)
                    .frame(width: 3, height: 16)
                Text(tab.titleKey)
                    .font(AppTheme.fonts.title1)
                    .foregroundColor(AppTheme.colors.textPrimary)
                Spacer(minLength: 0)
                if showsMore {
                    Button(action: { intent.selectTab(tab) }) {
                        HStack(spacing: 2) {
                            Text(L10n.explore_search_view_more)
                                .font(AppTheme.fonts.subtext)
                            AppIcon(systemName: "chevron.right",
                                    size: 12,
                                    tint: AppTheme.colors.textTertiary)
                        }
                        .foregroundColor(AppTheme.colors.textTertiary)
                    }
                    .buttonStyle(.plain)
                }
            }
            .accessibilityElement(children: .combine)

            content()
        }
    }

    /// 域级状态提示：不可用优先于空态（两种事实不得混用）
    @ViewBuilder
    func domainStatus<Item: Equatable>(_ domain: ExploreSearchDomainViewState<Item>) -> some View {
        if domain.unavailable {
            Text(L10n.explore_search_domain_unavailable)
                .font(AppTheme.fonts.subtext)
                .foregroundColor(AppTheme.colors.textTertiary)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.vertical, 12)
        } else if domain.items.isEmpty {
            Text(L10n.explore_search_domain_empty)
                .font(AppTheme.fonts.subtext)
                .foregroundColor(AppTheme.colors.textTertiary)
                .frame(maxWidth: .infinity, alignment: .leading)
                .padding(.vertical, 12)
        }
    }

    // MARK: - 分域列表

    @ViewBuilder
    func postsList(_ domain: ExploreSearchPostsViewState, limit: Int?) -> some View {
        if domain.unavailable || domain.items.isEmpty {
            domainStatus(domain)
        } else {
            VStack(spacing: 12) {
                ForEach(items(domain.items, limit: limit)) { item in
                    CommunityPostCard(item: item,
                                      action: { intent.onTapResult(target: $0) },
                                      onTapAuthor: { intent.onTapUser($0) },
                                      onTapFollow: requestFollow,
                                      isFollowBusy: state.followingUserIds.contains(item.userId ?? ""),
                                      onTapTopic: { intent.onTapTopic(topicId: $0, name: $1) })
                }
                loadMoreRow(tab: .posts, hasMore: domain.hasMore, limit: limit)
            }
        }
    }

    @ViewBuilder
    func groupsList(_ domain: ExploreSearchGroupsViewState, limit: Int?) -> some View {
        if domain.unavailable || domain.items.isEmpty {
            domainStatus(domain)
        } else {
            VStack(spacing: 12) {
                ForEach(items(domain.items, limit: limit)) { item in
                    CommunityGroupRow(item: item,
                                      action: { intent.onTapResult(target: $0) })
                }
                loadMoreRow(tab: .groups, hasMore: domain.hasMore, limit: limit)
            }
        }
    }

    @ViewBuilder
    func activitiesList(_ domain: ExploreSearchActivitiesViewState, limit: Int?) -> some View {
        if domain.unavailable || domain.items.isEmpty {
            domainStatus(domain)
        } else {
            VStack(spacing: 12) {
                ForEach(items(domain.items, limit: limit)) { item in
                    CommunityPage.ActivityCard(item: item,
                                               layout: .list,
                                               action: { intent.onTapResult(target: $0) })
                }
                loadMoreRow(tab: .activities, hasMore: domain.hasMore, limit: limit)
            }
        }
    }

    @ViewBuilder
    func usersList(_ domain: ExploreSearchUsersViewState, limit: Int?) -> some View {
        if domain.unavailable || domain.items.isEmpty {
            domainStatus(domain)
        } else {
            VStack(spacing: 12) {
                ForEach(items(domain.items, limit: limit)) { item in
                    SearchUserRow(item: item) { intent.onTapUser(item.userId) }
                }
                loadMoreRow(tab: .users, hasMore: domain.hasMore, limit: limit)
            }
        }
    }

    @ViewBuilder
    func topicsList(_ domain: ExploreSearchTopicsViewState, limit: Int?) -> some View {
        if domain.unavailable || domain.items.isEmpty {
            domainStatus(domain)
        } else {
            VStack(spacing: 12) {
                ForEach(items(domain.items, limit: limit)) { item in
                    SearchTopicRow(item: item)
                }
                loadMoreRow(tab: .topics, hasMore: domain.hasMore, limit: limit)
            }
        }
    }

    /// 加载更多：仅分域 Tab（`limit == nil`）提供，综合 Tab 通过「查看更多」进入分域
    @ViewBuilder
    func loadMoreRow(tab: ExploreSearchTab, hasMore: Bool, limit: Int?) -> some View {
        if limit == nil, hasMore {
            let loading = state.loadingMoreTabs.contains(tab)
            Button(action: { intent.loadMore() }) {
                HStack(spacing: 8) {
                    if loading {
                        ProgressView()
                            .progressViewStyle(.circular)
                            .tint(AppTheme.colors.brand)
                    }
                    Text(L10n.community_load_more)
                        .font(AppTheme.fonts.subtext.weight(.semibold))
                        .foregroundColor(AppTheme.colors.brand)
                }
                .frame(maxWidth: .infinity)
                .frame(minHeight: AppTheme.layout.minTouchTarget)
            }
            .buttonStyle(AppSecondaryButtonStyle())
            .disabled(loading)
        }
    }

    /// 帖子卡片作者关注按钮：未登录先登录并续跑一次；已关注走二次确认后取关（CR-034）
    func requestFollow(_ userId: String, isFollowed: Bool) {
        login.requireLogin {
            if isFollowed {
                pendingUnfollowUserId = userId
            } else {
                intent.onTapFollow(userId: userId)
            }
        }
    }

    func items<Item>(_ items: [Item], limit: Int?) -> [Item] {
        guard let limit = limit else { return items }
        return Array(items.prefix(limit))
    }
}

// MARK: - 用户 / 话题行

/// 用户结果行：点击进入该用户他人主页（CR-034；话题行仍不可点）。
struct SearchUserRow: View {
    let item: ExploreSearchUserItemViewState
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 12) {
                ExploreAvatarView(url: item.avatarURL, size: 40)
                Group {
                    if let nickname = item.nickname {
                        Text(nickname)
                    } else {
                        Text(L10n.explore_search_user_unnamed)
                    }
                }
                .font(AppTheme.fonts.body)
                .foregroundColor(AppTheme.colors.textPrimary)
                .lineLimit(1)
                Spacer(minLength: 0)
            }
            .padding(AppTheme.layout.cardPadding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .appCardStyle(radius: AppTheme.layout.radiusCard)
            .contentShape(RoundedRectangle(cornerRadius: AppTheme.layout.radiusCard, style: .continuous))
        }
        .buttonStyle(.plain)
        .accessibilityElement(children: .combine)
    }
}

/// 话题结果行：仅展示（本期不做话题页，点击无动作）。
struct SearchTopicRow: View {
    let item: ExploreSearchTopicItemViewState

    var body: some View {
        HStack(spacing: 12) {
            ZStack {
                RoundedRectangle(cornerRadius: AppTheme.layout.radiusBadge, style: .continuous)
                    .fill(AppTheme.colors.surface2)
                AppIcon(systemName: "number", size: 18, tint: AppTheme.colors.brand)
            }
            .frame(width: 40, height: 40)

            VStack(alignment: .leading, spacing: 2) {
                Text(item.name ?? "#")
                    .font(AppTheme.fonts.body)
                    .foregroundColor(AppTheme.colors.textPrimary)
                    .lineLimit(1)
                if let count = item.postCount {
                    Text(String(format: NSLocalizedString("explore_search_topic_posts", comment: ""), count))
                        .font(AppTheme.fonts.subtext)
                        .foregroundColor(AppTheme.colors.textTertiary)
                }
            }
            Spacer(minLength: 0)
        }
        .padding(AppTheme.layout.cardPadding)
        .frame(maxWidth: .infinity, alignment: .leading)
        .appCardStyle(radius: AppTheme.layout.radiusCard)
        .accessibilityElement(children: .combine)
    }
}

// MARK: - Tab 文案

extension ExploreSearchTab {
    var titleKey: LocalizedStringKey {
        switch self {
        case .all: return L10n.explore_search_tab_all
        case .posts: return L10n.explore_search_tab_posts
        case .users: return L10n.explore_search_tab_users
        case .topics: return L10n.explore_search_tab_topics
        case .groups: return L10n.explore_search_tab_groups
        case .activities: return L10n.explore_search_tab_activities
        }
    }
}
