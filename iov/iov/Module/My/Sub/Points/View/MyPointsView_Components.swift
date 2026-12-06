//
//  MyPointsView_Components.swift
//  iov
//
//  Created by CR IOS-APP-DSN-CR-024 on 2026/12/06.
//

import SwiftUI

extension MyPointsView {

    /// 首屏加载
    struct LoadingView: View {
        var body: some View {
            ProgressView()
                .progressViewStyle(.circular)
                .tint(AppTheme.colors.brand)
                .scaleEffect(1.6)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 48)
        }
    }

    /// 首屏可重试错误态
    struct ErrorState: View {
        let failure: PointsError
        var retry: (() -> Void)?

        var body: some View {
            VStack(spacing: 14) {
                Text(LocalizedStringKey(failure.messageKey))
                    .font(AppTheme.fonts.body)
                    .foregroundColor(AppTheme.colors.textSecondary)
                    .multilineTextAlignment(.center)
                if let retry = retry, failure.isRetryable {
                    Button(action: retry) {
                        Text(LocalizedStringKey("points_retry"))
                            .font(AppTheme.fonts.body)
                            .foregroundColor(AppTheme.colors.brand)
                            .padding(.horizontal, 20)
                            .padding(.vertical, 8)
                            .overlay(
                                RoundedRectangle(cornerRadius: AppTheme.layout.radiusCard)
                                    .stroke(AppTheme.colors.brand, lineWidth: 1)
                            )
                    }
                    .buttonStyle(.plain)
                }
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 48)
            .padding(.horizontal, AppTheme.layout.margin)
        }
    }

    /// 账户不存在（107005）：按 0 积分展示，不伪造任务 / 流水
    struct EmptyHint: View {
        var body: some View {
            VStack(spacing: 10) {
                AppIcon(systemName: "diamond")
                    .font(.system(size: 30))
                    .foregroundColor(AppTheme.colors.textTertiary)
                Text(LocalizedStringKey("points_account_empty"))
                    .font(AppTheme.fonts.body)
                    .foregroundColor(AppTheme.colors.textSecondary)
                    .multilineTextAlignment(.center)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 32)
            .appCardStyle()
        }
    }

    /// 累计指标
    struct Metric: View {
        let titleKey: String
        let value: String

        var body: some View {
            VStack(spacing: 6) {
                Text(value)
                    .font(.system(size: 18, weight: .semibold))
                    .foregroundColor(AppTheme.colors.textPrimary)
                Text(LocalizedStringKey(titleKey))
                    .font(AppTheme.fonts.subtext)
                    .foregroundColor(AppTheme.colors.textSecondary)
            }
            .frame(maxWidth: .infinity)
        }
    }

    /// 账户状态徽标（ENABLED / FROZEN；未知状态不展示）
    struct StatusBadge: View {
        let titleKey: String

        var body: some View {
            Text(LocalizedStringKey(titleKey))
                .font(.system(size: 11, weight: .medium))
                .foregroundColor(AppTheme.colors.brand)
                .padding(.horizontal, 10)
                .padding(.vertical, 3)
                .background(AppTheme.colors.fillEmphasis)
                .cornerRadius(AppTheme.layout.radiusBadge)
        }
    }
}
