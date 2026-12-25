//
//  TestDriveFormView.swift
//  iov
//
//  Created by CR IOS-APP-DSN-CR-043 on 2026/12/24.
//

import SwiftUI

/// 预约试驾表单（创建 / 改期复用，IOS-APP-DSN-CR-043 §51.4）。
///
/// 级联：门店 + 日期 → 时段；剩余配额为 0 置灰标注「约满」禁选；
/// 改期预填原单，可换门店 / 车系 / 日期 / 时段，原单姓名手机只读。
struct TestDriveFormView: View {

    @StateObject var container: MviContainer<TestDriveFormIntentProtocol, TestDriveFormModelStateProtocol>
    private var intent: TestDriveFormIntentProtocol { container.intent }
    private var state: TestDriveFormModelStateProtocol { container.model }

    var body: some View {
        VStack(spacing: 0) {
            TopBackTitleBar(titleLocal: titleKey, action: { intent.close() })

            if let validation = state.validationError {
                HStack(spacing: 6) {
                    AppIcon(systemName: "exclamationmark.circle.fill")
                        .foregroundColor(AppTheme.colors.warning)
                    Text(LocalizedStringKey(validation.messageKey))
                        .font(AppTheme.fonts.subtext)
                        .foregroundColor(AppTheme.colors.warning)
                    Spacer(minLength: 0)
                }
                .padding(.horizontal, AppTheme.layout.margin)
                .padding(.top, 8)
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

    private var titleKey: LocalizedStringKey {
        state.mode.isReschedule ? "crm_form_title_reschedule" : "crm_form_title_create"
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
            formContent
        }
    }

    // MARK: - 表单内容

    @ViewBuilder
    private var formContent: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                selectionCard
                slotCard
                contactCard
            }
            .padding(.horizontal, AppTheme.layout.margin)
            .padding(.top, 12)
            .padding(.bottom, 24)
        }
        .scrollIndicators(.hidden)

