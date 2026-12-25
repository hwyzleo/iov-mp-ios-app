//
//  CommunityPostSummaryRow.swift
//  iov
//
//  Created by CR IOS-APP-DSN-CR-034 on 2026/12/12.
//

import SwiftUI
import Kingfisher

/// 帖子摘要行（IOS-APP-DSN-CR-034 §42.5：复用既有帖子卡片行）。
///
/// 「我发布的帖子」与「他人主页帖子列表」共用同一行：
/// 正文摘要（≤3 行）+ 首图缩略（缺失省略）+ 发布时间；点击整卡复用社区帖子详情路由。
/// 地点行为独立按钮（打开地图），不得嵌套在外层 Button label 内；外层卡片用
/// `onTapGesture` 补充内边距/空白命中，内层 Button 子控件优先消费自身点击。
struct CommunityPostSummaryRow: View {
    let item: ExplorePostItemViewState
    let action: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            // 内容区独立 Button（与地点行是兄弟节点，避免 Button 嵌套）
            Button(action: action) {
                HStack(alignment: .top, spacing: 12) {
                    VStack(alignment: .leading, spacing: 8) {
                        if let content = item.content, !content.isEmpty {
                            Text(content)
                                .font(AppTheme.fonts.body)
                                .foregroundColor(AppTheme.colors.textPrimary)
                                .lineLimit(3)
                                .multilineTextAlignment(.leading)
                                .fixedSize(horizontal: false, vertical: true)
                        }

                        if let createdAt = item.createdAt {
                            Text(CommunityDateFormatter.string(from: createdAt))
                                .font(.system(size: 11))
                                .monospacedDigit()
                                .foregroundColor(AppTheme.colors.textTertiary)
                                .lineLimit(1)
                        }
                    }

                    Spacer(minLength: 0)

                    if let url = item.cover?.url {
                        KFImage(url)
                            .placeholder { AppTheme.colors.surface2 }
                            .resizable()
                            .aspectRatio(contentMode: .fill)
                            .frame(width: 84, height: 84)
                            .clipShape(RoundedRectangle(cornerRadius: AppTheme.layout.radiusBadge,
                                                        style: .continuous))
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .contentShape(Rectangle())
            }
            .buttonStyle(AppCardButtonStyle())
            .accessibilityHint(Text(L10n.community_open_post))

            if let location = item.location, !location.normalized.name.isEmpty {
                CommunityPostLocationRow(location: location)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .appCardStyle()
        .contentShape(RoundedRectangle(cornerRadius: AppTheme.layout.radiusCard,
                                       style: .continuous))
        // 仅补充卡片内边距/空白区域命中；内容区与地点行 Button 命中时优先响应子控件
        .onTapGesture { action() }
        .accessibilityElement(children: .contain)
    }
}
