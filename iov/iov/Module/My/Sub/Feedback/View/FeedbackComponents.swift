//
//  FeedbackComponents.swift
//  iov
//
//  Created by CR IOS-APP-DSN-CR-046 on 2026/12/29.
//

import Kingfisher
import SwiftUI

// MARK: - 状态标签

struct FeedbackStatusBadge: View {
    let status: FeedbackStatus

    var body: some View {
        Text(LocalizedStringKey(FeedbackViewStateMapper.statusTitleKey(status)))
            .font(.system(size: 11, weight: .semibold))
            .foregroundColor(foreground)
            .padding(.horizontal, 8)
            .padding(.vertical, 4)
            .background(background)
            .clipShape(RoundedRectangle(cornerRadius: AppTheme.layout.radiusBadge, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: AppTheme.layout.radiusBadge, style: .continuous)
                    .strokeBorder(AppTheme.colors.border, lineWidth: AppTheme.layout.borderWidth)
            )
    }

    private var background: Color {
        switch FeedbackViewStateMapper.statusTone(status) {
        case .info: return AppTheme.colors.fuel.opacity(0.14)
        case .warning: return AppTheme.colors.warning.opacity(0.14)
        case .success: return AppTheme.colors.electric.opacity(0.14)
        case .muted: return AppTheme.colors.fillSubtle
        }
    }

    private var foreground: Color {
        switch FeedbackViewStateMapper.statusTone(status) {
        case .info: return AppTheme.colors.fuel
        case .warning: return AppTheme.colors.warning
        case .success: return AppTheme.colors.electric
        case .muted: return AppTheme.colors.textTertiary
        }
    }
}

// MARK: - 提示条（动态文案）

struct FeedbackMessageBanner: View {
    let text: String
    let onDismiss: () -> Void

    var body: some View {
        HStack(alignment: .center, spacing: 10) {
            AppIcon(systemName: "exclamationmark.triangle.fill", size: 16, tint: AppTheme.colors.warning)
            Text(text)
                .font(AppTheme.fonts.subtext)
                .foregroundColor(AppTheme.colors.textPrimary)
                .fixedSize(horizontal: false, vertical: true)
            Spacer(minLength: 0)
            Button(action: onDismiss) {
                AppIcon(systemName: "xmark", size: 12, tint: AppTheme.colors.textTertiary)
                    .frame(width: 28, height: 28)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .accessibilityLabel(Text(LocalizedStringKey("feedback_dismiss")))
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
        .background(AppTheme.colors.surface2)
        .clipShape(RoundedRectangle(cornerRadius: AppTheme.layout.radiusCard, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: AppTheme.layout.radiusCard, style: .continuous)
                .strokeBorder(AppTheme.colors.border, lineWidth: AppTheme.layout.borderWidth)
        )
    }
}

// MARK: - 轻提示

struct FeedbackToastView: View {
    let message: String

    var body: some View {
        Text(message)
            .font(AppTheme.fonts.subtext.weight(.semibold))
            .foregroundColor(AppTheme.colors.textPrimary)
            .multilineTextAlignment(.center)
            .padding(.horizontal, 16)
            .padding(.vertical, 10)
            .background(AppTheme.colors.maskOpaque)
            .clipShape(RoundedRectangle(cornerRadius: AppTheme.layout.radiusCard, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: AppTheme.layout.radiusCard, style: .continuous)
                    .strokeBorder(AppTheme.colors.border, lineWidth: AppTheme.layout.borderWidth)
            )
            .shadow(color: AppTheme.colors.shadow, radius: 12, x: 0, y: 4)
    }
}

// MARK: - 主按钮

struct FeedbackPrimaryButton: View {
    let titleKey: String
    let isEnabled: Bool
    var isLoading: Bool = false
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            Group {
                if isLoading {
                    ProgressView()
                        .progressViewStyle(.circular)
                        .tint(AppTheme.colors.onBrand)
                } else {
                    Text(LocalizedStringKey(titleKey))
                        .font(AppTheme.fonts.body.weight(.semibold))
                        .foregroundColor(AppTheme.colors.onBrand)
                }
            }
            .frame(maxWidth: .infinity)
            .frame(minHeight: AppTheme.layout.minTouchTarget)
            .background(AppTheme.colors.brand)
            .clipShape(RoundedRectangle(cornerRadius: AppTheme.layout.radiusCard, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: AppTheme.layout.radiusCard, style: .continuous)
                    .strokeBorder(AppTheme.colors.border, lineWidth: AppTheme.layout.borderWidth)
            )
        }
        .buttonStyle(.plain)
        .disabled(!isEnabled)
        .opacity(isEnabled ? 1 : 0.45)
    }
}

