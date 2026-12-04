//
//  CommunityPage_Carousel.swift
//  iov
//
//  Created by hwyz_leo on 2024/9/1.
//

import SwiftUI

extension CommunityPage {
    /// CMS `BANNER_CAROUSEL`：探索页首屏焦点大图。
    /// 一张大图 + 左上角功能徽标 + 左下角标题/副标题 + 右下角胶囊指示条，
    /// 数据仍完全来自 CMS（徽标取组件标题，副标题取条目 `summary`），缺失时不占位。
    struct BannerCarousel: View {
        /// 组件标题，作为焦点卡左上角的功能徽标（如「专题 · 冰雪试驾」）
        let badgeText: String?
        let state: ExploreBannerComponentViewState
        let action: (ExploreTargetViewState) -> Void

        @State private var currentIndex = 0

        private var count: Int { state.items.count }

        var body: some View {
            if count == 0 {
                EmptyView()
            } else {
                TabView(selection: $currentIndex) {
                    ForEach(Array(state.items.enumerated()), id: \.element.id) { index, item in
                        slide(item)
                            .tag(index)
                    }
                }
                .tabViewStyle(.page(indexDisplayMode: .never))
                .frame(height: AppTheme.layout.heroHeightLarge)
                .clipShape(RoundedRectangle(cornerRadius: AppTheme.layout.radiusPanel, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: AppTheme.layout.radiusPanel, style: .continuous)
                        .strokeBorder(AppTheme.colors.border, lineWidth: AppTheme.layout.borderWidth)
                )
                .onReceive(Timer.publish(every: TimeInterval(state.intervalSeconds), on: .main, in: .common).autoconnect()) { _ in
                    guard count > 1 else { return }
                    withAnimation {
                        currentIndex = (currentIndex + 1) % count
                    }
                }
                .onChange(of: count) { newCount in
                    if currentIndex >= newCount {
                        currentIndex = 0
                    }
                }
            }
        }

        // MARK: - 单页

        private func slide(_ item: ExploreBannerItemViewState) -> some View {
            Button(action: { action(item.target) }) {
                ZStack(alignment: .bottomLeading) {
                    ExploreRemoteImage(image: item.image,
                                       height: AppTheme.layout.heroHeightLarge,
                                       cornerRadius: AppTheme.layout.radiusPanel,
                                       accessibilityLabel: item.title)

                    // 由下至上的深色渐变，保证叠加文字在任意底图上可读
                    LinearGradient(colors: [AppTheme.colors.background.opacity(0),
                                            AppTheme.colors.background.opacity(0.45),
                                            AppTheme.colors.background.opacity(0.95)],
                                   startPoint: .top,
                                   endPoint: .bottom)
                        .allowsHitTesting(false)

                    VStack(alignment: .leading, spacing: 0) {
                        if let badgeText = badgeText, !badgeText.isEmpty {
                            badge(badgeText)
                        }
                        Spacer(minLength: 0)
                        bottomContent(item)
                    }
                    .padding(12)
                    .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
                }
                .frame(height: AppTheme.layout.heroHeightLarge)
            }
            .buttonStyle(AppCardButtonStyle())
            .accessibilityElement(children: .combine)
            .accessibilityLabel(Text(item.title ?? NSLocalizedString("explore_image_unavailable", comment: "")))
            .accessibilityHint(Text(L10n.explore_open_content))
        }

        // MARK: - 徽标

        private func badge(_ text: String) -> some View {
            HStack(spacing: 6) {
                Circle()
                    .fill(AppTheme.colors.brand)
                    .frame(width: 6, height: 6)
                Text(text)
                    .font(AppTheme.fonts.subtext.weight(.semibold))
                    .tracking(0.6)
                    .foregroundColor(AppTheme.colors.brand)
                    .lineLimit(1)
            }
            .padding(.horizontal, 10)
            .padding(.vertical, 5)
            .background(AppTheme.colors.background.opacity(0.80))
            .clipShape(RoundedRectangle(cornerRadius: AppTheme.layout.radiusPanel, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: AppTheme.layout.radiusPanel, style: .continuous)
                    .strokeBorder(AppTheme.colors.brand.opacity(0.30), lineWidth: AppTheme.layout.borderWidth)
            )
        }

        // MARK: - 标题 / 副标题 / 指示条

        private func bottomContent(_ item: ExploreBannerItemViewState) -> some View {
            HStack(alignment: .bottom, spacing: 12) {
                VStack(alignment: .leading, spacing: 4) {
                    if let title = item.title, !title.isEmpty {
                        Text(title)
                            .font(AppTheme.fonts.bigTitle)
                            .foregroundColor(AppTheme.colors.textPrimary)
                            .lineLimit(2)
                            .multilineTextAlignment(.leading)
                    }
                    if let subtitle = item.subtitle, !subtitle.isEmpty {
                        Text(subtitle)
                            .font(AppTheme.fonts.subtext)
                            .foregroundColor(AppTheme.colors.textSecondary)
                            .lineLimit(1)
                    }
                }

                Spacer(minLength: AppTheme.layout.compactPadding)

                if count > 1 {
                    HStack(spacing: 6) {
                        ForEach(0..<count, id: \.self) { index in
                            AppIndicatorBar(isActive: currentIndex == index,
                                            activeWidth: 18,
                                            inactiveColor: AppTheme.colors.textSecondary.opacity(0.40),
                                            glowing: true)
                                .animation(.spring(), value: currentIndex)
                        }
                    }
                    .padding(.bottom, 6)
                }
            }
        }
    }
}
