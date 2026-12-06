//
//  MyPointsView.swift
//  iov
//
//  Created by hwyz_leo on 2024/9/1.
//  Updated by CR IOS-APP-DSN-CR-024 on 2026/12/06.
//

import SwiftUI

/// 我的积分（IOS-APP-DSN-CR-024 §D-024-3）。
///
/// 数据全部来自 MKT-POINTS `/api/mobile/points/v1/accounts/my`：
/// 余额 / 累计获取 / 累计消耗 / 账户状态；不展示本地任务区块，不伪造余额。
struct MyPointsView: View {

    @StateObject var container: MviContainer<MyPointsIntentProtocol, MyPointsModelStateProtocol>
    private var intent: MyPointsIntentProtocol { container.intent }
    private var state: MyPointsModelStateProtocol { container.model }
    @EnvironmentObject var appGlobalState: AppGlobalState

    var body: some View {
        VStack(spacing: 0) {
            TopBackTitleBar(titleLocal: "my_points")
            content
        }
        .background(AppTheme.colors.background)
        .navigationBarHidden(true)
        .onAppear {
            appGlobalState.currentView = "MyPoints"
            intent.viewOnAppear()
        }
        .modifier(MyPointsRouter(subjects: state.routerSubject, intent: intent))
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
            accountContent
        }
    }

    private var accountContent: some View {
        ScrollView {
            VStack(spacing: AppTheme.layout.sectionSpacing) {
                balanceCard
                if state.account == nil {
                    MyPointsView.EmptyHint()
                }
            }
            .padding(.horizontal, AppTheme.layout.margin)
            .padding(.top, 20)
        }
        .refreshable { intent.onRefresh() }
    }

    // MARK: - 余额卡

    private var balanceCard: some View {
        VStack(spacing: 20) {
            VStack(spacing: 8) {
                Text(LocalizedStringKey("points_available"))
                    .font(AppTheme.fonts.subtext)
                    .foregroundColor(AppTheme.colors.textSecondary)

                Text(PointsPresenter.numberText(state.account?.balance ?? 0))
                    .font(.system(size: 42, weight: .bold, design: .rounded))
                    .foregroundColor(AppTheme.colors.brand)
                    .lineLimit(1)
                    .minimumScaleFactor(0.6)

                if let statusKey = PointsPresenter.statusKey(state.account?.status ?? "") {
                    MyPointsView.StatusBadge(titleKey: statusKey)
                }
            }
            .frame(maxWidth: .infinity)

            HStack(spacing: 0) {
                MyPointsView.Metric(titleKey: "points_total_earned",
                                    value: PointsPresenter.numberText(state.account?.totalEarned ?? 0))
                Rectangle()
                    .fill(AppTheme.colors.borderSubtle)
                    .frame(width: AppTheme.layout.borderWidth, height: 32)
                MyPointsView.Metric(titleKey: "points_total_consumed",
                                    value: PointsPresenter.numberText(state.account?.totalConsumed ?? 0))
            }

            if let updatedAt = state.account?.updatedAt {
                Text(String(format: NSLocalizedString("points_updated_at", comment: ""),
                            PointsPresenter.timeText(updatedAt)))
                    .font(.system(size: 11))
                    .foregroundColor(AppTheme.colors.textTertiary)
                    .frame(maxWidth: .infinity, alignment: .center)
            }

            Button(action: { intent.onOpenLedger() }) {
                Text(LocalizedStringKey("points_view_ledger"))
                    .font(AppTheme.fonts.body)
                    .foregroundColor(AppTheme.colors.brand)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 12)
                    .background(AppTheme.colors.surface2)
                    .cornerRadius(AppTheme.layout.radiusCard)
                    .overlay(
                        RoundedRectangle(cornerRadius: AppTheme.layout.radiusCard)
                            .stroke(AppTheme.colors.border, lineWidth: AppTheme.layout.borderWidth)
                    )
            }
            .buttonStyle(.plain)
        }
        .appCardStyle()
    }
}

#if DEBUG
struct MyPointsView_Previews: PreviewProvider {
    @StateObject static var appGlobalState = AppGlobalState.shared
    static var previews: some View {
        MyPointsView(container: MyPointsView.buildContainer())
            .environmentObject(appGlobalState)
    }
}
#endif
