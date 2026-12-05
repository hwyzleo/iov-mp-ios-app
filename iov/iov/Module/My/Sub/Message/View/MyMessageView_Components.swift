//
//  MyMessageView_Components.swift
//  iov
//
//  Created by CR IOS-APP-DSN-CR-022 on 2026/12/05.
//

import SwiftUI

extension MyMessageView {

    /// 分类胶囊（服务端顺序；「全部」为客户端筛选入口）
    struct Chip: View {
        let chip: MyMessageTypes.Model.CategoryChip
        let selected: Bool
        var action: () -> Void

        var body: some View {
            Button(action: action) {
                HStack(spacing: 4) {
                    if chip.isAll {
                        Text(LocalizedStringKey("message_all"))
                    } else {
                        Text(chip.title)
                    }
                    if chip.unreadCount > 0 {
                        Text(chip.unreadCount > 99 ? "99+" : "\(chip.unreadCount)")
                            .font(.system(size: 10, weight: .semibold))
                            .foregroundColor(selected ? AppTheme.colors.brand : AppTheme.colors.onBrand)
                            .padding(.horizontal, 5)
                            .padding(.vertical, 1)
                            .background(selected ? AppTheme.colors.fillEmphasis : AppTheme.colors.brand)
                            .cornerRadius(AppTheme.layout.radiusBadge)
                    }
                }
                .font(.system(size: 12))
                .foregroundColor(selected ? AppTheme.colors.brand : AppTheme.colors.textSecondary)
                .padding(.horizontal, 12)
                .padding(.vertical, 6)
                .background(selected ? AppTheme.colors.fillEmphasis : AppTheme.colors.surface1)
                .cornerRadius(AppTheme.layout.radiusCard)
                .overlay(
                    RoundedRectangle(cornerRadius: AppTheme.layout.radiusCard)
                        .stroke(selected ? AppTheme.colors.brand : Color.clear, lineWidth: 1)
                )
            }
            .buttonStyle(.plain)
        }
    }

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
        let failure: MessageError
        var retry: (() -> Void)?

        var body: some View {
            VStack(spacing: 14) {
                Text(LocalizedStringKey(failure.messageKey))
                    .font(AppTheme.fonts.body)
                    .foregroundColor(AppTheme.colors.textSecondary)
                    .multilineTextAlignment(.center)
                if let retry = retry, failure.isRetryable {
                    Button(action: retry) {
                        Text(LocalizedStringKey("message_retry"))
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

    /// 非阻塞错误条（已有内容时保留列表）
    struct ErrorBanner: View {
        let failure: MessageError
        var dismiss: () -> Void

        var body: some View {
            HStack(spacing: 8) {
                AppIcon(systemName: "exclamationmark.circle")
                    .foregroundColor(AppTheme.colors.brand)
                Text(LocalizedStringKey(failure.messageKey))
                    .font(AppTheme.fonts.subtext)
                    .foregroundColor(AppTheme.colors.textSecondary)
                    .lineLimit(2)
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
            .cornerRadius(AppTheme.layout.radiusBadge)
            .padding(.horizontal, AppTheme.layout.margin)
        }
    }

    /// 空态（服务端返回空列表，不伪造消息）
    struct EmptyState: View {
        var body: some View {
            VStack(spacing: 12) {
                AppIcon(systemName: "bell")
                    .font(.system(size: 34))
                    .foregroundColor(AppTheme.colors.textTertiary)
                Text(LocalizedStringKey("message_empty"))
                    .font(AppTheme.fonts.body)
                    .foregroundColor(AppTheme.colors.textSecondary)
            }
            .frame(maxWidth: .infinity)
            .padding(.vertical, 48)
        }
    }

    /// 未登录门禁（零请求；用户可主动重新登录）
    struct LoginRequired: View {
        var login: () -> Void

        var body: some View {
            VStack(spacing: 14) {
                AppIcon(systemName: "person.crop.circle.badge.exclamationmark")
                    .font(.system(size: 34))
                    .foregroundColor(AppTheme.colors.textTertiary)
                Text(LocalizedStringKey("message_login_required"))
                    .font(AppTheme.fonts.body)
                    .foregroundColor(AppTheme.colors.textSecondary)
                    .multilineTextAlignment(.center)
                Button(action: login) {
                    Text(LocalizedStringKey("login_register"))
                        .font(AppTheme.fonts.body)
                        .foregroundColor(AppTheme.colors.onBrand)
                        .padding(.horizontal, 24)
                        .padding(.vertical, 10)
                        .background(AppTheme.colors.brand)
                        .cornerRadius(AppTheme.layout.radiusCard)
                }
                .buttonStyle(.plain)
            }
            .frame(maxWidth: .infinity)
            .padding(.horizontal, AppTheme.layout.margin)
        }
    }

    /// 轻提示（自动消失；`read-all` 展示服务端影响行数）
    struct ToastView: View {
        let toast: MyMessageTypes.Model.Toast

        var body: some View {
            Group {
                if let count = toast.count {
                    Text(String(format: NSLocalizedString(toast.messageKey, comment: ""), count))
                } else {
                    Text(LocalizedStringKey(toast.messageKey))
                }
            }
            .font(AppTheme.fonts.body)
            .foregroundColor(AppTheme.colors.textPrimary)
            .padding(.horizontal, 16)
            .padding(.vertical, 10)
            .background(AppTheme.colors.maskOpaque)
            .cornerRadius(AppTheme.layout.radiusCard)
        }
    }
}
