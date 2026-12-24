//
//  CommunityView.swift
//  IOV
//
//  Created by hwyz_leo on 2024/8/31.
//

import SwiftUI

struct CommunityPage: View {

    @StateObject var container: MviContainer<CommunityIntentProtocol, CommunityModelStateProtocol>
    private var intent: CommunityIntentProtocol { container.intent }
    private var state: CommunityModelStateProtocol { container.model }

    @State private var isRefreshing = false

    /// 发帖 / 关注登录门禁：未登录先登录，登录成功后自动续跑一次（CR-032 / CR-034）
    @StateObject private var login = CommunityLoginCoordinator()

    /// 信息流卡片取关二次确认目标作者（CR-034）
    @State private var pendingUnfollowUserId: String?

    var body: some View {
        ZStack(alignment: .top) {
            if state.channels.isEmpty {
                // 首屏尚无频道：整页状态（加载 / 空态 / 错误）
                switch state.contentState {
                case .loading:
                    ProgressView()
                        .progressViewStyle(.circular)
                        .tint(AppTheme.colors.brand)
                        .scaleEffect(1.6)
                case .content:
                    ContentView(intent: intent,
                                page: state.page,
                                channels: state.channels,
                                selectedChannelCode: state.selectedChannelCode,
                                contentState: state.contentState,
                                loadingMoreComponentIds: state.loadingMoreComponentIds,
                                followingUserIds: state.followingUserIds,
                                lastRefreshedAt: state.lastRefreshedAt,
                                isRefreshing: $isRefreshing,
                                onTapPublish: requestPublish,
                                onTapFollow: requestFollow)
                case .empty:
                    EmptyStateView(onRefresh: { intent.refresh() })
                case let .error(failure):
                    ErrorStateView(failure: failure, onRetry: { intent.retry() })
                }
            } else {
                // 已有频道：保留搜索区 + 频道栏，仅内容区随 `.loading / .empty / .error` 变化
                // （CR-030 §38.6：空态/错误态不得整页替换，否则频道栏一并消失，用户无法切频道自救）
                ContentView(intent: intent,
                            page: state.page,
                            channels: state.channels,
                            selectedChannelCode: state.selectedChannelCode,
                            contentState: state.contentState,
                            loadingMoreComponentIds: state.loadingMoreComponentIds,
                            followingUserIds: state.followingUserIds,
                            lastRefreshedAt: state.lastRefreshedAt,
                            isRefreshing: $isRefreshing,
                            onTapPublish: requestPublish,
                            onTapFollow: requestFollow)
            }

            if let error = state.presentationError {
                ExploreInlineErrorBanner(message: error.messageKey,
                                         canRetry: error.canRetry,
                                         onRetry: { intent.retryPresentationError() },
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
        .background(AppTheme.colors.background)
        .onChange(of: state.isRefreshing) { refreshing in
            isRefreshing = refreshing
        }
        .onAppear {
            intent.viewOnAppear()
        }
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

    /// 发布键：需登录；未登录先登录、成功后自动续跑一次（CR-032 §40.7）
    private func requestPublish() {
        login.requireLogin {
            intent.onTapPublish()
        }
    }

    /// 信息流卡片关注按钮：未登录先登录并续跑一次；已关注走二次确认后取关（CR-034）
    private func requestFollow(_ userId: String, isFollowed: Bool) {
        login.requireLogin {
            if isFollowed {
                pendingUnfollowUserId = userId
            } else {
                intent.onTapFollow(userId: userId)
            }
        }
    }
}

// MARK: - 内容

extension CommunityPage {

    struct ContentView: View {
        let intent: CommunityIntentProtocol
        /// 页面快照：内容层只以**值类型**入参，不持有模型引用。
        /// SwiftUI 仅依赖入参是否变化来决定是否重绘子视图：若传模型引用，模型刷新后入参指针不变，
        /// 内容层会被跳过重绘（表现为「下拉刷新成功但页面不变」「分页追加后列表不更新」）。
        let page: ExplorePageViewState?
        let channels: [ExploreChannelViewState]
        let selectedChannelCode: String?
        /// 内容区状态：已取到频道后，加载 / 空态 / 错误态只在内容区表达，频道栏保留
        let contentState: ExploreContentState
        let loadingMoreComponentIds: Set<String>
        /// 关注 / 取关在途的作者（CR-034）
        var followingUserIds: Set<String> = []
        /// 最近一次刷新完成时间：时间戳由模型驱动，避免依赖 `isRefreshing` 的 onChange 而丢失
        let lastRefreshedAt: Date?
        @Binding var isRefreshing: Bool
        /// 点击右上角「+」发布键（登录门禁由外层承担，CR-032）
        var onTapPublish: () -> Void = {}
        /// 点击信息流卡片作者关注按钮（登录门禁与取关二次确认由外层承担，CR-034）
        var onTapFollow: (String, Bool) -> Void = { _, _ in }

        var body: some View {
            VStack(spacing: 0) {
                // 顶部搜索区：胶囊搜索入口（点击进入聚合搜索页，CR-031）+ 发光圆形发布键
                HStack(spacing: 12) {
                    Button(action: { intent.onTapSearch() }) {
                        HStack(spacing: 10) {
                            AppIcon(systemName: "magnifyingglass",
                                    size: 18,
                                    tint: AppTheme.colors.textSecondary)
                            Text(LocalizedStringKey("search_explore_placeholder"))
                                .font(AppTheme.fonts.body)
                                .foregroundColor(AppTheme.colors.textSecondary)
                                .lineLimit(1)
                            Spacer(minLength: 0)
                        }
                        .padding(.horizontal, AppTheme.layout.margin)
                        .frame(maxWidth: .infinity, minHeight: 44)
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .background(AppTheme.colors.surface2)
                    .clipShape(RoundedRectangle(cornerRadius: AppTheme.layout.radiusPanel, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: AppTheme.layout.radiusPanel, style: .continuous)
                            .strokeBorder(AppTheme.colors.border, lineWidth: AppTheme.layout.borderWidth)
                    )
                    .accessibilityAddTraits(.isButton)
                    .accessibilityLabel(Text(LocalizedStringKey("search_explore_placeholder")))

                    Button(action: { onTapPublish() }) {
                        AppIcon(systemName: "plus", size: 20, tint: AppTheme.colors.brand)
                            .frame(width: 44, height: 44)
                            .background(AppTheme.colors.surface2)
                            .clipShape(Circle())
                            .overlay(
                                Circle().strokeBorder(AppTheme.colors.brand.opacity(0.50),
                                                      lineWidth: AppTheme.layout.borderWidth)
                            )
                            .shadow(color: AppTheme.colors.brand.opacity(0.22), radius: 8)
                    }
                    .buttonStyle(AppCardButtonStyle())
                    .accessibilityLabel(Text(L10n.explore_publish))
                }
                .padding(.horizontal, AppTheme.layout.margin)
                .padding(.top, 8)
                .padding(.bottom, 12)

                ChannelBar(channels: channels,
                           selectedChannelCode: selectedChannelCode,
                           onSelect: { intent.selectChannel(code: $0) })

                RefreshScrollView(offDown: CGFloat(page?.components.count ?? 0) * 220.0,
                                  listH: ScreenH - kNavHeight - kBottomSafeHeight - 100,
                                  refreshing: $isRefreshing,
                                  lastUpdateTime: lastRefreshedAt,
                                  refreshTrigger: {
                                      isRefreshing = false
                                      intent.refresh()
                                  }) {
                    contentArea
                        .id(contentIdentity)
                }
                .scrollIndicators(.hidden)
            }
            .background(AppTheme.colors.background)
        }

        /// 内容区视图身份：内容态按发布版本重建；空/错/加载态各自固定身份
        private var contentIdentity: String {
            switch contentState {
            case .content:
                return page?.releaseId ?? "explore-content"
            case .loading:
                return "explore-loading"
            case .empty:
                return "explore-empty"
            case let .error(failure):
                return "explore-error-\(failure)"
            }
        }

        @ViewBuilder
        private var contentArea: some View {
            switch contentState {
            case .loading:
                ProgressView()
                    .progressViewStyle(.circular)
                    .tint(AppTheme.colors.brand)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 80)
            case .content:
                // 发布版本号作为显式视图身份：CMS 重新发布后强制重建整棵页面子树，
                // 避免 TabView / 轮播等子视图复用旧内容（表现为下拉刷新“数据不变”）。
                Content(intent: intent,
                        page: page,
                        loadingMoreComponentIds: loadingMoreComponentIds,
                        followingUserIds: followingUserIds,
                        onTapFollow: onTapFollow)
            case .empty:
                EmptyStateView(onRefresh: { intent.refresh() }, fillsHeight: false)
                    .padding(.vertical, 32)
            case let .error(failure):
                ErrorStateView(failure: failure, onRetry: { intent.retry() }, fillsHeight: false)
                    .padding(.vertical, 32)
            }
        }
    }

    struct ChannelBar: View {
        let channels: [ExploreChannelViewState]
        let selectedChannelCode: String?
        let onSelect: (String) -> Void

        var body: some View {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: AppTheme.layout.sectionSpacing) {
                    ForEach(channels) { channel in
                        let selected = channel.code == selectedChannelCode
                        Button(action: { onSelect(channel.code) }) {
                            VStack(spacing: 6) {
                                Text(channel.name)
                                    .font(selected ? AppTheme.fonts.title1 : AppTheme.fonts.body)
                                    .foregroundColor(selected ? AppTheme.colors.textPrimary : AppTheme.colors.textSecondary)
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
                .animation(.easeInOut(duration: 0.18), value: selectedChannelCode)
            }
        }
    }

    struct Content: View {
        let intent: CommunityIntentProtocol
        /// 与 `ContentView` 同理：页面与加载态全部以值入参，保证模型变更后本视图必然重绘
        let page: ExplorePageViewState?
        let loadingMoreComponentIds: Set<String>
        /// 关注 / 取关在途的作者（CR-034）
        var followingUserIds: Set<String> = []
        /// 信息流卡片作者关注按钮（登录门禁与二次确认由外层承担，CR-034）
        var onTapFollow: (String, Bool) -> Void = { _, _ in }

        var body: some View {
            VStack(spacing: AppTheme.layout.sectionSpacing) {
                if let page {
                    ForEach(page.components) { component in
                        switch component.content {
                        case let .cardGrid(grid):
                            switch grid.style {
                            case .carousel:
                                // 焦点卡只显示图片（不叠加组件标题徽标），指示条底部居中
                                CommunityPage.CardCarousel(state: grid,
                                                           action: { intent.onTapItem(target: $0) })
                            default:
                                CommunityPage.CardGrid(state: grid,
                                                       action: { intent.onTapItem(target: $0) })
                            }
                        case let .articleFeed(feed):
                            CommunityPage.ArticleFeed(
                                componentId: component.id,
                                state: feed,
                                isLoadingMore: loadingMoreComponentIds.contains(component.id),
                                action: { intent.onTapItem(target: $0) },
                                loadMore: { intent.loadMore(componentId: component.id) }
                            )
                        case let .communityFeed(feed):
                            CommunityPage.CommunityFeed(
                                componentId: component.id,
                                title: component.title,
                                state: feed,
                                isLoadingMore: loadingMoreComponentIds.contains(component.id),
                                action: { intent.onTapItem(target: $0) },
                                onTapAuthor: { intent.onTapUser($0) },
                                onTapFollow: onTapFollow,
                                onTapTopic: { intent.onTapTopic(topicId: $0, name: $1) },
                                followingUserIds: followingUserIds,
                                loadMore: { intent.loadMore(componentId: component.id) }
                            )
                        case let .communityGroup(group):
                            CommunityPage.CommunityGroupList(
                                componentId: component.id,
                                title: component.title,
                                state: group,
                                isLoadingMore: loadingMoreComponentIds.contains(component.id),
                                action: { intent.onTapItem(target: $0) },
                                loadMore: { intent.loadMore(componentId: component.id) }
                            )
                        case let .activityFeed(feed):
                            CommunityPage.ActivityFeed(
                                componentId: component.id,
                                title: component.title,
                                state: feed,
                                isLoadingMore: loadingMoreComponentIds.contains(component.id),
                                action: { intent.onTapItem(target: $0) },
                                loadMore: { intent.loadMore(componentId: component.id) }
                            )
                        case .unknown:
                            EmptyView()
                        }
                    }
                }

                Spacer()
                    .frame(height: 120)
            }
            .padding(.horizontal, AppTheme.layout.margin)
            .padding(.top, AppTheme.layout.compactPadding)
        }
    }
}

// MARK: - 状态视图

extension CommunityPage {

    struct EmptyStateView: View {
        let onRefresh: () -> Void
        /// 内容区空态时为 false：不再撑满整屏（频道栏保留在外层）
        var fillsHeight: Bool = true

        var body: some View {
            ExploreStatusView(icon: "square.grid.2x2",
                              message: L10n.explore_empty_channels,
                              actionTitle: L10n.explore_refresh,
                              fillsHeight: fillsHeight,
                              action: onRefresh)
        }
    }

    struct ErrorStateView: View {
        let failure: ExploreFailure
        let onRetry: () -> Void
        /// 内容区错误态时为 false：不再撑满整屏（频道栏保留在外层）
        var fillsHeight: Bool = true

        var body: some View {
            ExploreStatusView(icon: "exclamationmark.triangle",
                              message: failure.localizedKey,
                              actionTitle: L10n.explore_retry,
                              iconColor: AppTheme.colors.warning,
                              fillsHeight: fillsHeight,
                              action: onRetry)
        }
    }
}

// MARK: - Previews

#if DEBUG
struct CommunityView_Previews: PreviewProvider {
    static var previews: some View {
        let page = ExplorePageViewState(
            schemaVersion: 1,
            channelCode: "recommend",
            channelName: "推荐",
            releaseId: "release-1",
            publishedAt: Date(),
            components: [
                ExploreComponentViewState(
                    id: "banner-1",
                    sortNo: 1,
                    title: "专题 · 冰雪试驾",
                    content: .cardGrid(ExploreCardGridComponentViewState(
                        style: .carousel,
                        intervalSeconds: 5,
                        items: [
                            ExploreCardItemViewState(id: "b1",
                                                     cardId: "b1",
                                                     revisionId: "rev-b1",
                                                     name: "尽享雪地之美",
                                                     summary: "全地形雪地模式深度体验",
                                                     cover: ExploreImageViewState(url: nil,
                                                                                 width: nil,
                                                                                 height: nil,
                                                                                 mime: nil,
                                                                                 size: nil),
                                                     images: [],
                                                     imageCount: 0,
                                                     imageLayout: nil,
                                                     target: .invalid)
                        ]
                    ))
                ),
                ExploreComponentViewState(
                    id: "feed-1",
                    sortNo: 2,
                    title: "最新",
                    content: .articleFeed(ExploreArticleFeedComponentViewState(
                        items: [
                            ExploreArticleCardViewState(
                                id: "a1",
                                sortNo: 1,
                                title: "开源汽车——旅途的最佳伴侣",
                                summary: "趁春节假期，一家四口回了趟四川老家。",
                                authorName: "hwyz_leo",
                                authorAvatarURL: nil,
                                authorBadge: "车主",
                                displayAt: Date(),
                                images: [],
                                imageCount: 0,
                                imageLayout: nil,
                                likeCount: 128,
                                commentCount: 34,
                                target: .invalid
                            )
                        ],
                        hasMore: false,
                        nextCursor: nil
                    ))
                )
            ]
        )
        CommunityPage.ContentView(intent: PreviewCommunityIntent(),
                                  page: page,
                                  channels: [ExploreChannelViewState(code: "recommend", name: "推荐", sortNo: 1)],
                                  selectedChannelCode: "recommend",
                                  contentState: .content,
                                  loadingMoreComponentIds: [],
                                  lastRefreshedAt: Date(),
                                  isRefreshing: .constant(false))
            .background(AppTheme.colors.background)
            .previewLayout(.sizeThatFits)
            .preferredColorScheme(.dark)
    }
}

private final class PreviewCommunityIntent: CommunityIntentProtocol {
    func viewOnAppear() {}
    func refresh() {}
    func retry() {}
    func selectChannel(code: String) {}
    func loadMore(componentId: String) {}
    func onTapItem(target: ExploreTargetViewState) {}
    func onTapUser(_ userId: String) {}
    func onTapTopic(topicId: String, name: String?) {}
    func retryPresentationError() {}
    func dismissPresentationError() {}
    func onTapSearch() {}
    func onTapPublish() {}
    func onTapFollow(userId: String) {}
    func dismissFollowError() {}
}
#endif

#if DEBUG
struct CommunityPageState_Previews: PreviewProvider {
    static var previews: some View {
        Group {
            CommunityPage.EmptyStateView(onRefresh: {})
                .previewDisplayName("Empty")
            CommunityPage.ErrorStateView(failure: .serviceUnavailable, onRetry: {})
                .previewDisplayName("Error")
        }
        .preferredColorScheme(.dark)
        .environment(\.sizeCategory, .accessibilityExtraLarge)
    }
}
#endif
