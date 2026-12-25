//
//  TestDriveComponents.swift
//  iov
//
//  Created by CR IOS-APP-DSN-CR-043 on 2026/12/24.
//

import SwiftUI

// MARK: - 状态标签

struct TestDriveStatusBadge: View {
    let textKey: String
    let tone: CrmStatusTone

    var body: some View {
        Text(LocalizedStringKey(textKey))
            .font(.system(size: 11, weight: .semibold))
            .foregroundColor(foreground)
            .padding(.horizontal, 8)
            .padding(.vertical, 3)
            .background(AppTheme.colors.fillSubtle)
            .clipShape(RoundedRectangle(cornerRadius: AppTheme.layout.radiusBadge, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: AppTheme.layout.radiusBadge, style: .continuous)
                    .strokeBorder(AppTheme.colors.border, lineWidth: AppTheme.layout.borderWidth)
            )
    }

    private var foreground: Color {
        switch tone {
        case .success: return AppTheme.colors.electric
        case .warning: return AppTheme.colors.warning
        case .danger: return AppTheme.colors.danger
        case .neutral: return AppTheme.colors.textSecondary
        case .muted: return AppTheme.colors.textTertiary
        }
    }
}

// MARK: - 非阻塞错误条

struct TestDriveErrorBanner: View {
    let failure: CrmFailure
    var dismiss: () -> Void

    var body: some View {
        HStack(alignment: .top, spacing: 8) {
            AppIcon(systemName: "exclamationmark.triangle.fill")
                .foregroundColor(AppTheme.colors.warning)
            Text(failure.messageText)
                .font(AppTheme.fonts.subtext)
                .foregroundColor(AppTheme.colors.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
            Button(action: dismiss) {
                AppIcon(systemName: "xmark")
                    .font(.system(size: 11, weight: .bold))
                    .foregroundColor(AppTheme.colors.textTertiary)
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .background(AppTheme.colors.surface1)
        .clipShape(RoundedRectangle(cornerRadius: AppTheme.layout.radiusBadge, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: AppTheme.layout.radiusBadge, style: .continuous)
                .strokeBorder(AppTheme.colors.border, lineWidth: AppTheme.layout.borderWidth)
        )
        .padding(.horizontal, AppTheme.layout.margin)
    }
}

// MARK: - 主行动键

struct TestDrivePrimaryButton: View {
    let titleKey: String
    var isEnabled: Bool = true
    var isLoading: Bool = false
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 8) {
                if isLoading {
                    ProgressView()
                        .progressViewStyle(.circular)
                        .tint(AppTheme.colors.onBrand)
                        .scaleEffect(0.85)
                }
                Text(LocalizedStringKey(titleKey))
                    .font(AppTheme.fonts.body.weight(.semibold))
                    .foregroundColor(isEnabled ? AppTheme.colors.onBrand : AppTheme.colors.textTertiary)
            }
            .frame(maxWidth: .infinity)
            .frame(minHeight: AppTheme.layout.minTouchTarget)
            .background(isEnabled ? AppTheme.colors.brand : AppTheme.colors.surface2)
            .clipShape(RoundedRectangle(cornerRadius: AppTheme.layout.radiusCard, style: .continuous))
        }
        .buttonStyle(.plain)
        .disabled(!isEnabled || isLoading)
        .opacity(!isEnabled || isLoading ? 0.7 : 1)
    }
}

// MARK: - 字段行

struct TestDriveFieldRow: View {
    let titleKey: String
    let value: String
    var valueColor: Color = AppTheme.colors.textPrimary

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Text(LocalizedStringKey(titleKey))
                .font(AppTheme.fonts.subtext)
                .foregroundColor(AppTheme.colors.textTertiary)
            Spacer(minLength: 12)
            Text(value)
                .font(AppTheme.fonts.subtext)
                .foregroundColor(valueColor)
                .multilineTextAlignment(.trailing)
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}
