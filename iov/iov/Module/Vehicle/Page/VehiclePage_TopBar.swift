//
//  VehicleView_TopBar.swift
//  iov
//
//  Created by hwyz_leo on 2024/9/1.
//

import SwiftUI

/// 爱车页顶栏：左侧当前车辆昵称（未设置回退车架号），点击弹出名下可切换车辆列表。
struct VehiclePage_TopBar: View {
    var onTapScan: (() -> Void)? = nil

    @ObservedObject private var vehicleManager = VehicleManager.shared
    @ObservedObject private var nicknameStore = VehicleNicknameStore.shared
    @State private var showVehiclePicker = false

    /// 当前车辆展示条目：昵称优先，未设置回退车架号，再回退车型名/未命名车辆。
    private var currentItem: VehicleSwitcherItem? {
        guard let vehicle = vehicleManager.getCurrentVehicle() else { return nil }
        return VehicleSwitcherItem.make(vehicle: vehicle,
                                        nickname: nicknameStore.nickname(for: vehicle.vin))
    }

    private var currentVehicleTitle: String {
        currentItem?.primaryTitle ?? NSLocalizedString("vehicle_unnamed", comment: "")
    }

    /// 可切换车辆（已交付/已完成），保留当前选中项
    private var switchItems: [VehicleSwitcherItem] {
        vehicleManager.getActivatedVehicles().map { vehicle in
            VehicleSwitcherItem.make(vehicle: vehicle,
                                     nickname: nicknameStore.nickname(for: vehicle.vin))
        }
    }