        TestDrivePrimaryButton(titleKey: state.mode.isReschedule ? "crm_submit_reschedule" : "crm_submit_appointment",
                               isEnabled: !state.isSubmitting,
                               isLoading: state.isSubmitting) {
            intent.onSubmit()
        }
        .padding(.horizontal, AppTheme.layout.margin)
        .padding(.vertical, 12)
    }

    private var selectionCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            formRow(titleKey: "crm_field_dealership") {
                Menu {
                    if state.dealerships.isEmpty {
                        Text(LocalizedStringKey("crm_picker_no_options"))
                    } else {
                        ForEach(state.dealerships, id: \.code) { item in
                            Button(action: { intent.onSelectDealership(item.code) }) {
                                if state.selectedDealershipCode == item.code {
                                    Label(dealershipOptionTitle(item), systemImage: "checkmark")
                                } else {
                                    Text(dealershipOptionTitle(item))
                                }
                            }
                        }
                    }
                } label: {
                    pickerLabel(text: selectedDealershipText,
                                placeholderKey: "crm_field_dealership_placeholder",
                                hasValue: state.selectedDealershipCode != nil)
                }
            }

            Divider().background(AppTheme.colors.borderSubtle)

            formRow(titleKey: "crm_field_series") {
                Menu {
                    if state.series.isEmpty {
                        Text(LocalizedStringKey("crm_picker_no_options"))
                    } else {
                        ForEach(state.series, id: \.code) { item in
                            Button(action: { intent.onSelectSeries(item.code) }) {
                                if state.selectedSeriesCode == item.code {
                                    Label(item.name, systemImage: "checkmark")
                                } else {
                                    Text(item.name)
                                }
                            }
                        }
                    }
                } label: {
                    pickerLabel(text: selectedSeriesText,
                                placeholderKey: "crm_field_series_placeholder",
                                hasValue: state.selectedSeriesCode != nil)
                }
            }

            Divider().background(AppTheme.colors.borderSubtle)

            formRow(titleKey: "crm_field_date") {
                DatePicker("",
                           selection: dateBinding,
                           in: Calendar.current.startOfDay(for: Date())...,
                           displayedComponents: .date)
                    .labelsHidden()
                    .environment(\.locale, Locale(identifier: "zh_CN"))
                    .accentColor(AppTheme.colors.brand)
            }
        }
        .appCardStyle()
    }

    private var slotCard: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text(LocalizedStringKey("crm_field_slot"))
                    .font(AppTheme.fonts.subtext)
                    .foregroundColor(AppTheme.colors.textTertiary)
                Spacer()
            }
            switch state.slotState {
            case .idle:
                Text(LocalizedStringKey("crm_slot_select_hint"))
                    .font(AppTheme.fonts.subtext)
                    .foregroundColor(AppTheme.colors.textTertiary)
            case .loading:
                HStack {
                    ProgressView().tint(AppTheme.colors.brand)
                    Text(LocalizedStringKey("crm_slot_loading"))
                        .font(AppTheme.fonts.subtext)
                        .foregroundColor(AppTheme.colors.textSecondary)
                }
            case let .error(failure):
                VStack(alignment: .leading, spacing: 8) {
                    Text(failure.messageText)
                        .font(AppTheme.fonts.subtext)
                        .foregroundColor(AppTheme.colors.warning)
                    Button(action: { intent.onRetrySlots() }) {
                        Text(LocalizedStringKey("crm_retry"))
                    }
                    .buttonStyle(AppSecondaryButtonStyle())
                }
            case .content:
                if state.slots.isEmpty {
                    Text(LocalizedStringKey("crm_slot_empty"))
                        .font(AppTheme.fonts.subtext)
                        .foregroundColor(AppTheme.colors.textTertiary)
                } else {
                    VStack(spacing: 8) {
                        ForEach(state.slots, id: \.slotCode) { slot in
                            slotRow(slot)
                        }
                    }
                }
            }
        }
        .appCardStyle()
    }

    private func slotRow(_ slot: CrmTestDriveSlotDTO) -> some View {
        let selected = state.selectedSlotCode == slot.slotCode
        return Button(action: { intent.onSelectSlot(slot.slotCode) }) {
            HStack(spacing: 8) {
                Text(CrmPresenter.slotTitle(slot))
                    .font(AppTheme.fonts.subtext.weight(.semibold))
                    .foregroundColor(slot.isFull ? AppTheme.colors.textTertiary : AppTheme.colors.textPrimary)
                Spacer(minLength: 8)
                if slot.isFull {
                    Text(LocalizedStringKey("crm_slot_full"))
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundColor(AppTheme.colors.textTertiary)
                } else if let remaining = CrmPresenter.slotRemainingText(slot) {
                    Text(remaining)
                        .font(.system(size: 11))
                        .foregroundColor(AppTheme.colors.textSecondary)
                }
                if selected {
                    AppIcon(systemName: "checkmark.circle.fill")
                        .foregroundColor(AppTheme.colors.brand)
                }
            }
            .padding(.horizontal, 12)
            .padding(.vertical, 10)
            .background(selected ? AppTheme.colors.fillEmphasis : AppTheme.colors.surface2)
            .clipShape(RoundedRectangle(cornerRadius: AppTheme.layout.radiusBadge, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: AppTheme.layout.radiusBadge, style: .continuous)
                    .strokeBorder(selected ? AppTheme.colors.brand : AppTheme.colors.border,
                                  lineWidth: AppTheme.layout.borderWidth)
            )
            .opacity(slot.isFull ? 0.55 : 1)
        }
        .buttonStyle(.plain)
        .disabled(slot.isFull)
    }

    private var contactCard: some View {
        VStack(alignment: .leading, spacing: 12) {
            if state.mode.isReschedule {
                TestDriveFieldRow(titleKey: "crm_field_user_name", value: state.originalAppointment?.userName ?? state.userName)
                Divider().background(AppTheme.colors.borderSubtle)
                TestDriveFieldRow(titleKey: "crm_field_phone", value: state.originalAppointment?.phone ?? state.phone)
            } else {
                formRow(titleKey: "crm_field_user_name") {
                    TextField("", text: Binding(get: { state.userName },
                                                set: { intent.onUserNameChange($0) }))
                        .multilineTextAlignment(.trailing)
                        .font(AppTheme.fonts.subtext)
                        .foregroundColor(AppTheme.colors.textPrimary)
                        .textInputAutocapitalization(.never)
                        .autocorrectionDisabled()
                }
                Divider().background(AppTheme.colors.borderSubtle)
                formRow(titleKey: "crm_field_phone") {
                    TextField("", text: Binding(get: { state.phone },
                                                set: { intent.onPhoneChange($0) }))
                        .keyboardType(.numberPad)
                        .multilineTextAlignment(.trailing)
                        .font(AppTheme.fonts.subtext)
                        .foregroundColor(AppTheme.colors.textPrimary)
                        .textContentType(.telephoneNumber)
                }
            }

            Divider().background(AppTheme.colors.borderSubtle)

            formRow(titleKey: "crm_field_has_license") {
                if state.mode.isReschedule {
                    Text(hasLicenseText ?? "-")
                        .font(AppTheme.fonts.subtext)
                        .foregroundColor(AppTheme.colors.textPrimary)
                } else {
                    HStack(spacing: 8) {
                        licenseButton(titleKey: "crm_has_license_yes", value: true)
                        licenseButton(titleKey: "crm_has_license_no", value: false)
                    }
                }
            }

            Divider().background(AppTheme.colors.borderSubtle)

            VStack(alignment: .leading, spacing: 6) {
                Text(LocalizedStringKey("crm_field_remark"))
                    .font(AppTheme.fonts.subtext)
                    .foregroundColor(AppTheme.colors.textTertiary)
                TextField("", text: Binding(get: { state.remark },
                                            set: { intent.onRemarkChange($0) }),
                          axis: .vertical)
                    .lineLimit(2...4)
                    .font(AppTheme.fonts.subtext)
                    .foregroundColor(AppTheme.colors.textPrimary)
                    .padding(10)
                    .background(AppTheme.colors.surface2)
                    .clipShape(RoundedRectangle(cornerRadius: AppTheme.layout.radiusBadge, style: .continuous))
            }
        }
        .appCardStyle()
    }

    private func licenseButton(titleKey: String, value: Bool) -> some View {
        let selected = state.hasLicense == value
        return Button(action: { intent.onSelectHasLicense(value) }) {
            Text(LocalizedStringKey(titleKey))
                .font(AppTheme.fonts.subtext)
                .foregroundColor(selected ? AppTheme.colors.brand : AppTheme.colors.textSecondary)
                .padding(.horizontal, 12)
                .padding(.vertical, 6)
                .background(selected ? AppTheme.colors.fillEmphasis : AppTheme.colors.surface2)
                .clipShape(RoundedRectangle(cornerRadius: AppTheme.layout.radiusBadge, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: AppTheme.layout.radiusBadge, style: .continuous)
                        .strokeBorder(selected ? AppTheme.colors.brand : AppTheme.colors.border,
                                      lineWidth: AppTheme.layout.borderWidth)
                )
        }
        .buttonStyle(.plain)
    }

    private var hasLicenseText: String? {
        guard let value = state.hasLicense else { return nil }
        return NSLocalizedString(value ? "crm_has_license_yes" : "crm_has_license_no", comment: "")
    }

    // MARK: - 辅助

    private func formRow<Content: View>(titleKey: String, @ViewBuilder content: () -> Content) -> some View {
        HStack(alignment: .center, spacing: 12) {
            Text(LocalizedStringKey(titleKey))
                .font(AppTheme.fonts.subtext)
                .foregroundColor(AppTheme.colors.textTertiary)
            Spacer(minLength: 12)
            content()
        }
    }

    private func pickerLabel(text: String, placeholderKey: String, hasValue: Bool) -> some View {
        HStack(spacing: 6) {
            Text(hasValue ? text : NSLocalizedString(placeholderKey, comment: ""))
                .font(AppTheme.fonts.subtext)
                .foregroundColor(hasValue ? AppTheme.colors.textPrimary : AppTheme.colors.textTertiary)
                .lineLimit(2)
                .multilineTextAlignment(.trailing)
            AppIcon(systemName: "chevron.down")
                .font(.system(size: 10, weight: .semibold))
                .foregroundColor(AppTheme.colors.textTertiary)
        }
    }

    private func dealershipOptionTitle(_ item: CrmDealershipDTO) -> String {
        if let address = item.address, !address.isEmpty {
            return "\(item.name)（\(address)）"
        }
        return item.name
    }

    private var selectedDealershipText: String {
        guard let code = state.selectedDealershipCode else { return "" }
        if let found = state.dealerships.first(where: { $0.code == code }) {
            return found.name
        }
        if let original = state.originalAppointment, original.dealershipCode == code {
            return CrmPresenter.dealershipDisplayName(original)
        }
        return code
    }

    private var selectedSeriesText: String {
        guard let code = state.selectedSeriesCode else { return "" }
        if let found = state.series.first(where: { $0.code == code }) {
            return found.name
        }
        if let original = state.originalAppointment, original.seriesCode == code {
            return CrmPresenter.seriesDisplayName(original)
        }
        return code
    }

    private var dateBinding: Binding<Date> {
        Binding(get: { CrmValidation.date(fromISODate: state.selectedDateText) },
                set: { intent.onSelectDate(CrmValidation.isoDateString(from: $0)) })
    }
}

#if DEBUG
struct TestDriveFormView_Previews: PreviewProvider {
    static var previews: some View {
        TestDriveFormView.build(mode: .create)
    }
}
#endif
