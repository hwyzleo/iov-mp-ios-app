//
//  MyPostsView.swift
//  iov
//
//  Created by CR IOS-APP-DSN-CR-033 on 2026/12/11.
//

import SwiftUI
import Kingfisher

/// 「我发布的帖子」（IOS-APP-DSN-CR-033）。
///
/// 数据只来自 MKT-COMM `/api/mobile/comm/v1/user/{userId}/posts`：
/// 只读分页列表 + 空态 / 首屏错误态，点击行复用社区帖子详情；
/// 不本地伪造帖子、不展示原始错误码。
struct MyPostsView: View {

    @StateObject var container: MviContainer<MyPostsIntentProtocol, MyPostsModelStateProtocol>
    private var intent: MyPostsIntentProtocol { container.intent }
    private var state: MyPostsModelStateProtocol { container.model }

    var body: some View {
        VStack(spacing: 0) {
            TopBackTitleBar(titleLocal: L10n.my_posts_title)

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
        .modifier(MyPostsRouter(subjects: state.routerSubject, intent: intent))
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
            ExploreStatusView(icon: "exclamationmark.triangle",
                              message: failure.localizedKey,
                              actionTitle: L10n.community_retry,
                              iconColor: AppTheme.colors.warning,
                              action: { intent.onRetry() })
        case .content:
            postsContent
        }
    }

    @ViewBuilder
    private var postsContent: some View {
        if state.items.isEmpty {
            ScrollView {
                EmptyState()
                    .padding(.top, 96)
            }
            .refreshable { intent.onRefresh() }
        } else {
            ScrollView {
                LazyVStack(spacing: 10) {
                    ForEach(state.items) { item in
                        CommunityPostSummaryRow(item: item) { intent.onTapPost(item.postId) }
                            .onAppear {
                                // 末条出现时按 page 递增追加（去重与防重复由 Intent 保证）
                                guard state.hasMore,
                                      !state.isLoadingMore,
                                      item.postId == state.items.last?.postId else { return }
                                intent.onLoadMore()
                            }
                    }
                    if state.hasMore || state.isLoadingMore {
                        LoadMoreFooter(isLoading: state.isLoadingMore)
                    }
                }
                .padding(.horizontal, AppTheme.layout.margin)
                .padding(.vertical, 12)
            }
            .refreshable { intent.onRefresh() }
        }
    }
}

// MARK: - 组件

extension MyPostsView {

    struct EmptyState: View {
        var body: some View {
            VStack(spacing: 12) {
                AppIcon(systemName: "square.and.pencil")
                    .font(.system(size: 34))
                    .foregroundColor(AppTheme.colors.textTertiary)
                Text(L10n.my_posts_empty)
                    .font(AppTheme.fonts.body)
                    .foregroundColor(AppTheme.colors.textSecondary)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 48)
        }
    }

    struct LoadMoreFooter: View {
        let isLoading: Bool

        var body: some View {
            HStack {
                Spacer()
                if isLoading {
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

#if DEBUG
struct MyPostsView_Previews: PreviewProvider {
    static var previews: some View {
        MyPostsView.build()
    }
}
#endif
