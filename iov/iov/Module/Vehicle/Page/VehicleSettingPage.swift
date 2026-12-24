//
//  VehicleSettingView.swift
//  iov
//
//  Created by hwyz_leo on 2024/9/1.
//

import SwiftUI
import UIKit

/// 车辆设置（IOS-APP-DSN-CR-014 US-014-8：禁止硬编码 VIN；IOS-APP-DSN-CR-019：统一 AppTheme 视觉）。
///
/// 车辆昵称支持查看与编辑（IOV-TSP-DSN-CR-028）；车架号来自当前选中车辆（`VehicleManager`），
/// 缺失时如实显示「未获取」；页面结构与其它二级页一致：`TopBackTitleBar` + 深色背景 + `ScrollView` + `appCardStyle` 卡片。
struct VehicleSettingPage: View {

    @ObservedObject private var vehicleManager = VehicleManager.shared
    @ObservedObject private var nicknameStore = VehicleNicknameStore.shared
    @State private var showCopiedToast = false
    @State private var copyToastWorkItem: DispatchWorkItem?

    private var info: VehicleSettingInfo {
        VehicleSettingInfo.make(vehicleName: vehicleManager.getCurrentVehicle()?.displayName,
                                vin: vehicleManager.getCurrentVin())
    }

    var body: some View {
        VStack(spacing: 0) {
            TopBackTitleBar(titleLocal: L10n.vehicle_setting_title)
            ScrollView {
                VStack(alignment: .leading, spacing: AppTheme.layout.spacing) {
                    Text(L10n.vehicle_setting_info_title)
                        .font(AppTheme.fonts.title1)
                        .foregroundColor(AppTheme.colors.textPrimary)
                    infoCard
                }
                .padding(.horizontal, AppTheme.layout.margin)
                .padding(.top, 12)
                .padding(.bottom, 32)
            }
            .scrollIndicators(.hidden)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .background(AppTheme.colors.background.ignoresSafeArea())
        .overlay(alignment: .bottom) {
            if showCopiedToast {
                CommunityToastView(message: L10n.vehicle_setting_vin_copied,
                                   icon: "doc.on.doc.fill")
                    .padding(.bottom, 48)
                    .transition(.opacity)
            }
        }
        .animation(.easeInOut(duration: 0.2), value: showCopiedToast)
        .onAppear {
            nicknameStore.refresh()
        }
        .onDisappear {
            copyToastWorkItem?.cancel()
            copyToastWorkItem = nil
        }
    }

    private var infoCard: some View {
        VStack(spacing: 0) {
            nicknameRow
            rowDivider
            vinRow
            rowDivider
            settingRow(title: L10n.vehicle_setting_real_name)
            rowDivider
            settingRow(title: L10n.vehicle_setting_software_version)
            rowDivider
            settingRow(title: L10n.vehicle_setting_emergency_contact,
                       valueKey: L10n.vehicle_setting_set)
        }
        .appCardStyle()
    }

    private var nicknameRow: some View {
        let nickname = nicknameStore.nickname(for: info.vin)
        return NavigationLink(destination: VehicleNicknameEditPage(vin: info.vin,
                                                                 initialNickname: nickname)
            .navigationBarBackButtonHidden()) {
            settingRow(title: L10n.vehicle_setting_nickname,
                       value: nickname ?? NSLocalizedString("vehicle_setting_nickname_not_set", comment: ""),
                       valueColor: nickname == nil ? AppTheme.colors.textTertiary : AppTheme.colors.textSecondary)
        }
        .buttonStyle(.plain)
    }

    private var rowDivider: some View {
        Divider()
            .background(AppTheme.colors.borderSubtle)
    }

    private func settingRow(title: LocalizedStringKey,
                            value: String? = nil,
                            valueKey: LocalizedStringKey? = nil,
                            valueColor: Color = AppTheme.colors.textSecondary) -> some View {
        HStack(spacing: 12) {
            Text(title)
                .font(AppTheme.fonts.body)
                .foregroundColor(AppTheme.colors.textPrimary)
            Spacer(minLength: 12)
            if let value {
                Text(verbatim: value)
                    .font(AppTheme.fonts.body)
                    .foregroundColor(valueColor)
                    .lineLimit(1)
                    .minimumScaleFactor(0.75)
            } else if let valueKey {
                Text(valueKey)
                    .font(AppTheme.fonts.body)
                    .foregroundColor(valueColor)
            }
            AppIcon(systemName: "chevron.right", size: 12, tint: AppTheme.colors.textTertiary)
        }
        .padding(.vertical, 18)
    }

    private var vinRow: some View {
        HStack(spacing: 12) {
            Text(L10n.vehicle_setting_vin)
                .font(AppTheme.fonts.body)
                .foregroundColor(AppTheme.colors.textPrimary)
            Spacer(minLength: 12)
            if let vin = info.vin {
                Text(verbatim: vin)
                    .font(.system(size: 13, weight: .regular, design: .monospaced))
                    .foregroundColor(AppTheme.colors.textSecondary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
                Button(action: copyVin) {
                    AppIcon(systemName: "doc.on.doc", size: 16, tint: AppTheme.colors.brand)
                        .frame(width: 32, height: 32)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(Text(L10n.vehicle_setting_copy_vin))
            } else {
                Text(L10n.vehicle_setting_unavailable)
                    .font(AppTheme.fonts.body)
                    .foregroundColor(AppTheme.colors.textTertiary)
            }
        }
        .padding(.vertical, 18)
    }

    private func copyVin() {
        guard let vin = info.vin else { return }
        UIPasteboard.general.string = vin
        copyToastWorkItem?.cancel()
        showCopiedToast = true
        let workItem = DispatchWorkItem {
            showCopiedToast = false
        }
        copyToastWorkItem = workItem
        DispatchQueue.main.asyncAfter(deadline: .now() + 1.5, execute: workItem)
    }
}

// MARK: - 展示数据

/// 车辆设置页展示值：车辆名称归一化（trim，空白按缺失）；VIN 统一 trim + 大写，空白按缺失。
/// 不构造任何示例车辆 / 假 VIN，缺失时由视图展示「未获取」。
struct VehicleSettingInfo: Equatable {
    let vehicleName: String?
    let vin: String?

    static func make(vehicleName: String?, vin: String?) -> VehicleSettingInfo {
        let trimmedName = vehicleName?.trimmingCharacters(in: .whitespacesAndNewlines)
        let normalizedName = (trimmedName?.isEmpty ?? true) ? nil : trimmedName
        let normalizedVin = VehicleVin.normalize(vin)
        return VehicleSettingInfo(vehicleName: normalizedName, vin: normalizedVin)
    }
}

// MARK: - 车辆昵称编辑

/// 车辆昵称编辑页：支持设置、修改与留空清除（PUT /api/mobile/activation/v1/binding/nickname）。
struct VehicleNicknameEditPage: View {

    let vin: String?
    @State private var nickname: String
    @State private var isSaving = false
    @State private var errorKey: LocalizedStringKey?
    @ObservedObject private var nicknameStore = VehicleNicknameStore.shared
    @Environment(\.dismiss) private var dismiss
    private let service: VehicleBindingServiceProtocol

    init(vin: String?,
         initialNickname: String?,
         service: VehicleBindingServiceProtocol = AppDependencies.shared.vehicleBindingService) {
        self.vin = vin
        self.service = service
        _nickname = State(initialValue: initialNickname ?? "")
    }

    var body: some View {
        VStack(spacing: 0) {
            TopBackTitleBar(titleLocal: L10n.vehicle_setting_nickname)
            VStack(alignment: .leading, spacing: 12) {
                VStack(spacing: 0) {
                    TextField(L10n.vehicle_setting_nickname_placeholder, text: $nickname)
                        .font(AppTheme.fonts.body)
                        .foregroundColor(AppTheme.colors.textPrimary)
                        .frame(height: 50)
                        .textFieldStyle(.plain)
                        .disabled(isSaving)
                        .submitLabel(.done)
                        .onSubmit { save() }
                    Divider()
                        .background(AppTheme.colors.borderSubtle)
                }
                .appCardStyle()

                Text(L10n.vehicle_setting_nickname_hint)
                    .font(AppTheme.fonts.subtext)
                    .foregroundColor(AppTheme.colors.textSecondary)

                if let errorKey {
                    Text(errorKey)
                        .font(AppTheme.fonts.subtext)
                        .foregroundColor(AppTheme.colors.danger)
                        .fixedSize(horizontal: false, vertical: true)
                }

                Button(action: save) {
                    HStack(spacing: 8) {
                        if isSaving {
                            ProgressView()
                                .tint(AppTheme.colors.onBrand)
                        }
                        Text(L10n.vehicle_setting_nickname_save)
                            .font(AppTheme.fonts.body.weight(.semibold))
                    }
                    .foregroundColor(AppTheme.colors.onBrand)
                    .frame(maxWidth: .infinity)
                    .frame(height: 50)
                    .background(AppTheme.colors.brand)
                    .clipShape(RoundedRectangle(cornerRadius: AppTheme.layout.radiusCard, style: .continuous))
                }
                .buttonStyle(.plain)
                .disabled(isSaving)
                .opacity(isSaving ? 0.7 : 1)

                Spacer()
            }
            .padding(.horizontal, AppTheme.layout.margin)
            .padding(.top, 16)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .background(AppTheme.colors.background.ignoresSafeArea())
    }

    private func save() {
        guard !isSaving else { return }
        guard let rawVin = vin,
              let normalizedVin = VehicleVin.normalize(rawVin),
              VehicleVin.isValid(normalizedVin) else {
            errorKey = L10n.vehicle_nickname_error_vin
            return
        }
        let normalizedNickname: String?
        switch VehicleNicknamePolicy.normalize(nickname) {
        case let .success(value):
            normalizedNickname = value
        case let .failure(error):
            errorKey = LocalizedStringKey(error.messageKey)
            return
        }

        errorKey = nil
        isSaving = true
        service.updateVehicleNickname(vin: normalizedVin, nickname: normalizedNickname) { result in
            isSaving = false
            switch result {
            case let .success(data):
                nicknameStore.apply(vin: data.vin ?? normalizedVin, nickname: data.vehicleNickname)
                dismiss()
            case let .failure(failure):
                errorKey = LocalizedStringKey(failure.localizationKey)
            }
        }
    }
}

#Preview {
    VehicleSettingPage()
}
