//
//  VehicleControlPanel.swift
//  iov
//
//  车控盲操面板（IOS-APP-DSN-CR-019）
//  造型：圆角卡键（与全局圆角档一致） + 柔和渐变 + 顶部内高光 + 轻投影；
//  主行动键用品牌色淡染 + 微光，不使用硬描边。三键同处一块一级容器内。
//

import SwiftUI

/// 单个车控动作入口
struct VehicleControlEntry: Identifiable {
    var id: String
    /// 状态相关图标（SF Symbols）
    var icon: String
    /// 资源图回落名
    var fallbackAsset: String
    var title: String
    /// 主行动（品牌强调）
    var isPrimary: Bool = false
    var loading: Bool = false
    var enabled: Bool = true
    var action: () -> Void
}

struct VehicleControlPanel: View {
    var entries: [VehicleControlEntry]

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            HStack(spacing: 6) {
                Text("快捷控车")
                    .font(.system(size: 13, weight: .semibold))
                    .foregroundColor(AppTheme.colors.textSecondary)
                Spacer()
                Text("远程操作")
                    .font(.system(size: 11))
                    .foregroundColor(AppTheme.colors.textTertiary)
            }

            HStack(spacing: 12) {
                ForEach(entries) { entry in
                    VehicleControlKey(entry: entry)
                }
            }
        }
        .appCardStyle(radius: AppTheme.layout.radiusPanel)
    }
}

struct VehicleControlKey: View {
    var entry: VehicleControlEntry

    var body: some View {
        Button(action: entry.action) {
            VStack(spacing: 8) {
                ZStack {
                    RoundedRectangle(cornerRadius: AppTheme.layout.radiusCard, style: .continuous)
                        .fill(entry.isPrimary ? AppTheme.surfaces.keyPrimary : AppTheme.surfaces.key)
                    // 顶部内高光：模拟受光面，替代硬描边
                    RoundedRectangle(cornerRadius: AppTheme.layout.radiusCard, style: .continuous)
                        .fill(AppTheme.surfaces.keySheen)
                        .blendMode(.plusLighter)

                    if entry.loading {
                        ProgressView().tint(AppTheme.colors.brand)
                    } else if UIImage(systemName: entry.icon) != nil {
                        AppIcon(systemName: entry.icon,
                                size: 26,
                                tier: .vehicle,
                                tint: entry.enabled
                                    ? (entry.isPrimary ? AppTheme.colors.brand : AppTheme.colors.textPrimary)
                                    : AppTheme.colors.textTertiary,
                                monochrome: true)
                    } else {
                        Image(entry.fallbackAsset)
                            .resizable()
                            .renderingMode(.template)
                            .foregroundColor(entry.enabled ? AppTheme.colors.textPrimary : AppTheme.colors.textTertiary)
                            .frame(width: 26, height: 26)
                    }
                }
                .frame(height: 64)
                .shadow(color: entry.isPrimary ? AppTheme.colors.glowBrand : AppTheme.colors.shadow,
                        radius: entry.isPrimary ? 10 : 8,
                        y: entry.isPrimary ? 2 : 4)

                Text(entry.title)
                    .font(.system(size: 12, weight: entry.isPrimary ? .semibold : .medium))
                    .foregroundColor(entry.enabled
                                     ? (entry.isPrimary ? AppTheme.colors.textPrimary : AppTheme.colors.textSecondary)
                                     : AppTheme.colors.textTertiary)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 4)
            .contentShape(Rectangle())
            .opacity(entry.enabled ? 1 : 0.55)
        }
        .buttonStyle(PressableKeyStyle())
        .disabled(!entry.enabled || entry.loading)
        .accessibilityLabel(Text(entry.title))
    }
}

/// 按下态：轻微下沉（缩放 + 压暗），给机械按键手感
private struct PressableKeyStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.97 : 1)
            .brightness(configuration.isPressed ? -0.05 : 0)
            .animation(.easeOut(duration: 0.12), value: configuration.isPressed)
    }
}
