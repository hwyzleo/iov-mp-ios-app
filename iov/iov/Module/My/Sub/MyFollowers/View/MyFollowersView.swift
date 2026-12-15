//
//  MyFollowersView.swift
//  iov
//
//  Created by CR IOS-APP-DSN-CR-034 on 2026/12/12.
//

import SwiftUI

/// 「我的粉丝」（IOS-APP-DSN-CR-034）。
///
/// 数据只来自 MKT-COMM `/api/mobile/comm/v1/user/{userId}/followers`：
/// 分页列表 + 行内「回关 / 已关注」（取关二次确认，行保留并回退为「回关」）+ 点击行进入他人主页。
/// 页面不直连网络、不比较业务码、不展示原始错误码。
struct MyFollowersView: View {

    @StateObject var container: MviContainer<MyFollowersIntentProtocol, MyFollowersModelStateProtocol>
    private var intent: MyFollowersIntentProtocol { container.intent }
    private var state: MyFollowersModelStateProtocol { container.model }

    /// 取关二次确认目标
    @State private var pendingUnfollow: CommunityUserRefViewState?

    var body: some View {
        VStack(spacing: 0) {
            TopBackTitleBar(titleLocal: L10n.my_followers_title)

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
        .alert(item: $pendingUnfollow) { item in
            Alert(title: Text(L10n.community_user_unfollow_confirm),
                  primaryButton: .destructive(Text(L10n.community_user_unfollow)) {
                      intent.onTapUnfollow(item.userId)
                  },
                  secondaryButton: .cancel(Text(L10n.cancel)))
        }
        .modifier(MyFollowersRouter(subjects: state.routerSubject, intent: intent))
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
            ExploreStatusView(icon: "person.2",
                              message: failure.localizedKey,
                              actionTitle: L10n.community_retry,
                              iconColor: AppTheme.colors.warning,
                              action: { intent.retry() })
        case .content:
            listContent
        }
    }

    @ViewBuilder
    private var listContent: some View {
        if state.items.isEmpty {
            VStack(spacing: 12) {
                AppIcon(systemName: "person.2")
                    .font(.system(size: 34))
                    .foregroundColor(AppTheme.colors.textTertiary)
                Text(L10n.my_follow_list_empty)
                    .font(AppTheme.fonts.body)
                    .foregroundColor(AppTheme.colors.textSecondary)
            }
            .frame(maxWidth: .infinity)
            .padding(.top, 96)
        } else {
            ScrollView {
                LazyVStack(spacing: 10) {
                    ForEach(state.items) { item in
                        CommunityUserRow(item: item,
                                         buttonTitle: item.followed
                                            ? L10n.community_user_following
                                            : L10n.my_follow_list_follow_back,
                                         isPrimaryButton: !item.followed,
                                         isBusy: state.operatingUserId == item.userId,
                                         action: { intent.onTapUser(item.userId) },
                                         onTapButton: {
                                             if item.followed {
                                                 pendingUnfollow = item
                                             } else {
                                                 intent.onTapFollow(item.userId)
                                             }
                                         })
                            .onAppear {
                                guard state.hasMore,
                                      !state.isLoadingMore,
                                      item.userId == state.items.last?.userId else { return }
                                intent.onLoadMore()
                            }
                    }
                    if state.hasMore || state.isLoadingMore {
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
                .padding(.horizontal, AppTheme.layout.margin)
                .padding(.vertical, 12)
            }
        }
    }
}

#if DEBUG
struct MyFollowersView_Previews: PreviewProvider {
    static var previews: some View {
        MyFollowersView.build()
    }
}
#endif
