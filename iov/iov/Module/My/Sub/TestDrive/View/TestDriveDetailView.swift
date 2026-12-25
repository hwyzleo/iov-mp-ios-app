//
//  TestDriveDetailView.swift
//  iov
//
//  Created by CR IOS-APP-DSN-CR-043 on 2026/12/24.
//

import SwiftUI

/// 预约详情（IOS-APP-DSN-CR-043 §51.4）。
///
/// 展示名称回显、状态、试驾日期/时段、门店/车系、备注；
/// 取消需二次确认，成功后用服务端返回视图刷新；改期复用表单。
struct TestDriveDetailView: View {

    @StateObject var container: MviContainer<TestDriveDetailIntentProtocol, TestDriveDetailModelStateProtocol>
    private var intent: TestDriveDetailIntentProtocol { container.intent }
    private var state: TestDriveDetailModelStateProtocol { container.model }

    @State private var showsCancelConfirm = false

    var body: some View {
        VStack(spacing: 0) {
            TopBackTitleBar(titleLocal: "crm_detail_title")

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
        .alert(isPresented: $showsCancelConfirm) {
            Alert(title: Text(LocalizedStringKey("crm_cancel_confirm_title")),
                  message: Text(LocalizedStringKey("crm_cancel_confirm_message")),
                  primaryButton: .destructive(Text(LocalizedStringKey("crm_cancel_confirm_ok"))) {
                      intent.onConfirmCancel()
                  },
                  secondaryButton: .cancel(Text(LocalizedStringKey("crm_cancel_confirm_dismiss"))))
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
                              actionTitle: LocalizedStringKey("crm_retry"),
                              iconColor: AppTheme.colors.warning,
                              action: { intent.onRetry() })
        case .content:
            if let appointment = state.appointment {
                detailContent(appointment)
            } else {
                ExploreStatusView(icon: "exclamationmark.triangle",
                                  message: LocalizedStringKey("crm_error_invalid_response"),
                                  actionTitle: LocalizedStringKey("crm_retry"),
                                  iconColor: AppTheme.colors.warning,
                                  action: { intent.onRetry() })
            }
        }
    }

    private func detailContent(_ appointment: CrmTestDriveAppointmentDTO) -> some View {
        VStack(spacing: 0) {
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    headerCard(appointment)
                    infoCard(appointment)
                    if appointment.status.allowsSelfService {
                        actionBar(appointment)
                    }
                }
                .padding(.horizontal, AppTheme.layout.margin)
                .padding(.top, 12)
                .padding(.bottom, 24)
            }
            .refreshable { intent.onRefresh() }
        }
    }

    private func headerCard(_ appointment: CrmTestDriveAppointmentDTO) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 8) {
                TestDriveStatusBadge(textKey: CrmPresenter.statusTitleKey(appointment.status),
                                     tone: CrmPresenter.statusTone(appointment.status))
                Spacer(minLength: 0)
                Text(appointment.appointmentNo)
                    .font(.system(size: 11))
                    .foregroundColor(AppTheme.colors.textTertiary)
                    .lineLimit(1)
            }
            Text(CrmPresenter.seriesDisplayName(appointment))
                .font(AppTheme.fonts.title1)
                .foregroundColor(AppTheme.colors.textPrimary)
            Text(CrmPresenter.dealershipDisplayName(appointment))
                .font(AppTheme.fonts.subtext)
                .foregroundColor(AppTheme.colors.textSecondary)
            if let originNo = appointment.originNo {
                HStack(spacing: 4) {
                    Text(LocalizedStringKey("crm_detail_rescheduled_from"))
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

    private func infoCard(_ appointment: CrmTestDriveAppointmentDTO) -> some View {
        VStack(alignment: .leading, spacing: 12) {
            TestDriveFieldRow(titleKey: "crm_field_date",
                              value: CrmPresenter.dateDisplayText(appointment.testDriveDate))
            Divider().background(AppTheme.colors.borderSubtle)
            TestDriveFieldRow(titleKey: "crm_field_slot",
                              value: CrmPresenter.slotDisplayText(appointment))
            Divider().background(AppTheme.colors.borderSubtle)
            TestDriveFieldRow(titleKey: "crm_field_dealership",
                              value: CrmPresenter.dealershipDisplayName(appointment))
            Divider().background(AppTheme.colors.borderSubtle)
            TestDriveFieldRow(titleKey: "crm_field_series",
                              value: CrmPresenter.seriesDisplayName(appointment))
            Divider().background(AppTheme.colors.borderSubtle)
            TestDriveFieldRow(titleKey: "crm_field_user_name", value: appointment.userName)
            Divider().background(AppTheme.colors.borderSubtle)
            TestDriveFieldRow(titleKey: "crm_field_phone", value: appointment.phone)
            if let hasLicense = appointment.hasLicense {
                Divider().background(AppTheme.colors.borderSubtle)
                TestDriveFieldRow(titleKey: "crm_field_has_license",
                                  value: NSLocalizedString(hasLicense ? "crm_has_license_yes" : "crm_has_license_no",
                                                           comment: ""))
            }
            if let remark = appointment.remark, !remark.isEmpty {
                Divider().background(AppTheme.colors.borderSubtle)
                TestDriveFieldRow(titleKey: "crm_field_remark", value: remark)
            }
            if let cancelReason = appointment.cancelReason, !cancelReason.isEmpty {
                Divider().background(AppTheme.colors.borderSubtle)
                TestDriveFieldRow(titleKey: "crm_field_cancel_reason",
                                  value: cancelReason,
                                  valueColor: AppTheme.colors.warning)
            }
            if let created = CrmPresenter.timeText(appointment.createdAt) {
                Divider().background(AppTheme.colors.borderSubtle)
                TestDriveFieldRow(titleKey: "crm_field_created_at", value: created)
            }
        }
        .appCardStyle()
    }

    private func actionBar(_ appointment: CrmTestDriveAppointmentDTO) -> some View {
        VStack(spacing: 10) {
            TestDrivePrimaryButton(titleKey: "crm_action_reschedule",
                                   isEnabled: !state.isCancelling) {
                intent.onTapReschedule()
            }
            Button(action: { showsCancelConfirm = true }) {
                HStack(spacing: 6) {
                    if state.isCancelling {
                        ProgressView().tint(AppTheme.colors.danger).scaleEffect(0.85)
                    }
                    Text(LocalizedStringKey("crm_action_cancel"))
                        .font(AppTheme.fonts.body.weight(.semibold))
                        .foregroundColor(AppTheme.colors.danger)
                }
                .frame(maxWidth: .infinity)
                .frame(minHeight: AppTheme.layout.minTouchTarget)
                .background(AppTheme.colors.surface2)
                .clipShape(RoundedRectangle(cornerRadius: AppTheme.layout.radiusCard, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: AppTheme.layout.radiusCard, style: .continuous)
                        .strokeBorder(AppTheme.colors.border, lineWidth: AppTheme.layout.borderWidth)
                )
            }
            .buttonStyle(.plain)
            .disabled(state.isCancelling)
        }
    }
}

#if DEBUG
struct TestDriveDetailView_Previews: PreviewProvider {
    static var previews: some View {
        TestDriveDetailView.build(appointmentNo: "cta_1")
    }
}
#endif
