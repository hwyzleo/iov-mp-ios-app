//
//  MyPointsLedgerView.swift
//  iov
//
//  Created by CR IOS-APP-DSN-CR-024 on 2026/12/06.
//

import SwiftUI

/// 积分明细（IOS-APP-DSN-CR-024 §D-024-4）。
///
/// 数据全部来自 MKT-POINTS `/api/mobile/points/v1/accounts/my/ledgers`：
/// 方向筛选 + 0 基分页 + 加载更多；不本地伪造流水、不展示原始错误码。
struct MyPointsLedgerView: View {

    @StateObject var container: MviContainer<MyPointsLedgerIntentProtocol, MyPointsLedgerModelStateProtocol>
    private var intent: MyPointsLedgerIntentProtocol { container.intent }
    private var state: MyPointsLedgerModelStateProtocol { container.model }

    var body: some View {
        VStack(spacing: 0) {
            TopBackTitleBar(titleLocal: "points_ledger_title")
            filterBar
            if let banner = state.bannerError {
                ErrorBanner(failure: banner) { intent.onDismissBanner() }
                    .padding(.top, 8)
            }
            content
        }
        .background(AppTheme.colors.background)
        .navigationBarHidden(true)
        .onAppear { intent.viewOnAppear() }
        .modifier(MyPointsLedgerRouter(subjects: state.routerSubject, intent: intent))
    }

    // MARK: - 方向筛选

    private var filterBar: some View {
        HStack {
            Menu {
                ForEach(state.filters) { option in
                    Button(action: { intent.onSelectDirection(option.direction) }) {
                        if state.selectedDirection == option.direction {
                            Label(LocalizedStringKey(option.titleKey), systemImage: "checkmark")
                        } else {
                            Text(LocalizedStringKey(option.titleKey))
                        }
                    }
                }
            } label: {
                HStack(spacing: 6) {
                    Text(LocalizedStringKey(PointsPresenter.filterTitleKey(state.selectedDirection)))
                        .font(AppTheme.fonts.body)
                        .foregroundColor(AppTheme.colors.textPrimary)
                    AppIcon(systemName: "chevron.down")
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundColor(AppTheme.colors.textTertiary)
                }
                .padding(.horizontal, 12)
                .padding(.vertical, 7)
                .background(AppTheme.colors.surface1)
                .cornerRadius(AppTheme.layout.radiusBadge)
                .overlay(
                    RoundedRectangle(cornerRadius: AppTheme.layout.radiusBadge)
                        .stroke(AppTheme.colors.border, lineWidth: AppTheme.layout.borderWidth)
                )
            }
            Spacer()
        }
        .padding(.horizontal, AppTheme.layout.margin)
        .padding(.vertical, 8)
    }

    // MARK: - 内容

    @ViewBuilder
    private var content: some View {
        switch state.contentState {
        case .loading:
            Spacer()
            MyPointsView.LoadingView()
            Spacer()
        case let .error(failure):
            Spacer()
            MyPointsView.ErrorState(failure: failure) { intent.onRetry() }
            Spacer()
        case .content:
            ledgerContent
        }
    }

    @ViewBuilder
    private var ledgerContent: some View {
        if state.items.isEmpty {
            ScrollView {
                EmptyState()
            }
            .refreshable { intent.onRefresh() }
        } else {
            ScrollView {
                LazyVStack(spacing: 10) {
                    ForEach(state.items, id: \.ledgerId) { item in
                        Row(item: item)
                            .onAppear {
                                // 最后一条出现时按 page 递增追加（去重与防重复由 Intent 保证）
                                guard state.hasMore,
                                      !state.isLoadingMore,
                                      item.ledgerId == state.items.last?.ledgerId else { return }
                                intent.onLoadMore()
                            }
                    }
                    if state.hasMore || state.isLoadingMore {
                        LoadMoreFooter(isLoading: state.isLoadingMore)
                    }
                }
                .padding(.horizontal, AppTheme.layout.margin)
                .padding(.vertical, 8)
            }
            .refreshable { intent.onRefresh() }
        }
    }
}

// MARK: - 组件

extension MyPointsLedgerView {

    /// 流水行：方向 + 时间 + 备注/场景 + 带符号金额 + 变动后余额
    struct Row: View {
        let item: PointsLedgerBean

