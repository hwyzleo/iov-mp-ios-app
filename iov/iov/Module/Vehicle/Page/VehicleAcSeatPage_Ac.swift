//
//  VehicleAcSeatView_Ac.swift
//  iov
//
//  Created by hwyz_leo on 2024/9/1.
//
//  ⚠️ 原实现整页为常量占位（`26` / `18` / `25`），已按 IOS-APP-DSN-CR-014 §7.3 / TC-014-33 删除：
//  - 车外温度 / 空气质量两行移除（不在本期字段目录，C-014-4）；
//  - 车内温度 / 设定温度 / 空调状态只从快照读取，无值显示「未知」；
//  - 温度设定入口在契约内**无对应参数控件**（P1/P2 · TBD-P12，§22.5.3）→ 不可用并说明；
//  - 「急速升温 / 急速降温」映射 `CLIMATE_ON` / `CLIMATE_OFF` 入口，参数交互标 TBD-P12。
//

import SwiftUI

struct VehicleAcSeatPage_Ac: View {
    var snapshot: SnapshotViewState = SnapshotFieldPresenter.make(snapshot: nil,
                                                                  capability: RemoteControlCapabilityFallback.capability)
    var onTapClimate: (VehicleClimateAction) -> Void = { _ in }
    var onTapUnavailable: () -> Void = {}

    var body: some View {
        VStack {
            Spacer().frame(height: 20)

            // 车内温度：只取 `CLIMATE_CABIN_TEMP`
            SnapshotFieldValueText(display: display(for: RemoteControlFieldCatalog.climateCabinTemp))
                .font(.system(size: 50))
            Text("remote_field_climate_cabin_temp")
                .font(.system(size: 14))
                .foregroundColor(AppTheme.colors.textSecondary)

            HStack {
                Spacer()
                // 空调状态：只取 `CLIMATE_STATE`
                Text("remote_field_climate_state")
                    .font(.system(size: 14))
                SnapshotFieldValueText(display: display(for: RemoteControlFieldCatalog.climateState))
                    .font(.system(size: 14))
                Spacer()
            }
            .padding(.top, 8)

            Spacer().frame(height: 220)

            // 设定温度：只取 `CLIMATE_TARGET_TEMP`；契约内无参数控件 → 不可用（TBD-P12）
            HStack {
                AppIcon(systemName: "minus.circle")
                    .font(.system(size: 30))
                    .foregroundColor(AppTheme.colors.textTertiary)
                Spacer().frame(width: 30)
                SnapshotFieldValueText(display: display(for: RemoteControlFieldCatalog.climateTargetTemp))
                    .font(.system(size: 35))
                    .bold()
                Spacer().frame(width: 30)
                AppIcon(systemName: "plus.circle")
                    .font(.system(size: 30))
                    .foregroundColor(AppTheme.colors.textTertiary)
            }
            .onTapGesture { onTapUnavailable() }
            Text("remote_tbd_p12_climate")
                .font(.system(size: 11))
                .foregroundColor(AppTheme.colors.textTertiary)

            HStack {
                climateButton(icon: "sun.max", title: "极速升温", action: .on)
                Spacer()
                climateButton(icon: "snowflake", title: "极速降温", action: .off)
            }
            .padding(20)

            HStack {
                Button(action: onTapUnavailable) {
                    Text("remote_tbd_p12_climate")
                        .font(.system(size: 12))
                }
                .frame(maxWidth: .infinity)
                .frame(height: 40)
                .background(AppTheme.colors.surface2)
                .cornerRadius(AppTheme.layout.radiusPanel)
                .shadow(color: AppTheme.colors.shadowSoft, radius: 1, x: 0, y: 0)
                .buttonStyle(.plain)
            }
            .padding(20)
        }
    }

    private func climateButton(icon: String, title: String, action: VehicleClimateAction) -> some View {
        Button(action: { onTapClimate(action) }) {
            VStack {
                AppIcon(systemName: icon)
                    .font(.system(size: 26))
                Text(title)
                    .font(.system(size: 12))
            }
        }
        .frame(width: 80, height: 80)
        .buttonStyle(.plain)
    }

    private func display(for fieldCode: String) -> FieldValueDisplay {
        guard let field = snapshot.fields.first(where: { $0.fieldCode == fieldCode }) else {
            return .localizedKey(SnapshotFieldPresenter.valueUnknownKey)
        }
        return field.valueDisplay
    }
}

#Preview {
    VehicleAcSeatPage_Ac()
}
