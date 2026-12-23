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
/// 正文摘要（≤3 行）+ 首图缩略（缺失省略）+ 发布时间；点击整行复用社区帖子详情路由。
struct CommunityPostSummaryRow: View {
    let item: ExplorePostItemViewState
    let action: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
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
            .buttonStyle(.plain)

            if let location = item.location, !location.normalized.name.isEmpty {
                CommunityPostLocationRow(location: location)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .appCardStyle()
    }
}
