//
//  VehicleCenterView_VehicleStatus.swift
//  iov
//
//  Created by hwyz_leo on 2024/9/1.
//
//  ⚠️ 原实现整页为常量占位（`2 bar` / `50℃` / 「车辆状态良好」），已按
//  IOS-APP-DSN-CR-014 §7.3 / TC-014-33 全部删除：
//  胎压 / 胎温 / 车外温度 / 空气质量**不在本期字段目录**（C-014-4），因此不渲染、不估算、不占位；
//  本页只渲染快照内且 `capabilities.supportedFields` 允许的字段，无字段即空态。
//

import SwiftUI

struct VehicleCenterPage_VehicleStatus: View {
    /// 快照视图态（由上游注入；默认空态，绝不回落常量或 mock）
    var snapshot: SnapshotViewState = SnapshotFieldPresenter.make(snapshot: nil,
                                                                  capability: RemoteControlCapabilityFallback.capability)
    var state: VehicleTypes.Model.SnapshotState = .empty
    var onRetry: () -> Void = {}

    var body: some View {
        VStack {
            Spacer().frame(height: 150)

            if snapshot.isEmpty {
                Text("remote_snapshot_empty")
                    .font(AppTheme.fonts.subtext)
                    .foregroundColor(AppTheme.colors.fontSecondary)
                Button(action: onRetry) {
                    Text("remote_snapshot_retry")
                        .font(AppTheme.fonts.subtext)
                        .foregroundColor(AppTheme.colors.brandMain)
                }
                .buttonStyle(.plain)
            } else {
                VStack(alignment: .leading, spacing: 4) {
                    ForEach(snapshot.fields) { field in
                        SnapshotFieldRow(field: field)
                        Divider().background(Color.white.opacity(0.08))
                    }
                }
                .padding(.horizontal, 8)
            }

            Spacer().frame(height: 100)
        }
        .padding(20)
    }
}

#Preview {
    VehicleCenterPage_VehicleStatus()
}
