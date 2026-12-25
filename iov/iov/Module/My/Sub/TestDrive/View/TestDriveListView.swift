//
//  TestDriveListView.swift
//  iov
//
//  Created by CR IOS-APP-DSN-CR-043 on 2026/12/24.
//

import SwiftUI

/// 我的预约列表（IOS-APP-DSN-CR-043 §51.4）。
///
/// 数据只来自 MKT-CRM `/api/mobile/crm/v1/test-drive/appointments`：
/// 分页、状态标签、改期两条关系（旧单「已改期」→ 跳新单）；
/// 空态 / 首屏错误可重试，不本地伪造预约单。
struct TestDriveListView: View {

    @StateObject var container: MviContainer<TestDriveListIntentProtocol, TestDriveListModelStateProtocol>
    private var intent: TestDriveListIntentProtocol { container.intent }
    private var state: TestDriveListModelStateProtocol { container.model }

    var body: some View {
        VStack(spacing: 0) {
            ZStack {
                TopBackTitleBar(titleLocal: "crm_list_title")
                HStack {
                    Spacer()
                    Button(action: { intent.onTapCreate() }) {
                        Text(LocalizedStringKey("crm_book_test_drive"))
                            .font(AppTheme.fonts.subtext.weight(.semibold))
                            .foregroundColor(AppTheme.colors.brand)
                    }
                    .buttonStyle(.plain)
                }
                .padding(.horizontal, AppTheme.layout.margin)
            }

            if let banner = state.bannerError {
                TestDriveErrorBanner(failure: banner) { intent.onDismissBanner() }
                    .padding(.top, 8)
            }

            content
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .background(AppTheme.colors.background)
        .navigationBarHidden(true)
        .onAppear { intent.viewOnAppear() }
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
                              actionTitle: LocalizedStringKey("crm_retry"),
                              iconColor: AppTheme.colors.warning,
                              action: { intent.onRetry() })
        case .content:
            listContent
        }
    }

    @ViewBuilder
    private var listContent: some View {
        if state.items.isEmpty {
            ScrollView {
                ExploreStatusView(icon: "calendar.badge.clock",
                                  message: LocalizedStringKey("crm_list_empty"),
                                  actionTitle: LocalizedStringKey("crm_book_test_drive"),
                                  iconColor: AppTheme.colors.textTertiary,
                                  fillsHeight: false,
                                  action: { intent.onTapCreate() })
                    .padding(.top, 60)
            }
            .refreshable { intent.onRefresh() }
        } else {
            ScrollView {
                LazyVStack(spacing: 10) {
                    ForEach(state.items, id: \.appointmentNo) { item in
                        TestDriveListRow(item: item,
                                         isRescheduledOld: CrmPresenter.isRescheduledOld(item, in: state.items),
                                         rescheduledNewNo: CrmPresenter.rescheduledTargetNo(for: item.appointmentNo,
                                                                                            in: state.items))
                            .onTapGesture { intent.onTapAppointment(item.appointmentNo) }
                            .onAppear {
                                guard state.hasMore,
                                      !state.isLoadingMore,
                                      item.appointmentNo == state.items.last?.appointmentNo else { return }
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

// MARK: - 行

extension TestDriveListView {

    struct TestDriveListRow: View {
        let item: CrmTestDriveAppointmentDTO
        let isRescheduledOld: Bool
        let rescheduledNewNo: String?

        var body: some View {
            VStack(alignment: .leading, spacing: 10) {
                HStack(spacing: 8) {
                    if isRescheduledOld {
                        TestDriveStatusBadge(textKey: CrmPresenter.rescheduledTitleKey, tone: .warning)
                    } else {
                        TestDriveStatusBadge(textKey: CrmPresenter.statusTitleKey(item.status),
                                             tone: CrmPresenter.statusTone(item.status))
                    }
                    Spacer(minLength: 0)
                    Text(item.appointmentNo)
                        .font(.system(size: 11))
                        .foregroundColor(AppTheme.colors.textTertiary)
                        .lineLimit(1)
                }

                HStack(alignment: .top, spacing: 12) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(CrmPresenter.seriesDisplayName(item))
                            .font(AppTheme.fonts.body.weight(.semibold))
                            .foregroundColor(AppTheme.colors.textPrimary)
                            .lineLimit(1)
                        Text(CrmPresenter.dealershipDisplayName(item))
                            .font(AppTheme.fonts.subtext)
                            .foregroundColor(AppTheme.colors.textSecondary)
                            .lineLimit(1)
                    }
                    Spacer(minLength: 0)
                    VStack(alignment: .trailing, spacing: 4) {
                        Text(CrmPresenter.dateDisplayText(item.testDriveDate))
                            .font(AppTheme.fonts.subtext)
                            .foregroundColor(AppTheme.colors.textPrimary)
                        Text(CrmPresenter.slotDisplayText(item))
                            .font(AppTheme.fonts.subtext)
                            .foregroundColor(AppTheme.colors.textSecondary)
                    }
                }

                if let newNo = rescheduledNewNo, isRescheduledOld {
                    HStack(spacing: 4) {
                        Text(LocalizedStringKey("crm_list_rescheduled_to"))
                            .font(.system(size: 11))
                            .foregroundColor(AppTheme.colors.textTertiary)
                        Text(newNo)
                            .font(.system(size: 11, weight: .medium))
                            .foregroundColor(AppTheme.colors.brand)
                    }
                } else if let originNo = item.originNo {
                    HStack(spacing: 4) {
                        Text(LocalizedStringKey("crm_list_rescheduled_from"))
                            .font(.system(size: 11))
                            .foregroundColor(AppTheme.colors.textTertiary)
                        Text(originNo)
                            .font(.system(size: 11, weight: .medium))
                            .foregroundColor(AppTheme.colors.textSecondary)
                    }
                }
            }
            .appCardStyle()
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
                    Text(LocalizedStringKey("crm_load_more"))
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
struct TestDriveListView_Previews: PreviewProvider {
    static var previews: some View {
        TestDriveListView.build()
    }
}
#endif
