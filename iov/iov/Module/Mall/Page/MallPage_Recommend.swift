//
//  MallPage_Recommend.swift
//  iov
//
//  Created by CR IOS-APP-DSN-CR-018 on 2026/12/03.
//

import SwiftUI

// MARK: - 推荐频道（轮播 + 推荐位分页流 + 专题）

extension MallPage {

    struct Recommend: View {
        @ObservedObject var model: MallModel
        var intent: MallIntentProtocol

        private var state: MallModelStateProtocol { model }

        var body: some View {
            VStack(spacing: AppTheme.layout.spacing) {
                if !state.banners.isEmpty {
                    BannerCarousel(banners: state.banners) { target in
                        intent.onTapBanner(target: target)
                    }
                }

                if state.recommendProducts.isEmpty {
                    // 首屏推荐位加载完成仍为空时展示空态，不得永久转圈
                    if state.isRecommendLoading {
                        MallLoadingView()
                    } else {
                        MallEmptyStateView(textKey: "mall_recommend_empty")
                    }
                } else {
                    VStack(alignment: .leading, spacing: 12) {
                        MallSectionHeader(titleKey: "mall_recommend")
                            .padding(.horizontal, AppTheme.layout.margin)
                        MallProductGrid(products: state.recommendProducts,
                                        isLoadingMore: state.isLoadingMore,
                                        hasMore: state.hasMoreRecommend,
                                        onTap: { intent.onTapProduct(id: $0) },
                                        loadMore: { intent.onLoadMore() })
                            .padding(.horizontal, AppTheme.layout.margin)
                        if state.hasMoreRecommend {
                            MallLoadMoreFooter(isLoading: state.isLoadingMore)
                        }
                    }
                }

                if !state.topics.isEmpty {
                    VStack(alignment: .leading, spacing: 12) {
                        MallSectionHeader(titleKey: "mall_topics")
                            .padding(.horizontal, AppTheme.layout.margin)
                        ScrollView(.horizontal, showsIndicators: false) {
                            HStack(spacing: 12) {
                                ForEach(state.topics) { topic in
                                    TopicCard(topic: topic) {
                                        intent.onTapTopic(id: topic.id)
                                    }
                                }
                            }
                            .padding(.horizontal, AppTheme.layout.margin)
                        }
                    }
                }
            }
        }
    }
}

// MARK: - 轮播

struct BannerCarousel: View {
    let banners: [MallBannerViewState]
    var onTap: (MallTargetViewState) -> Void

    @State private var selection = 0

    var body: some View {
        TabView(selection: $selection) {
            ForEach(Array(banners.enumerated()), id: \.element.id) { index, banner in
                Button {
                    onTap(banner.target)
                } label: {
                    ZStack(alignment: .bottomLeading) {
                        MallCoverImage(url: banner.imageURL, height: nil, cornerRadius: AppTheme.layout.radiusPanel)
                        if let title = banner.title, !title.isEmpty {
                            Text(title)
                                .font(.system(size: 13, weight: .semibold))
                                .foregroundColor(AppTheme.colors.textPrimary)
                                .padding(.horizontal, 10)
                                .padding(.vertical, 6)
                                .background(AppTheme.colors.overlay)
                                .cornerRadius(AppTheme.layout.radiusBadge)
                                .padding(12)
                        }
                    }
                }
                .buttonStyle(.plain)
                .tag(index)
            }
        }
        .tabViewStyle(.page(indexDisplayMode: banners.count > 1 ? .always : .never))
        // 按 16:9 跟随屏宽缩放：写死高度会在宽屏上把轮播压扁
        .aspectRatio(16.0 / 9.0, contentMode: .fit)
        .padding(.horizontal, AppTheme.layout.margin)
    }
}

// MARK: - 专题卡片

struct TopicCard: View {
    let topic: MallTopicViewState
    var action: () -> Void

    private let cardWidth: CGFloat = 240
    private let cardHeight: CGFloat = 130

    var body: some View {
        Button(action: action) {
            ZStack(alignment: .bottomLeading) {
                MallCoverImage(url: topic.imageURL, height: cardHeight, cornerRadius: 0)
                // 遮罩保证专题名/文案在任意图片上可读
                LinearGradient(colors: [.clear, AppTheme.colors.mask],
                               startPoint: .center,
                               endPoint: .bottom)
                VStack(alignment: .leading, spacing: 3) {
                    Text(topic.name)
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundColor(AppTheme.colors.textPrimary)
                        .lineLimit(1)
                    if let summary = topic.summary, !summary.isEmpty {
                        Text(summary)
                            .font(.system(size: 11))
                            .foregroundColor(.white.opacity(0.85))
                            .lineLimit(2)
                            .multilineTextAlignment(.leading)
                    }
                }
                .padding(10)
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .frame(width: cardWidth, height: cardHeight)
            .clipShape(RoundedRectangle(cornerRadius: AppTheme.layout.radiusCard))
        }
        .buttonStyle(.plain)
    }
}

// MARK: - 加载更多

struct MallLoadMoreFooter: View {
    let isLoading: Bool

    var body: some View {
        HStack {
            Spacer()
            if isLoading {
                ProgressView()
                    .tint(AppTheme.colors.brand)
            } else {
                Text(LocalizedStringKey("mall_load_more"))
                    .font(AppTheme.fonts.subtext)
                    .foregroundColor(AppTheme.colors.textTertiary)
            }
            Spacer()
        }
        .padding(.vertical, 12)
    }
}