    var body: some View {
        HStack(spacing: 20) {
            // 车辆选择入口：展示当前车型，点击弹出名下车辆列表
            Button {
                showVehiclePicker = true
            } label: {
                HStack(spacing: 4) {
                    Text(verbatim: currentVehicleTitle)
                        .font(AppTheme.fonts.title1)
                        .foregroundColor(AppTheme.colors.textPrimary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.6)
                        .truncationMode(.tail)
                    AppIcon(systemName: "chevron.up.chevron.down")
                        .font(.system(size: 12, weight: .bold))
                        .foregroundColor(AppTheme.colors.brand)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(Text(L10n.vehicle_switcher_title))
            .accessibilityValue(Text(verbatim: currentVehicleTitle))

            Spacer(minLength: 8)

            HStack(spacing: 24) {
                // 扫码（绑车激活入口，不代表已绑定；需登录，未登录先登录并在登录后续跑已扫到的二维码）
                Button {
                    onTapScan?()
                } label: {
                    Image("icon_scan_qrcode")
                        .resizable()
                        .renderingMode(.template)
                        .foregroundColor(AppTheme.colors.textPrimary)
                        .frame(width: 24, height: 24)
                }
                .buttonStyle(.plain)

                // 设置
                NavigationLink(destination: VehicleSettingPage().navigationBarBackButtonHidden()) {
                    Image("icon_setting")
                        .resizable()
                        .renderingMode(.template)
                        .foregroundColor(AppTheme.colors.textPrimary)
                        .frame(width: 24, height: 24)
                }
                .buttonStyle(.plain)
            }
        }
        .frame(height: 44)
        .onAppear {
            nicknameStore.refresh()
        }
        .sheet(isPresented: $showVehiclePicker) {
            VehiclePickerSheet(items: switchItems,
                               currentVehicleId: vehicleManager.getCurrentVehicleId(),
                               onSelect: { id in
                                   vehicleManager.setCurrentVehicleId(id: id)
                               })
                .presentationDetents([.medium, .large])
                .presentationDragIndicator(.visible)
        }
    }
}

// MARK: - 车辆切换列表

/// 顶栏车辆切换条目（纯展示值）。
struct VehicleSwitcherItem: Equatable, Identifiable {
    let id: String
    /// 车辆昵称（未设置/空白视为 nil）
    let nickname: String?
    /// 规范化车架号（昵称未设置时作为主标题；无有效 VIN 则为 nil）
    let vin: String?
    /// 车型展示名（次级说明；空白视为 nil）
    let modelName: String?

    /// 主标题：昵称优先，未设置回退车架号
    var primaryTitle: String? { nickname ?? vin }

    static func make(vehicle: VehiclePo, nickname: String?) -> VehicleSwitcherItem {
        let trimmedName = vehicle.displayName.trimmingCharacters(in: .whitespacesAndNewlines)
        let trimmedNickname = nickname?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let normalizedVin = VehicleVin.normalize(vehicle.vin)
        return VehicleSwitcherItem(id: vehicle.id,
                                   nickname: trimmedNickname.isEmpty ? nil : trimmedNickname,
                                   vin: normalizedVin,
                                   modelName: trimmedName.isEmpty ? nil : trimmedName)
    }
}

/// 车辆选择底部弹层：列出名下车辆，当前项打勾，点击即切换并关闭。
struct VehiclePickerSheet: View {
    let items: [VehicleSwitcherItem]
    let currentVehicleId: String?
    let onSelect: (String) -> Void

    @Environment(\.dismiss) private var dismiss

    var body: some View {
        VStack(spacing: 0) {
            header
            Divider()
                .background(AppTheme.colors.borderSubtle)
            if items.isEmpty {
                Text(L10n.vehicle_setting_unavailable)
                    .font(AppTheme.fonts.body)
                    .foregroundColor(AppTheme.colors.textTertiary)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
            } else {
                ScrollView {
                    LazyVStack(spacing: 10) {
                        ForEach(items) { item in
                            row(item)
                        }
                    }
                    .padding(.horizontal, AppTheme.layout.margin)
                    .padding(.top, 12)
                    .padding(.bottom, 24)
                }
                .scrollIndicators(.hidden)
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .background(AppTheme.colors.background.ignoresSafeArea())
    }

    private var header: some View {
        HStack(spacing: 8) {
            Text(L10n.vehicle_switcher_title)
                .font(AppTheme.fonts.title1)
                .foregroundColor(AppTheme.colors.textPrimary)
            Spacer(minLength: 0)
            Button(action: { dismiss() }) {
                AppIcon(systemName: "xmark", size: 12, tint: AppTheme.colors.textSecondary)
                    .frame(width: 32, height: 32)
                    .background(AppTheme.colors.surface2)
                    .clipShape(Circle())
                    .overlay(
                        Circle().strokeBorder(AppTheme.colors.border,
                                              lineWidth: AppTheme.layout.borderWidth)
                    )
            }
            .buttonStyle(.plain)
            .accessibilityLabel(Text(L10n.vehicle_switcher_close))
        }
        .padding(.horizontal, AppTheme.layout.margin)
        .padding(.top, 16)
        .padding(.bottom, 12)
    }

    private func row(_ item: VehicleSwitcherItem) -> some View {
        let isCurrent = item.id == currentVehicleId
        return Button {
            dismiss()
            onSelect(item.id)
        } label: {
            HStack(spacing: 12) {
                VStack(alignment: .leading, spacing: 4) {
                    Text(verbatim: item.primaryTitle ?? NSLocalizedString("vehicle_unnamed", comment: ""))
                        .font(AppTheme.fonts.body.weight(.semibold))
                        .foregroundColor(AppTheme.colors.textPrimary)
                        .lineLimit(1)
                        .minimumScaleFactor(0.65)
                    if let modelName = item.modelName {
                        Text(verbatim: modelName)
                            .font(.system(size: 12))
                            .foregroundColor(AppTheme.colors.textTertiary)
                            .lineLimit(1)
                    }
                }
                Spacer(minLength: 12)
                if isCurrent {
                    AppIcon(systemName: "checkmark.circle.fill", size: 18, tint: AppTheme.colors.brand)
                }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 16)
            .frame(maxWidth: .infinity, alignment: .leading)
            .background(isCurrent ? AppTheme.colors.surface3 : AppTheme.colors.surface2)
            .clipShape(RoundedRectangle(cornerRadius: AppTheme.layout.radiusCard, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: AppTheme.layout.radiusCard, style: .continuous)
                    .strokeBorder(isCurrent ? AppTheme.colors.brand.opacity(0.45) : AppTheme.colors.border,
                                  lineWidth: AppTheme.layout.borderWidth)
            )
        }
        .buttonStyle(AppCardButtonStyle())
        .accessibilityAddTraits(isCurrent ? .isSelected : [])
    }
}

#Preview {
    ZStack {
        AppTheme.colors.background.ignoresSafeArea()
        VehiclePage_TopBar()
            .padding()
    }
}
