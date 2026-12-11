//
//  CommunityToastView.swift
//  iov
//
//  Created by CR IOS-APP-DSN-CR-032 on 2026/12/11.
//

import SwiftUI

/// 社区域轻量成功提示（发帖成功 / 帖子已删除）。
///
/// 只做展示：出现与消失由调用方控制（页面内展示约 1 秒后关闭页面），不持有计时器。
struct CommunityToastView: View {

    let message: LocalizedStringKey
    var icon: String = "checkmark.circle.fill"

    var body: some View {
        HStack(spacing: 8) {
            AppIcon(systemName: icon, size: 16, tint: AppTheme.colors.electric)
            Text(message)
                .font(AppTheme.fonts.body)
                .foregroundColor(AppTheme.colors.textPrimary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
        .background(AppTheme.colors.surface3)
        .clipShape(RoundedRectangle(cornerRadius: AppTheme.layout.radiusCard, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: AppTheme.layout.radiusCard, style: .continuous)
                .strokeBorder(AppTheme.colors.border, lineWidth: AppTheme.layout.borderWidth)
        )
        .shadow(color: AppTheme.colors.shadow, radius: 12, y: 6)
        .accessibilityAddTraits(.isStaticText)
    }
}
