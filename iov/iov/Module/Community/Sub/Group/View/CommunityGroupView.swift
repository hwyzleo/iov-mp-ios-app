//
//  CommunityGroupView.swift
//  iov
//
//  Created by CR IOS-APP-DSN-CR-026 on 2026/12/08.
//

import SwiftUI
import Kingfisher

/// 社群详情（IOS-APP-SPEC设计 §34.7）：群封面作为顶部背景 + 群名 / 简介 / 车型 / 群类型 / 成员数
/// + 只读帖子列表（与探索页社区流同卡版式）。
///
/// 页面不再套卡片：封面全宽铺满顶部并渐隐到页面底色，文字区直接贴页面背景。
/// 公开只读：非成员与匿名均可浏览；群内发帖、置顶、成员治理由服务端限制，客户端不提供入口。
struct CommunityGroupView: View {
    @StateObject var container: MviContainer<CommunityGroupIntentProtocol, CommunityGroupModelStateProtocol>
    /// 关注 / 取关登录门禁（CR-034）
    @StateObject private var login = CommunityLoginCoordinator()

    private var intent: CommunityGroupIntentProtocol { container.intent }
    private var state: CommunityGroupModelStateProtocol { container.model }

    /// 取关二次确认目标作者
    @State private var pendingUnfollowUserId: String?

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
                if let group = state.group {
                    content(group)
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

    // MARK: - 动作

    /// 关注按钮：未登录先登录并续跑一次；已关注走二次确认后取关
    private func requestFollow(_ userId: String, isFollowed: Bool) {
        login.requireLogin {
            if isFollowed {
                pendingUnfollowUserId = userId
            } else {
                intent.onTapFollow(userId: userId)
            }
        }
    }

    // MARK: - 内容

    private func content(_ group: CommunityGroupViewState) -> some View {
        GeometryReader { proxy in
            let heroHeight = heroHeight(for: proxy.size.width)

            ZStack(alignment: .topLeading) {
                ScrollView {
                    VStack(spacing: 0) {
                        // 1. 群封面作为顶部背景图（全宽、无边框、无圆角，底部渐隐到页面底色）
                        heroImage(group, width: proxy.size.width, height: heroHeight)

                        VStack(alignment: .leading, spacing: AppTheme.layout.sectionSpacing) {
                            // 2. 群名 + 标签 + 成员数 + 简介（不套卡片，直接贴页面背景）
                            header(group)

                            // 3. 群内社区信息流（与探索页社区流同版式）
                            postsSection(group)
                        }
                        .padding(.horizontal, AppTheme.layout.margin)
                        .padding(.top, 14)
                        .padding(.bottom, 32)
                    }
                }
                .scrollIndicators(.hidden)
                .ignoresSafeArea(edges: .top)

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

    /// 群封面：头像铺满作为背景（放大裁切 + 模糊，避免圆形头像被拉伸变形）
    /// 并叠加头像本体；底部渐隐到页面底色，保证下方群名与简介衔接自然。
    private func heroImage(_ group: CommunityGroupViewState,
                           width: CGFloat,
                           height: CGFloat) -> some View {
        ZStack(alignment: .bottom) {
            AppTheme.colors.surface2

            if let url = group.avatarURL {
                KFImage(url)
                    .resizable()
                    .aspectRatio(contentMode: .fill)
                    .frame(width: width * 5 / 4, height: height * 5 / 4)
                    .blur(radius: 26)
                    .frame(width: width, height: height)
                    .clipped()
                    .overlay(AppTheme.colors.background.opacity(0.45))

                KFImage(url)
                    .resizable()
                    .scaledToFit()
                    .frame(width: min(width * 0.32, 132), height: min(width * 0.32, 132))
                    .clipShape(Circle())
                    .overlay(
                        Circle()
                            .strokeBorder(AppTheme.colors.border, lineWidth: 2)
                    )
                    .shadow(color: AppTheme.colors.shadow, radius: 12, y: 6)
                    // 头像居中叠在封面背景上（撑满容器后由 frame 居中）
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                    .accessibilityLabel(Text(group.name ?? NSLocalizedString("community_group_title", comment: "")))
            } else {
                AppIcon(systemName: "person.3.fill", size: 40, tint: AppTheme.colors.textTertiary)
            }

            // 底部渐隐到页面底色，保证下方文字与封面衔接自然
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

    // MARK: - 群信息

    private func header(_ group: CommunityGroupViewState) -> some View {
        VStack(alignment: .leading, spacing: 8) {
            if let name = group.name, !name.isEmpty {
                Text(name)
                    .font(AppTheme.fonts.bigTitle)
                    .foregroundColor(AppTheme.colors.textPrimary)
                    .fixedSize(horizontal: false, vertical: true)
            }

            HStack(spacing: 8) {
                if let vehicleSeriesName = group.vehicleSeriesName, !vehicleSeriesName.isEmpty {
                    tag(vehicleSeriesName)
                }
                if let groupType = group.groupType, !groupType.isEmpty {
                    tag(Self.groupTypeTitle(groupType))
                }
                HStack(spacing: 4) {
                    AppIcon(systemName: "person.2", size: 12, tint: AppTheme.colors.textTertiary)
                    Text(String(format: NSLocalizedString("community_member_count", comment: ""),
                                group.memberCount))
                        .font(AppTheme.fonts.subtext)
                        .foregroundColor(AppTheme.colors.textTertiary)
                        .monospacedDigit()
                        .lineLimit(1)
                }
                Spacer(minLength: 0)
            }

            if let description = group.description, !description.isEmpty {
                Text(description)
                    .font(AppTheme.fonts.body)
                    .foregroundColor(AppTheme.colors.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private func tag(_ text: String) -> some View {
        Text(text)
            .font(AppTheme.fonts.subtext)
            .foregroundColor(AppTheme.colors.brand)
            .lineLimit(1)
            .padding(.horizontal, 8)
            .padding(.vertical, 3)
            .background(AppTheme.colors.brand.opacity(0.10))
            .clipShape(RoundedRectangle(cornerRadius: AppTheme.layout.radiusHard, style: .continuous))
    }

    @ViewBuilder
    private func postsSection(_ group: CommunityGroupViewState) -> some View {
        VStack(alignment: .leading, spacing: AppTheme.layout.spacing) {
            Text(L10n.community_group_posts)
                .font(AppTheme.fonts.title1)
                .foregroundColor(AppTheme.colors.textPrimary)

            if let posts = state.posts {
                if posts.items.isEmpty {
                    CommunityPage.CommunityEmptyHint(message: L10n.community_empty_group_posts)
                } else {
                    LazyVStack(spacing: 10) {
                        ForEach(posts.items) { item in
                            CommunityPostCard(item: item,
                                              action: { _ in intent.onTapPost(postId: item.postId) },
                                              onTapAuthor: { intent.onTapUser($0) },
                                              onTapFollow: { userId, followed in requestFollow(userId, isFollowed: followed) },
                                              isFollowBusy: state.followingUserIds.contains(item.userId ?? ""),
                                              onTapTopic: { intent.onTapTopic(topicId: $0, name: $1) })
                        }
                    }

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
                        }
                    }
                }
            } else {
                ProgressView()
                    .progressViewStyle(.circular)
                    .tint(AppTheme.colors.brand)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 20)
            }
        }
    }

    private func error(_ failure: CommunityFailure) -> some View {
        VStack(spacing: 0) {
            TopBackTitleBar(titleLocal: L10n.community_group_title)
            ExploreStatusView(icon: "person.3",
                              message: failure.localizedKey,
                              actionTitle: L10n.community_retry,
                              iconColor: AppTheme.colors.warning,
                              action: { intent.retry() })
        }
        .appScreenBackground()
    }

    /// 群类型展示词表：未识别值展示原值（不猜测、不翻译）
    static func groupTypeTitle(_ raw: String) -> String {
        switch raw.uppercased() {
        case "CAR_FRIEND":
            return NSLocalizedString("community_group_type_car_friend", comment: "")
        case "INTEREST":
            return NSLocalizedString("community_group_type_interest", comment: "")
        default:
            return raw
        }
    }
}
