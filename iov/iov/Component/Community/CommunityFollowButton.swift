//
//  CommunityFollowButton.swift
//  iov
//
//  Created by CR IOS-APP-DSN-CR-034 on 2026/12/12.
//

import SwiftUI

/// 关注 / 已关注按钮（IOS-APP-DSN-CR-034）。
///
/// 帖子卡片作者区与帖子详情作者行共用：
/// - 未关注：「关注」品牌实心；已关注：「已关注」品牌描边；
/// - 在途：loading 且禁用（防重复提交）；
/// - 仅表达服务端确认的关注态，自身不推算。
struct CommunityFollowButton: View {
    let followed: Bool
    var isBusy: Bool = false
    var minWidth: CGFloat = 56
    var height: CGFloat = 26
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            if isBusy {
                ProgressView()
                    .progressViewStyle(.circular)
                    .tint(AppTheme.colors.brand)
                    .frame(width: minWidth, height: height)
            } else {
                Text(followed ? L10n.community_user_following : L10n.community_user_follow)
                    .font(.system(size: 12, weight: .semibold))
                    .foregroundColor(followed ? AppTheme.colors.brand : AppTheme.colors.onBrand)
                    .lineLimit(1)
                    .frame(minWidth: minWidth)
                    .frame(height: height)
                    .background(followed ? Color.clear : AppTheme.colors.brand)
                    .clipShape(RoundedRectangle(cornerRadius: AppTheme.layout.radiusBadge,
                                                style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: AppTheme.layout.radiusBadge, style: .continuous)
                            .strokeBorder(AppTheme.colors.brand,
                                          lineWidth: followed ? AppTheme.layout.borderWidth : 0)
                    )
            }
        }
        .buttonStyle(.plain)
        .disabled(isBusy)
        .accessibilityLabel(Text(followed ? L10n.community_user_following : L10n.community_user_follow))
    }
}
