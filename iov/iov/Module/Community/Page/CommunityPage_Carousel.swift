//
//  CommunityPage_Carousel.swift
//  iov
//
//  Created by hwyz_leo on 2024/9/1.
//

import SwiftUI

extension CommunityPage {
    /// CMS `BANNER_CAROUSEL`
    struct BannerCarousel: View {
        let state: ExploreBannerComponentViewState
        let action: (ExploreTargetViewState) -> Void

        @State private var currentIndex = 0

        private var count: Int { state.items.count }

        var body: some View {
            if count == 0 {
                EmptyView()
            } else {
                VStack(spacing: 12) {
                    ZStack(alignment: .bottomLeading) {
                        TabView(selection: $currentIndex) {
                            ForEach(Array(state.items.enumerated()), id: \.element.id) { index, item in
                                Button(action: { action(item.target) }) {
                                    ZStack(alignment: .bottomLeading) {
                                        ExploreRemoteImage(image: item.image,
                                                           height: AppTheme.layout.heroHeight,
                                                           cornerRadius: AppTheme.layout.radiusPanel,
                                                           accessibilityLabel: item.title)

                                        LinearGradient(
                                            gradient: Gradient(colors: [.clear, AppTheme.colors.mask]),
                                            startPoint: .top,
                                            endPoint: .bottom
                                        )
                                        .clipShape(RoundedRectangle(cornerRadius: AppTheme.layout.radiusPanel, style: .continuous))
                                        .allowsHitTesting(false)

                                        if let title = item.title, !title.isEmpty {
                                            Text(title)
                                                .font(AppTheme.fonts.title1)
                                                .foregroundColor(AppTheme.colors.textPrimary)
                                                .lineLimit(2)
                                                .padding(16)
                                                .padding(.bottom, 10)
                                        }
                                    }
                                }
                                .buttonStyle(AppCardButtonStyle())
                                .tag(index)
                                .accessibilityLabel(Text(item.title ?? NSLocalizedString("explore_image_unavailable", comment: "")))
                            }
                        }
                        .tabViewStyle(.page(indexDisplayMode: .never))
                        .frame(height: AppTheme.layout.heroHeight)
                        .clipShape(RoundedRectangle(cornerRadius: AppTheme.layout.radiusPanel, style: .continuous))
                        .overlay(
                            RoundedRectangle(cornerRadius: AppTheme.layout.radiusPanel, style: .continuous)
                                .strokeBorder(AppTheme.colors.border, lineWidth: AppTheme.layout.borderWidth)
                        )

                        if count > 1 {
                            HStack(spacing: 6) {
                                ForEach(0..<count, id: \.self) { index in
                                    AppIndicatorBar(isActive: currentIndex == index, activeWidth: 18, glowing: true)
                                        .animation(.spring(), value: currentIndex)
                                }
                            }
                            .padding(.leading, 16)
                            .padding(.bottom, 12)
                        }
                    }
                }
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
    }
}
