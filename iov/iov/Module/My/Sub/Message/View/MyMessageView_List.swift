//
//  MyMessageView_List.swift
//  iov
//
//  Created by hwyz_leo on 2024/9/1.
//  Updated by CR IOS-APP-DSN-CR-022 on 2026/12/05.
//

import SwiftUI

extension MyMessageView {

    /// 消息行：未读点 + 分类 + 时间 + 标题 + 摘要
    struct Row: View {
        let item: MessageItem
        let isBusy: Bool
        var onTap: () -> Void

        var body: some View {
            Button(action: onTap) {
                HStack(alignment: .top, spacing: 10) {
                    Circle()
                        .fill(item.read ? Color.clear : AppTheme.colors.brand)
                        .frame(width: 8, height: 8)
                        .padding(.top, 6)
                        .accessibilityHidden(true)

                    VStack(alignment: .leading, spacing: 6) {
                        HStack(spacing: 8) {
                            if !item.categoryName.isEmpty {
                                Text(item.categoryName)
                                    .font(.system(size: 11))
                                    .foregroundColor(AppTheme.colors.brand)
                                    .padding(.horizontal, 8)
                                    .padding(.vertical, 2)
                                    .background(AppTheme.colors.surface2)
                                    .cornerRadius(AppTheme.layout.radiusBadge)
                            }
                            Spacer(minLength: 0)
                            Text(MessagePresenter.timeText(item.publishDate))
                                .font(.system(size: 11))
                                .foregroundColor(AppTheme.colors.textTertiary)
                        }

                        Text(item.title)
                            .font(.system(size: 15, weight: item.read ? .regular : .semibold))
                            .foregroundColor(AppTheme.colors.textPrimary)
                            .lineLimit(2)
                            .multilineTextAlignment(.leading)
                            .frame(maxWidth: .infinity, alignment: .leading)

                        let preview = MessagePresenter.preview(item.content)
                        if !preview.isEmpty {
                            Text(preview)
                                .font(AppTheme.fonts.subtext)
                                .foregroundColor(AppTheme.colors.textSecondary)
                                .lineLimit(2)
                                .multilineTextAlignment(.leading)
                                .frame(maxWidth: .infinity, alignment: .leading)
                        }
                    }

                    if isBusy {
                        ProgressView()
                            .progressViewStyle(.circular)
                            .tint(AppTheme.colors.brand)
                    } else {
                        AppIcon(systemName: "chevron.right")
                            .font(.system(size: 11))
                            .foregroundColor(AppTheme.colors.textTertiary)
                    }
                }
                .padding(AppTheme.layout.cardPadding)
                .frame(maxWidth: .infinity, alignment: .leading)
                .background(AppTheme.colors.surface1)
                .cornerRadius(AppTheme.layout.radiusCard)
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
            .disabled(isBusy)
        }
    }

    /// 加载更多尾部（按 nextCursor 触发，加载中显示菊花）
    struct LoadMoreFooter: View {
        let isLoading: Bool

        var body: some View {
            HStack {
                Spacer()
                if isLoading {
                    ProgressView().tint(AppTheme.colors.brand)
                } else {
                    Text(LocalizedStringKey("message_load_more"))
                        .font(AppTheme.fonts.subtext)
                        .foregroundColor(AppTheme.colors.textTertiary)
                }
                Spacer()
            }
            .padding(.vertical, 12)
        }
    }
}
