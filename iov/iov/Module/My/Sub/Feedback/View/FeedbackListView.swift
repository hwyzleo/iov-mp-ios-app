//
//  FeedbackListView.swift
//  iov
//
//  Created by CR IOS-APP-DSN-CR-046 on 2026/12/29.
//

import SwiftUI

/// 我的反馈列表（IOS-APP-DSN-CR-046 §1/§3）。
///
/// 分页（page 0 基）、倒序以服务端为准，不本地重排；按 feedbackNo 去重；
/// 支持首屏加载 / 空态 / 错误重试 / 下拉刷新 / 加载更多。
struct FeedbackListView: View {

    @StateObject var container: MviContainer<FeedbackListIntentProtocol, FeedbackListModelStateProtocol>
    private var intent: FeedbackListIntentProtocol { container.intent }
    private var state: FeedbackListModelStateProtocol { container.model }

    var body: some View {
        VStack(spacing: 0) {
            TopBackTitleBar(titleLocal: L10n.feedback_my_list, action: { intent.close() })

            if let banner = state.bannerError {
                FeedbackMessageBanner(text: banner.localizedMessage) { intent.onDismissBanner() }
                    .padding(.horizontal, AppTheme.layout.margin)
                    .padding(.top, 8)
            }

            content
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .background(AppTheme.colors.background)
        .navigationBarHidden(true)
        .onAppear { intent.viewOnAppear() }
        .onReceive(AppGlobalState.shared.$isLogin.dropFirst()) { _ in
            intent.onContextChanged()
        }
    }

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
                              message: LocalizedStringKey(failure.messageKey),
                              actionTitle: L10n.feedback_retry,
                              iconColor: AppTheme.colors.warning,
                              action: { intent.onRetry() })
        case .empty:
            ScrollView {
                ExploreStatusView(icon: "tray",
                                  message: L10n.feedback_list_empty,
                                  actionTitle: L10n.feedback_retry,
                                  iconColor: AppTheme.colors.textTertiary,
                                  fillsHeight: false,
                                  action: { intent.onRefresh() })
                    .padding(.top, 60)
            }
            .refreshable { intent.onRefresh() }
        case .content:
            listContent
        }
    }

    private var listContent: some View {
        ScrollView {
            LazyVStack(spacing: 10) {
                ForEach(state.items, id: \.feedbackNo) { item in
                    Button(action: { intent.onTapItem(item.feedbackNo) }) {
                        FeedbackListRow(item: item)
                    }
                    .buttonStyle(AppCardButtonStyle())
                    .onAppear {
                        guard state.hasMore,
                              !state.isLoadingMore,
                              item.feedbackNo == state.items.last?.feedbackNo else { return }
                        intent.onLoadMore()
                    }
                }
                if state.hasMore || state.isLoadingMore {
                    FeedbackLoadMoreFooter(isLoading: state.isLoadingMore)
                }
            }
            .padding(.horizontal, AppTheme.layout.margin)
            .padding(.vertical, 12)
        }
        .refreshable { intent.onRefresh() }
    }
}

// MARK: - 行

struct FeedbackListRow: View {
    let item: FeedbackListItemDTO

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                FeedbackStatusBadge(status: item.status)
                Spacer(minLength: 0)
                Text(item.feedbackNo)
                    .font(.system(size: 11))
                    .foregroundColor(AppTheme.colors.textTertiary)
                    .lineLimit(1)
            }
            Text(LocalizedStringKey(FeedbackViewStateMapper.typeTitleKey(item.type)))
                .font(AppTheme.fonts.body.weight(.semibold))
                .foregroundColor(AppTheme.colors.textPrimary)
            Text(FeedbackViewStateMapper.summary(for: item))
                .font(AppTheme.fonts.subtext)
                .foregroundColor(AppTheme.colors.textSecondary)
                .lineLimit(2)
            if let time = FeedbackViewStateMapper.timeText(item.createdAt) {
                Text(time)
                    .font(.system(size: 11))
                    .foregroundColor(AppTheme.colors.textTertiary)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .appCardStyle()
        .contentShape(RoundedRectangle(cornerRadius: AppTheme.layout.radiusCard, style: .continuous))
    }
}

#if DEBUG
struct FeedbackListView_Previews: PreviewProvider {
    static var previews: some View {
        FeedbackListView.build()
    }
}
#endif
