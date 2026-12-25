//
//  CommunityPage_Topic.swift
//  iov
//
//  Created by hwyz_leo on 2024/9/1.
//

import SwiftUI

extension CommunityPage {
    /// CMS `CARD_GRID`：ADAPTIVE_GRID / HORIZONTAL_SCROLL / IMAGE_TEXT_LIST
    struct CardGrid: View {
        let state: ExploreCardGridComponentViewState
        let action: (ExploreTargetViewState) -> Void

        var body: some View {
            if state.items.isEmpty {
                EmptyView()
            } else {
                switch state.style {
                case let .adaptiveGrid(columns):
                    adaptiveGrid(columns: columns)
                case .horizontalScroll:
                    horizontalScroll
                case .imageTextList:
                    imageTextList
                case .carousel:
                    // CAROUSEL 样式由 `CommunityPage.CardCarousel` 呈现，这里兜底不渲染
                    EmptyView()
                }
            }
        }

        /// 自适应宫格：探索页核心服务入口（正方形图片 + 图内底部标题 + 底部渐变遮罩）
        private func adaptiveGrid(columns: Int) -> some View {
            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 10), count: columns),
                      spacing: 10) {
                ForEach(state.items) { item in
                    Button(action: { action(item.target) }) {
                        ExploreRemoteImage(image: item.cover,
                                           height: nil,
                                           aspectRatio: 1,
                                           cornerRadius: AppTheme.layout.radiusMedia,
                                           accessibilityLabel: item.name)
                            .overlay(alignment: .bottom) {
                                if let name = item.name, !name.isEmpty {
                                    adaptiveGridTitle(name)
                                }
                            }
                            // 遮罩重贴一次圆角，避免渐变方角溢出图片圆角
                            .clipShape(RoundedRectangle(cornerRadius: AppTheme.layout.radiusMedia, style: .continuous))
                    }
                    .buttonStyle(AppCardButtonStyle())
                    .accessibilityElement(children: .combine)
                }
            }
        }

        /// 宫格图内标题：贴图底部居中单行白字，自带自下而上的黑色渐变遮罩保证对比度
        private func adaptiveGridTitle(_ name: String) -> some View {
            Text(name)
                .font(AppTheme.fonts.subtext.weight(.semibold))
                .foregroundColor(AppTheme.colors.textPrimary)
                .multilineTextAlignment(.center)
                .lineLimit(1)
                .minimumScaleFactor(0.75)
                .padding(.horizontal, 4)
                .padding(.top, AppTheme.layout.compactPadding)
                .padding(.bottom, 6)
                .frame(maxWidth: .infinity)
                .background(
                    LinearGradient(colors: [Color.black.opacity(0), AppTheme.colors.maskOpaque],
                                   startPoint: .top,
                                   endPoint: .bottom)
                )
        }

        private var horizontalScroll: some View {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 12) {
                    ForEach(state.items) { item in
                        Button(action: { action(item.target) }) {
                            VStack(alignment: .center, spacing: 8) {
                                ExploreRemoteImage(image: item.cover,
                                                   height: 120,
                                                   cornerRadius: AppTheme.layout.radiusMedia,
                                                   accessibilityLabel: item.name)
                                    .frame(width: 134)
                                if let name = item.name, !name.isEmpty {
                                    Text(name)
                                        .font(AppTheme.fonts.subtext.weight(.medium))
                                        .foregroundColor(AppTheme.colors.textPrimary)
                                        .multilineTextAlignment(.center)
                                        .lineLimit(2)
                                        .frame(maxWidth: .infinity)
                                }
                            }
                            .frame(width: 134)
                            .appSurface(radius: AppTheme.layout.radiusCard,
                                        padding: AppTheme.layout.compactPadding)
                            .contentShape(RoundedRectangle(cornerRadius: AppTheme.layout.radiusCard,
                                                           style: .continuous))
                        }
                        .buttonStyle(AppCardButtonStyle())
                    }
                }
            }
        }

        private var imageTextList: some View {
            VStack(spacing: 12) {
                ForEach(state.items) { item in
                    Button(action: { action(item.target) }) {
                        HStack(alignment: .center, spacing: 12) {
                            ExploreRemoteImage(image: item.cover,
                                               height: nil,
                                               aspectRatio: 1,
                                               cornerRadius: AppTheme.layout.radiusMedia,
                                               accessibilityLabel: item.name)
                                .frame(width: 80)
                            VStack(alignment: .leading, spacing: 6) {
                                if let name = item.name, !name.isEmpty {
                                    Text(name)
                                        .font(AppTheme.fonts.subtext.weight(.medium))
                                        .foregroundColor(AppTheme.colors.textPrimary)
                                        .lineLimit(2)
                                }
                                if let summary = item.summary, !summary.isEmpty {
                                    Text(summary)
                                        .font(AppTheme.fonts.subtext)
                                        .foregroundColor(AppTheme.colors.textSecondary)
                                        .lineLimit(2)
                                }
                            }
                            Spacer(minLength: 0)
                            AppIcon(systemName: "chevron.right")
                                .font(.system(size: 12, weight: .semibold))
                                .foregroundColor(AppTheme.colors.textTertiary)
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .appSurface(radius: AppTheme.layout.radiusCard, padding: 12)
                        .contentShape(RoundedRectangle(cornerRadius: AppTheme.layout.radiusCard,
                                                       style: .continuous))
                    }
                    .buttonStyle(AppCardButtonStyle())
                }
            }
        }
    }
}

#if DEBUG
struct CommunityPage_CardGrid_Previews: PreviewProvider {

    private static func item(_ id: String, _ name: String) -> ExploreCardItemViewState {
        ExploreCardItemViewState(
            id: id,
            cardId: id,
            revisionId: "rev-\(id)",
            name: name,
            summary: "卡片摘要",
            cover: ExploreImageViewState(url: nil, width: nil, height: nil, mime: nil, size: nil),
            images: [],
            imageCount: 0,
            imageLayout: nil,
            target: .invalid
        )
    }

    static var previews: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 24) {
                CommunityPage.CardGrid(
                    state: ExploreCardGridComponentViewState(
                        style: .adaptiveGrid(columns: 4),
                        intervalSeconds: 5,
                        items: (1...4).map { item("a\($0)", "自适应 \($0)") }
                    ),
                    action: { _ in }
                )
                CommunityPage.CardGrid(
                    state: ExploreCardGridComponentViewState(
                        style: .horizontalScroll,
                        intervalSeconds: 5,
                        items: (1...3).map { item("h\($0)", "横向 \($0)") }
                    ),
                    action: { _ in }
                )
                CommunityPage.CardGrid(
                    state: ExploreCardGridComponentViewState(
                        style: .imageTextList,
                        intervalSeconds: 5,
                        items: (1...2).map { item("l\($0)", "图文行 \($0)") }
                    ),
                    action: { _ in }
                )
            }
            .padding()
        }
        .background(AppTheme.colors.background)
        .preferredColorScheme(.dark)
        .environment(\.sizeCategory, .accessibilityExtraLarge)
    }
}
#endif
