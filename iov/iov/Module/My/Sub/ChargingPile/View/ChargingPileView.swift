//
//  ChargingPileView.swift
//  iov
//
//  Created by hwyz_leo on 2024/9/1.
//

import SwiftUI

/// 家充桩详情：防护能力与灯语说明。
/// 视觉语言与「我的」域其它页面保持一致：TopBackTitleBar + 卡片容器 + 统一主题 token。
struct ChargingPileView: View {

    @StateObject var container: MviContainer<ChargingPileIntentProtocol, ChargingPileModelStateProtocol>
    private var intent: ChargingPileIntentProtocol { container.intent }
    private var state: ChargingPileModelStateProtocol { container.model }

    private let protectionItems = [
        "charging_pile_protection_over_under_voltage",
        "charging_pile_protection_leakage_short",
        "charging_pile_protection_over_current_temp",
        "charging_pile_protection_relay",
        "charging_pile_protection_grounding",
        "charging_pile_protection_ip55",
        "charging_pile_protection_ul94"
    ]

    private let lightGroups: [LightGroup] = [
        LightGroup(id: "white",
                   colorKey: "charging_pile_color_white",
                   color: AppTheme.colors.textPrimary,
                   states: [
                    LightState(id: "steady", modeKey: "charging_pile_mode_steady", descKey: "charging_pile_state_ready")
                   ]),
        LightGroup(id: "blue",
                   colorKey: "charging_pile_color_blue",
                   color: AppTheme.colors.fuel,
                   states: [
                    LightState(id: "steady", modeKey: "charging_pile_mode_steady", descKey: "charging_pile_state_connected")
                   ]),
        LightGroup(id: "green",
                   colorKey: "charging_pile_color_green",
                   color: AppTheme.colors.electric,
                   states: [
                    LightState(id: "steady", modeKey: "charging_pile_mode_steady", descKey: "charging_pile_state_charged"),
                    LightState(id: "breathing", modeKey: "charging_pile_mode_breathing", descKey: "charging_pile_state_charging")
                   ]),
        LightGroup(id: "red",
                   colorKey: "charging_pile_color_red",
                   color: AppTheme.colors.danger,
                   states: [
                    LightState(id: "steady", modeKey: "charging_pile_mode_steady", descKey: "charging_pile_state_fault"),
                    LightState(id: "breathing", modeKey: "charging_pile_mode_breathing", descKey: "charging_pile_state_ota"),
                    LightState(id: "flash", modeKey: "charging_pile_mode_flash3", descKey: "charging_pile_state_estop")
                   ])
    ]

    var body: some View {
        VStack(spacing: 0) {
            TopBackTitleBar(titleLocal: LocalizedStringKey("charging_pile_detail_title"))

            ScrollView {
                VStack(spacing: AppTheme.layout.sectionSpacing) {
                    protectionCard
                    lightCard
                }
                .padding(.horizontal, AppTheme.layout.margin)
                .padding(.top, 16)
                .padding(.bottom, 40)
            }
            .scrollIndicators(.hidden)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .background(AppTheme.colors.background)
        .navigationBarHidden(true)
    }

    // MARK: - 全面防护

    private var protectionCard: some View {
        VStack(alignment: .leading, spacing: 16) {
            sectionHeader(icon: "shield.lefthalf.filled",
                          titleKey: "charging_pile_protection_title",
                          tint: AppTheme.colors.electric)

            LazyVGrid(columns: [GridItem(.flexible(), spacing: 12),
                                GridItem(.flexible(), spacing: 12)],
                      alignment: .leading,
                      spacing: 12) {
                ForEach(protectionItems, id: \.self) { key in
                    HStack(alignment: .top, spacing: 8) {
                        AppIcon(systemName: "checkmark.circle.fill",
                                size: 14,
                                tint: AppTheme.colors.electric)
                        Text(LocalizedStringKey(key))
                            .font(AppTheme.fonts.subtext)
                            .foregroundColor(AppTheme.colors.textPrimary)
                            .fixedSize(horizontal: false, vertical: true)
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .appCardStyle()
    }

    // MARK: - 灯语说明

    private var lightCard: some View {
        VStack(alignment: .leading, spacing: 16) {
            sectionHeader(icon: "lightbulb.fill",
                          titleKey: "charging_pile_light_title",
                          tint: AppTheme.colors.warning)

            VStack(spacing: 16) {
                ForEach(Array(lightGroups.enumerated()), id: \.element.id) { index, group in
                    VStack(alignment: .leading, spacing: 10) {
                        HStack(spacing: 8) {
                            Circle()
                                .fill(group.color)
                                .frame(width: 10, height: 10)
                            Text(LocalizedStringKey(group.colorKey))
                                .font(AppTheme.fonts.body.weight(.semibold))
                                .foregroundColor(AppTheme.colors.textPrimary)
                        }

                        VStack(spacing: 8) {
                            ForEach(group.states) { item in
                                HStack(alignment: .top, spacing: 12) {
                                    Text(LocalizedStringKey(item.modeKey))
                                        .font(.system(size: 12, weight: .medium))
                                        .foregroundColor(AppTheme.colors.textSecondary)
                                        .padding(.horizontal, 8)
                                        .padding(.vertical, 4)
                                        .background(AppTheme.colors.surface2)
                                        .clipShape(RoundedRectangle(cornerRadius: AppTheme.layout.radiusBadge,
                                                                    style: .continuous))
                                        .frame(minWidth: 72, alignment: .leading)
                                    Text(LocalizedStringKey(item.descKey))
                                        .font(AppTheme.fonts.subtext)
                                        .foregroundColor(AppTheme.colors.textSecondary)
                                        .fixedSize(horizontal: false, vertical: true)
                                    Spacer(minLength: 0)
                                }
                            }
                        }
                    }

                    if index < lightGroups.count - 1 {
                        Rectangle()
                            .fill(AppTheme.colors.borderSubtle)
                            .frame(height: AppTheme.layout.borderWidth)
                    }
                }
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .appCardStyle()
    }

    // MARK: - 组件

    private func sectionHeader(icon: String, titleKey: String, tint: Color) -> some View {
        HStack(spacing: 12) {
            ZStack {
                Circle()
                    .fill(AppTheme.colors.surface2)
                AppIcon(systemName: icon, size: 18, tint: tint)
            }
            .frame(width: 40, height: 40)

            Text(LocalizedStringKey(titleKey))
                .font(AppTheme.fonts.title1)
                .foregroundColor(AppTheme.colors.textPrimary)
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}

// MARK: - 数据模型

private extension ChargingPileView {

    struct LightState: Identifiable {
        let id: String
        let modeKey: String
        let descKey: String
    }

    struct LightGroup: Identifiable {
        let id: String
        let colorKey: String
        let color: Color
        let states: [LightState]
    }
}

#if DEBUG
struct ChargingPileView_Previews: PreviewProvider {
    @StateObject static var appGlobalState = AppGlobalState.shared
    static var previews: some View {
        ChargingPileView(container: ChargingPileView.buildContainer())
            .environmentObject(appGlobalState)
    }
}
#endif
