//
//  ExploreStatusViews.swift
//  iov
//
//  Created by CR IOS-APP-DSN-CR-012 on 2026/11/27.
//

import SwiftUI

/// 空态 / 错误态 / 不可用态统一容器
struct ExploreStatusView: View {
    let icon: String
    let message: LocalizedStringKey
    let actionTitle: LocalizedStringKey
    var iconColor: Color = AppTheme.colors.brand
    /// 是否撑满整屏：内容区（保留频道栏时）传 false
    var fillsHeight: Bool = true
    let action: () -> Void

    var body: some View {
        VStack(spacing: AppTheme.layout.spacing) {
            ZStack {
                Circle()
                    .fill(AppTheme.colors.surface2)
                Circle()
                    .strokeBorder(AppTheme.colors.border, lineWidth: AppTheme.layout.borderWidth)
                AppIcon(systemName: icon)
                    .font(.system(size: 28, weight: .medium))
                    .foregroundColor(iconColor)
            }
            .frame(width: 72, height: 72)

            Text(message)
                .font(AppTheme.fonts.body)
                .foregroundColor(AppTheme.colors.textSecondary)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, AppTheme.layout.margin)

            Button(action: action) {
                Text(actionTitle)
            }
            .buttonStyle(AppSecondaryButtonStyle())
            .frame(maxWidth: 240)
        }
        .padding(AppTheme.layout.margin)
        .frame(maxWidth: .infinity, maxHeight: fillsHeight ? .infinity : nil)
        .background(AppTheme.colors.background)
    }
}

/// 非阻塞错误条：不清空已加载内容
struct ExploreInlineErrorBanner: View {
    let message: LocalizedStringKey
    let canRetry: Bool
    let onRetry: () -> Void
    let onDismiss: () -> Void

    var body: some View {
        HStack(alignment: .center, spacing: 10) {
            AppIcon(systemName: "exclamationmark.triangle.fill")
                .font(.system(size: 18, weight: .semibold))
                .foregroundColor(AppTheme.colors.warning)

            Text(message)
                .font(AppTheme.fonts.subtext)
                .foregroundColor(AppTheme.colors.textPrimary)
                .fixedSize(horizontal: false, vertical: true)

            Spacer(minLength: 0)

            if canRetry {
                Button(action: onRetry) {
                    Text(L10n.explore_retry)
                        .font(AppTheme.fonts.subtext.weight(.semibold))
                        .foregroundColor(AppTheme.colors.brand)
                }
                .buttonStyle(.plain)
            }

            Button(action: onDismiss) {
                AppIcon(systemName: "xmark")
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundColor(AppTheme.colors.textTertiary)
                    .frame(width: 28, height: 28)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(Text(L10n.explore_dismiss))
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
        .background(AppTheme.colors.surface2)
        .clipShape(RoundedRectangle(cornerRadius: AppTheme.layout.radiusCard, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: AppTheme.layout.radiusCard, style: .continuous)
                .strokeBorder(AppTheme.colors.border, lineWidth: AppTheme.layout.borderWidth)
        )
        .shadow(color: AppTheme.colors.overlay, radius: 12, x: 0, y: 4)
    }
}

extension ExplorePresentationError {
    var messageKey: LocalizedStringKey {
        switch self {
        case let .refresh(failure):
            return failure.localizedKey
        case let .feed(_, failure):
            return failure.localizedKey
        case let .target(failure):
            return failure.localizedKey
        }
    }

    var canRetry: Bool {
        if case .target = self { return false }
        return true
    }
}