// MARK: - 加载更多

struct FeedbackLoadMoreFooter: View {
    let isLoading: Bool

    var body: some View {
        HStack {
            Spacer()
            if isLoading {
                ProgressView().tint(AppTheme.colors.brand)
            } else {
                Text(LocalizedStringKey("feedback_load_more"))
                    .font(AppTheme.fonts.subtext)
                    .foregroundColor(AppTheme.colors.textTertiary)
            }
            Spacer()
        }
        .padding(.vertical, 12)
    }
}

// MARK: - 表单截图全屏预览

struct FeedbackImagePreviewView: View {
    let image: UIImage?
    let onClose: () -> Void

    var body: some View {
        ZStack {
            AppTheme.colors.background.ignoresSafeArea()
            if let image = image {
                Image(uiImage: image)
                    .resizable()
                    .scaledToFit()
                    .padding(AppTheme.layout.margin)
            } else {
                Text(LocalizedStringKey("feedback_image_error_unsupported"))
                    .font(AppTheme.fonts.body)
                    .foregroundColor(AppTheme.colors.textSecondary)
            }
            VStack {
                HStack {
                    Spacer()
                    Button(action: onClose) {
                        AppIcon(systemName: "xmark", size: 16, tint: AppTheme.colors.textPrimary)
                            .frame(width: 44, height: 44)
                            .background(AppTheme.colors.surface2)
                            .clipShape(Circle())
                            .overlay(
                                Circle().strokeBorder(AppTheme.colors.border, lineWidth: AppTheme.layout.borderWidth)
                            )
                    }
                    .buttonStyle(.plain)
                    .accessibilityLabel(Text(LocalizedStringKey("feedback_image_preview_close")))
                }
                .padding(AppTheme.layout.margin)
                Spacer()
            }
        }
    }
}

// MARK: - 详情远程图片（签名 URL 仅内存缓存，失败可重试）

struct FeedbackRemoteImageView: View {
    let image: FeedbackImageDTO

    @State private var failed = false
    @State private var retryToken = 0

    var body: some View {
        ZStack {
            if let url = image.imageURL {
                KFImage(url)
                    .cacheMemoryOnly()
                    .fade(duration: 0.15)
                    .onFailure { _ in failed = true }
                    .onSuccess { _ in failed = false }
                    .resizable()
                    .scaledToFill()
                if failed {
                    failureOverlay
                }
            } else {
                failureOverlay
            }
        }
        .aspectRatio(1, contentMode: .fit)
        .background(AppTheme.colors.surface2)
        .clipShape(RoundedRectangle(cornerRadius: AppTheme.layout.radiusMedia, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: AppTheme.layout.radiusMedia, style: .continuous)
                .strokeBorder(AppTheme.colors.border, lineWidth: AppTheme.layout.borderWidth)
        )
        .id(retryToken)
    }

    private var failureOverlay: some View {
        Button(action: {
            failed = false
            retryToken += 1
        }) {
            VStack(spacing: 6) {
                AppIcon(systemName: "arrow.clockwise", size: 18, tint: AppTheme.colors.textSecondary)
                Text(LocalizedStringKey("feedback_detail_image_load_failed"))
                    .font(.system(size: 11))
                    .foregroundColor(AppTheme.colors.textSecondary)
                    .multilineTextAlignment(.center)
            }
            .padding(6)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

// MARK: - 字段行

struct FeedbackFieldRow: View {
    let titleKey: String
    let value: String

    var body: some View {
        HStack(alignment: .top, spacing: 12) {
            Text(LocalizedStringKey(titleKey))
                .font(AppTheme.fonts.subtext)
                .foregroundColor(AppTheme.colors.textTertiary)
            Spacer(minLength: 8)
            Text(value)
                .font(AppTheme.fonts.subtext)
                .foregroundColor(AppTheme.colors.textPrimary)
                .multilineTextAlignment(.trailing)
                .fixedSize(horizontal: false, vertical: true)
        }
    }
}
