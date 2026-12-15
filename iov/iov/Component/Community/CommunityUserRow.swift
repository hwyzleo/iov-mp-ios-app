//
//  CommunityUserRow.swift
//  iov
//
//  Created by CR IOS-APP-DSN-CR-034 on 2026/12/12.
//

import SwiftUI

/// 用户行（IOS-APP-DSN-CR-034 §42.5）：头像 + 昵称 + 行内关注操作按钮。
///
/// 「我的关注」与「我的粉丝」列表共用：
/// - 整行点击进入该用户他人主页；
/// - 操作按钮标题随服务端 `followed` 变化（已关注 / 回关），点击由调用方决定是否二次确认；
/// - 昵称缺失不伪造占位串（用统一的「未命名用户」文案），头像缺失走占位。
struct CommunityUserRow: View {
    let item: CommunityUserRefViewState
    /// 操作按钮标题；`nil` 时不渲染按钮（仅展示行）
    let buttonTitle: LocalizedStringKey?
    /// 按钮是否为主行动（回关）/次行动（已关注）样式
    var isPrimaryButton = false
    /// 按钮忙碌（请求在途）
    var isBusy = false

    let action: () -> Void
    var onTapButton: (() -> Void)?

    var body: some View {
        HStack(spacing: 12) {
            Button(action: action) {
                HStack(spacing: 12) {
                    ExploreAvatarView(url: item.avatarURL, size: 40)

                    if let nickname = item.nickname {
                        Text(nickname)
                            .font(AppTheme.fonts.body)
                            .foregroundColor(AppTheme.colors.textPrimary)
                            .lineLimit(1)
                    } else {
                        Text(L10n.explore_search_user_unnamed)
                            .font(AppTheme.fonts.body)
                            .foregroundColor(AppTheme.colors.textSecondary)
                            .lineLimit(1)
                    }

                    Spacer(minLength: 0)
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            if let buttonTitle = buttonTitle {
                Button(action: { onTapButton?() }) {
                    if isBusy {
                        ProgressView()
                            .progressViewStyle(.circular)
                            .tint(isPrimaryButton ? AppTheme.colors.onBrand : AppTheme.colors.brand)
                            .frame(width: 76, height: 32)
                    } else {
                        Text(buttonTitle)
                            .font(AppTheme.fonts.subtext.weight(.semibold))
                            .foregroundColor(isPrimaryButton ? AppTheme.colors.onBrand : AppTheme.colors.brand)
                            .lineLimit(1)
                            .frame(minWidth: 76)
                            .frame(height: 32)
                            .background(isPrimaryButton ? AppTheme.colors.brand : Color.clear)
                            .clipShape(RoundedRectangle(cornerRadius: AppTheme.layout.radiusBadge,
                                                        style: .continuous))
                            .overlay(
                                RoundedRectangle(cornerRadius: AppTheme.layout.radiusBadge,
                                                 style: .continuous)
                                    .strokeBorder(AppTheme.colors.brand,
                                                  lineWidth: isPrimaryButton ? 0 : AppTheme.layout.borderWidth)
                            )
                    }
                }
                .buttonStyle(.plain)
                .disabled(isBusy)
                .accessibilityLabel(Text(buttonTitle))
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .appCardStyle(radius: AppTheme.layout.radiusCard)
    }
}
