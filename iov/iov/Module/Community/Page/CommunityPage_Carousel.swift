//
//  CommunityPage_Carousel.swift
//  iov
//
//  Created by hwyz_leo on 2024/9/1.
//

import SwiftUI

extension CommunityPage {
    /// CMS `CARD_GRID` style=CAROUSEL：探索页首屏焦点大图。
    /// 只显示图片（不叠加标题 / 副标题 / 徽标，避免图片被压暗）；多图时底部居中显示指示条。
    struct CardCarousel: View {
        let state: ExploreCardGridComponentViewState
        let action: (ExploreTargetViewState) -> Void

        @State private var currentIndex = 0

        private var count: Int { state.items.count }

        var body: some View {
            if count == 0 {
                EmptyView()
            } else {
                // 焦点大图改为 1:1（高度 = 宽度），随外层可用宽度自适应
                GeometryReader { proxy in
                    let side = proxy.size.width
                    TabView(selection: $currentIndex) {
                        ForEach(Array(state.items.enumerated()), id: \.element.id) { index, item in
                            slide(item, side: side)
                                .tag(index)
                        }
                    }
                    .tabViewStyle(.page(indexDisplayMode: .never))
                    .frame(width: side, height: side)
                    .clipShape(RoundedRectangle(cornerRadius: AppTheme.layout.radiusMedia, style: .continuous))
                    .overlay(
                        RoundedRectangle(cornerRadius: AppTheme.layout.radiusMedia, style: .continuous)
                            .strokeBorder(AppTheme.colors.border, lineWidth: AppTheme.layout.borderWidth)
                    )
                }
                .aspectRatio(1, contentMode: .fit)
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

        /// 只显示图片：不叠加标题、副标题、徽标与底部渐隐，避免图片被压暗
        private func slide(_ item: ExploreCardItemViewState, side: CGFloat) -> some View {
            Button(action: { action(item.target) }) {
                ZStack {
                    ExploreRemoteImage(image: item.cover,
                                       height: side,
                                       cornerRadius: AppTheme.layout.radiusMedia,
                                       accessibilityLabel: item.name)

                    if count > 1 {
                        indicators
                            .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .bottom)
                            .padding(.bottom, 12)
                    }
                }
                .frame(height: side)
            }
            .buttonStyle(AppCardButtonStyle())
            .accessibilityElement(children: .combine)
            .accessibilityLabel(Text(item.name ?? NSLocalizedString("explore_image_unavailable", comment: "")))
            .accessibilityHint(Text(L10n.explore_open_content))
        }

        // MARK: - 指示条（底部居中）

        private var indicators: some View {
            HStack(spacing: 6) {
                ForEach(0..<count, id: \.self) { index in
                    AppIndicatorBar(isActive: currentIndex == index,
                                    activeWidth: 18,
                                    inactiveColor: AppTheme.colors.textPrimary.opacity(0.40),
                                    glowing: true)
                        .animation(.spring(), value: currentIndex)
                }
            }
        }
    }
}
