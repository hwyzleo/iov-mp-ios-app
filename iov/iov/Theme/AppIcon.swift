//
//  AppIcon.swift
//  iov
//
//  统一图标体系（IOS-APP-DSN-CR-019）
//  - 常规档：24px、双色（hierarchical）、2px 笔画、圆角微底托
//  - 车控 / 越野档：24px、双色、2.5px 笔画、方角或切角微底托
//  本期沿用 SF Symbols 与既有资源图，经本封装统一笔重、双色渲染与底托；
//  定制双色资源后续统一替换（IOS-APP-DSN-CR-019 §27.9 裁决 2）。
//  未显式传 size / tint 时继承调用方 `.font()` / `.foregroundColor()`，便于逐处收敛。
//

import SwiftUI

/// 图标档位：常规 / 车控越野
enum AppIconTier {
    /// 常规功能图标：转角圆弧、2px 笔画
    case regular
    /// 车控 / 越野类图标：方角或斜切角、2.5px 笔画
    case vehicle

    /// SF Symbols 无笔画宽度参数，按字重近似：regular ≈ 2px，bold ≈ 2.5px
    var symbolWeight: Font.Weight {
        switch self {
        case .regular: return .regular
        case .vehicle: return .bold
        }
    }

    /// 底托造型：常规走圆角档，车控走硬朗切角档
    var backingShape: AppContainerShape {
        switch self {
        case .regular:
            return AppContainerShape(style: .rounded(AppTheme.layout.radiusBadge))
        case .vehicle:
            return AppContainerShape(style: .chamfered(AppTheme.layout.chamferControl))
        }
    }
}

/// 统一图标封装：页面不得直接使用 `AppIcon(systemName:)`
struct AppIcon: View {
    var systemName: String
    /// 标准尺寸，nil 表示继承调用方字体大小
    var size: CGFloat?
    var tier: AppIconTier
    /// 主色，nil 表示继承调用方前景色
    var tint: Color?
    /// 是否渲染微底托
    var backed: Bool
    /// 底托底色（nil 时取表面阶梯二级容器）
    var backingColor: Color?
    /// 单色渲染（亮底 / 深底上的实心锐利图标）
    var monochrome: Bool

    init(systemName: String,
         size: CGFloat? = nil,
         tier: AppIconTier = .regular,
         tint: Color? = nil,
         backed: Bool = false,
         backingColor: Color? = nil,
         monochrome: Bool = false) {
        self.systemName = systemName
        self.size = size
        self.tier = tier
        self.tint = tint
        self.backed = backed
        self.backingColor = backingColor
        self.monochrome = monochrome
    }

    var body: some View {
        styled
            .symbolRenderingMode(monochrome ? .monochrome : .hierarchical)
            .fontWeight(tier.symbolWeight)
    }

    @ViewBuilder
    private var styled: some View {
        if let size, let tint {
            icon.font(.system(size: size, weight: tier.symbolWeight)).foregroundStyle(tint, tint.opacity(0.55))
        } else if let size {
            icon.font(.system(size: size, weight: tier.symbolWeight))
        } else if let tint {
            icon.foregroundStyle(tint, tint.opacity(0.55))
        } else {
            icon
        }
    }

    @ViewBuilder
    private var icon: some View {
        if backed {
            Image(systemName: systemName)
                .padding(.horizontal, 6)
                .padding(.vertical, 6)
                .background(backingColor ?? AppTheme.colors.surface2)
                .clipShape(tier.backingShape)
                .overlay(
                    tier.backingShape
                        .strokeBorder(AppTheme.colors.border, lineWidth: AppTheme.layout.borderWidth)
                )
        } else {
            Image(systemName: systemName)
        }
    }
}

#Preview {
    HStack(spacing: 16) {
        AppIcon(systemName: "car.fill", size: AppTheme.layout.iconSize, tint: AppTheme.colors.textPrimary, backed: true)
        AppIcon(systemName: "lock.fill", size: AppTheme.layout.iconSize, tier: .vehicle, tint: AppTheme.colors.textPrimary, backed: true)
        AppIcon(systemName: "snowflake", size: AppTheme.layout.iconSize, tier: .vehicle, tint: AppTheme.colors.brand, backed: true)
    }
    .padding()
    .background(AppTheme.colors.background)
}
