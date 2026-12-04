//
//  AppThemeSurfaces.swift
//  iov
//
//  表面与容器修饰符（IOS-APP-DSN-CR-019）
//  由原探索页主题收敛而来：全部令牌取自 AppTheme，不再保留第二套主题源。
//

import SwiftUI

// MARK: - 表面与背景

private struct AppSurfaceModifier: ViewModifier {
    let radius: CGFloat?
    let chamfer: CGFloat?
    let background: Color
    let padding: CGFloat

    func body(content: Content) -> some View {
        content
            .padding(padding)
            .background(background)
            .clipShape(shape)
            .overlay(shape.strokeBorder(AppTheme.colors.border, lineWidth: AppTheme.layout.borderWidth))
            .shadow(color: AppTheme.colors.shadow, radius: 16, y: 8)
    }

    private var shape: AppContainerShape {
        if let chamfer {
            AppContainerShape(style: .chamfered(chamfer))
        } else {
            AppContainerShape(style: .rounded(radius ?? AppTheme.layout.radiusCard))
        }
    }
}

extension View {
    /// 一级容器：主卡片底色 + 1px 光泽边框（圆角档）
    func appSurface(radius: CGFloat = AppTheme.layout.radiusCard,
                    background: Color = AppTheme.colors.surfaceCardTop,
                    padding: CGFloat = AppTheme.layout.cardPadding) -> some View {
        modifier(AppSurfaceModifier(radius: radius, chamfer: nil, background: background, padding: padding))
    }

    /// 硬朗档容器：车控 / 越野结构件，切角造型（与小圆角二选一）
    func appHardSurface(chamfer: CGFloat = AppTheme.layout.chamferControl,
                        background: Color = AppTheme.colors.surface2,
                        padding: CGFloat = AppTheme.layout.cardPadding) -> some View {
        modifier(AppSurfaceModifier(radius: nil, chamfer: chamfer, background: background, padding: padding))
    }

    /// 全屏背景（仅背景忽略安全区）
    func appScreenBackground() -> some View {
        self.frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(AppTheme.colors.background.ignoresSafeArea())
    }
}

// MARK: - 按钮

/// 次级功能按钮：二级容器 + 品牌色文字 + 卡片圆角档
struct AppSecondaryButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(AppTheme.fonts.subtext.weight(.semibold))
            .foregroundColor(configuration.isPressed ? AppTheme.colors.brandPressed : AppTheme.colors.brand)
            .frame(maxWidth: .infinity)
            .frame(minHeight: AppTheme.layout.minTouchTarget)
            .background(configuration.isPressed ? AppTheme.colors.surface3 : AppTheme.colors.surface2)
            .clipShape(RoundedRectangle(cornerRadius: AppTheme.layout.radiusCard, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: AppTheme.layout.radiusCard, style: .continuous)
                    .strokeBorder(AppTheme.colors.border, lineWidth: AppTheme.layout.borderWidth)
            )
    }
}

/// 内容卡片按下态：轻微透明度反馈，不改变布局
struct AppCardButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .opacity(configuration.isPressed ? 0.86 : 1)
            .animation(.easeOut(duration: 0.12), value: configuration.isPressed)
    }
}
