//
//  CommunityCardView.swift
//  iov
//
//  Created by CR IOS-APP-DSN-CR-013 on 2026/12/7.
//

import SwiftUI

struct CommunityCardView: View {
    @StateObject var container: MviContainer<CommunityCardIntentProtocol, CommunityCardModelStateProtocol>
    private var intent: CommunityCardIntentProtocol { container.intent }
    private var state: CommunityCardModelStateProtocol { container.model }

    var body: some View {
        ZStack(alignment: .top) {
            switch state.contentState {
            case .loading:
                ProgressView()
                    .progressViewStyle(.circular)
                    .tint(AppTheme.colors.brand)
                    .scaleEffect(1.6)
            case .content:
                if let card = state.card {
                    content(card)
                }
            case let .error(failure):
                error(failure)
            }

            if let failure = state.presentationError {
                ExploreInlineErrorBanner(message: failure.localizedKey,
                                         canRetry: failure != .invalidTarget,
                                         onRetry: {
                                             if failure == .releaseChanged {
                                                 intent.retry()
                                             } else {
                                                 intent.loadMore()
                                             }
                                         },
                                         onDismiss: { intent.dismissPresentationError() })
                    .padding(.horizontal, AppTheme.layout.margin)
                    .padding(.top, 56)
                    .transition(.move(edge: .top).combined(with: .opacity))
            }
        }
        .animation(.easeInOut(duration: 0.2), value: state.presentationError)
        .background(AppTheme.colors.background)
        .onAppear {
            intent.viewOnAppear()
        }
        .modifier(CommunityCardRouter(
            subjects: state.routerSubject,
            intent: intent
        ))
    }

    @ViewBuilder
    private func content(_ card: ExploreCardDetailViewState) -> some View {
        VStack(spacing: 0) {
            // 顶部栏直接展示当前卡片标题，不再固定「专题」
            if let name = card.name, !name.isEmpty {
                TopBackTitleBar(title: name)
            } else {
                TopBackTitleBar(titleLocal: L10n.explore_card_title)
            }
            ScrollView {
                VStack(alignment: .leading, spacing: 16) {
                    // 卡片详情顶部：单图直显，多图轮播（不再按 imageLayout 平铺）
                    if !card.galleryImages.isEmpty {
                        ExploreMediaCarousel(images: card.galleryImages,
                                             accessibilityLabel: card.name)
                    }

                    let summary = card.summary?.trimmingCharacters(in: .whitespacesAndNewlines)
                    if let summary = summary, !summary.isEmpty {
                        Text(summary)
                            .font(AppTheme.fonts.body)
                            .foregroundColor(AppTheme.colors.textSecondary)
                    }

                    // 摘要与文章列表之间增加行间距与分割线
                    if let summary = summary, !summary.isEmpty, !card.items.isEmpty {
                        Rectangle()
                            .fill(AppTheme.colors.border)
                            .frame(height: 1)
                            .padding(.top, 4)
                    }

                    ForEach(card.items) { item in
                        ExploreCardArticleRow(item: item,
                                              action: { intent.onTapItem(target: $0) })
                    }

                    if card.hasMore {
                        if state.isLoadingMore {
                            ProgressView()
                                .progressViewStyle(.circular)
                                .tint(AppTheme.colors.brand)
                                .frame(maxWidth: .infinity)
                                .padding(.vertical, 12)
                        } else {
                            Button(action: { intent.loadMore() }) {
                                Text(L10n.explore_load_more)
                            }
                            .buttonStyle(AppSecondaryButtonStyle())
                        }
                    }

                    Spacer()
                        .frame(height: 40)
                }
                .padding(.horizontal, AppTheme.layout.margin)
                .padding(.top, 12)
            }
            .scrollIndicators(.hidden)
        }
        .appScreenBackground()
    }

    private func error(_ failure: ExploreFailure) -> some View {
        VStack(spacing: 0) {
            TopBackTitleBar(titleLocal: L10n.explore_card_title)
            ExploreStatusView(icon: "square.stack.3d.up",
                              message: failure.localizedKey,
                              actionTitle: L10n.explore_retry,
                              iconColor: AppTheme.colors.warning,
                              action: { intent.retry() })
        }
        .appScreenBackground()
    }
}
