//
//  AppProgressBar.swift
//  iov
//
//  进度槽 / 进度条统一实现（IOS-APP-DSN-CR-019）
//  页面不得直接书写 `Capsule()`；圆角与配色一律取自 AppTheme。
//

import SwiftUI

/// 单轨进度条（槽 + 填充）
struct AppProgressBar: View {
    /// 0...100
    var percentage: Double?
    var tint: Color
    var height: CGFloat = 4
    var trackColor: Color?
    /// 是否在填充端点渲染微光指示
    var glowTip: Bool = false

    private var clamped: Double {
        guard let percentage, percentage.isFinite else { return 0 }
        return min(max(percentage, 0), 100)
    }

    var body: some View {
        GeometryReader { proxy in
            ZStack(alignment: .leading) {
                Capsule(style: .continuous)
                    .fill(trackColor ?? AppTheme.colors.fillSubtle)
                Capsule(style: .continuous)
                    .fill(tint)
                    .frame(width: proxy.size.width * clamped / 100)
                    .overlay(alignment: .trailing) {
                        if glowTip && clamped > 0 {
                            Circle()
                                .fill(tint)
                                .frame(width: height * 1.6, height: height * 1.6)
                                .blur(radius: 2)
                                .opacity(0.9)
                        }
                    }
            }
        }
        .frame(height: height)
    }
}

/// 双轨道对比条：纯电 / 燃油双通道（能源卡片）
struct AppEnergyGauge: View {
    var electricValue: Double?
    var electricTint: Color?
    var fuelValue: Double?
    var fuelTint: Color?
    var height: CGFloat = 6
    var spacing: CGFloat = 6

    var body: some View {
        VStack(spacing: spacing) {
            AppProgressBar(percentage: electricValue, tint: electricTint ?? AppTheme.colors.electric, height: height, glowTip: true)
            AppProgressBar(percentage: fuelValue, tint: fuelTint ?? AppTheme.colors.fuel, height: height, glowTip: true)
        }
    }
}