        var body: some View {
            HStack(alignment: .top, spacing: 12) {
                VStack(alignment: .leading, spacing: 6) {
                    HStack(spacing: 8) {
                        if let directionKey = PointsPresenter.directionTitleKey(raw: item.direction) {
                            Text(LocalizedStringKey(directionKey))
                                .font(.system(size: 11, weight: .medium))
                                .foregroundColor(AppTheme.colors.brand)
                                .padding(.horizontal, 8)
                                .padding(.vertical, 2)
                                .background(AppTheme.colors.fillEmphasis)
                                .cornerRadius(AppTheme.layout.radiusBadge)
                        }
                        Text(PointsPresenter.timeText(item.occurredAt))
                            .font(.system(size: 11))
                            .foregroundColor(AppTheme.colors.textTertiary)
                    }

                    if let remark = item.remark, !remark.isEmpty {
                        Text(remark)
                            .font(AppTheme.fonts.subtext)
                            .foregroundColor(AppTheme.colors.textSecondary)
                            .lineLimit(2)
                            .multilineTextAlignment(.leading)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    } else if let sceneKey = PointsPresenter.sceneKey(sourceType: item.sourceType,
                                                                     consumeType: item.consumeType) {
                        Text(LocalizedStringKey(sceneKey))
                            .font(AppTheme.fonts.subtext)
                            .foregroundColor(AppTheme.colors.textSecondary)
                            .lineLimit(2)
                            .multilineTextAlignment(.leading)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                }

                Spacer(minLength: 0)

                VStack(alignment: .trailing, spacing: 6) {
                    Text(PointsPresenter.amountText(item))
                        .font(.system(size: 17, weight: .semibold))
                        .foregroundColor(amountColor)
                    Text(String(format: NSLocalizedString("points_ledger_balance_after", comment: ""),
                                PointsPresenter.numberText(item.balanceAfter)))
                        .font(.system(size: 11))
                        .foregroundColor(AppTheme.colors.textTertiary)
                }
            }
            .padding(AppTheme.layout.cardPadding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(AppTheme.colors.surface1)
            .cornerRadius(AppTheme.layout.radiusCard)
        }

        private var amountColor: Color {
            guard let direction = item.directionValue else { return AppTheme.colors.textSecondary }
            return direction.isIncoming ? AppTheme.colors.electric : AppTheme.colors.textPrimary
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
                    Text(LocalizedStringKey("points_load_more"))
                        .font(AppTheme.fonts.subtext)
                        .foregroundColor(AppTheme.colors.textTertiary)
                }
                Spacer()
            }
            .padding(.vertical, 12)
        }
    }

    struct EmptyState: View {
        var body: some View {
            VStack(spacing: 12) {
                AppIcon(systemName: "list.bullet.rectangle")
                    .font(.system(size: 34))
                    .foregroundColor(AppTheme.colors.textTertiary)
                Text(LocalizedStringKey("points_empty"))
                    .font(AppTheme.fonts.body)
                    .foregroundColor(AppTheme.colors.textSecondary)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 48)
        }
    }

    struct ErrorBanner: View {
        let failure: PointsError
        var dismiss: () -> Void

        var body: some View {
            HStack(spacing: 8) {
                AppIcon(systemName: "exclamationmark.circle")
                    .foregroundColor(AppTheme.colors.brand)
                Text(LocalizedStringKey(failure.messageKey))
                    .font(AppTheme.fonts.subtext)
                    .foregroundColor(AppTheme.colors.textSecondary)
                    .lineLimit(2)
                Spacer(minLength: 0)
                Button(action: dismiss) {
                    AppIcon(systemName: "xmark")
                        .font(.system(size: 11, weight: .bold))
                        .foregroundColor(AppTheme.colors.textTertiary)
                }
                .buttonStyle(.plain)
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 8)
            .background(AppTheme.colors.surface1)
            .cornerRadius(AppTheme.layout.radiusBadge)
            .padding(.horizontal, AppTheme.layout.margin)
        }
    }
}

#if DEBUG
struct MyPointsLedgerView_Previews: PreviewProvider {
    static var previews: some View {
        MyPointsLedgerView.build()
    }
}
#endif
