//
//  MallPage_Products.swift
//  iov
//
//  Created by CR IOS-APP-DSN-CR-018 on 2026/12/03.
//

import SwiftUI

// MARK: - 商品列表（搜索 / 其它频道）

extension MallPage {

    struct Products: View {
        @ObservedObject var model: MallModel
        var intent: MallIntentProtocol

        private var state: MallModelStateProtocol { model }

        var body: some View {
            VStack(alignment: .leading, spacing: 12) {
                header
                sortChips

                if state.products.isEmpty {
                    if state.isLoadingMore {
                        MallLoadingView()
                    } else {
                        MallEmptyStateView(textKey: state.keyword.isEmpty ? "mall_empty" : "mall_search_empty")
                    }
                } else {
                    MallProductGrid(products: state.products,
                                    isLoadingMore: state.isLoadingMore,
                                    hasMore: state.hasMoreProducts,
                                    onTap: { intent.onTapProduct(id: $0) },
                                    loadMore: { intent.onLoadMore() })
                        .padding(.horizontal, AppTheme.layout.margin)
                }

                if state.hasMoreProducts {
                    MallLoadMoreFooter(isLoading: state.isLoadingMore)
                }
            }
        }

        private var header: some View {
            Group {
                if state.keyword.isEmpty {
                    MallSectionHeader(titleKey: "mall_products")
                } else {
                    Text(String(format: NSLocalizedString("mall_search_results", comment: ""), state.keyword))
                        .font(AppTheme.fonts.title1)
                        .foregroundColor(AppTheme.colors.textPrimary)
                }
            }
            .padding(.horizontal, AppTheme.layout.margin)
        }

        private var sortChips: some View {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    ForEach(MallProductSort.allCases) { sort in
                        Button {
                            intent.onSelectSort(sort)
                        } label: {
                            Text(LocalizedStringKey(sort.titleKey))
                                .font(.system(size: 12))
                                .foregroundColor(state.sort == sort ? AppTheme.colors.onBrand : AppTheme.colors.textSecondary)
                                .padding(.horizontal, 12)
                                .padding(.vertical, 6)
                                .background(state.sort == sort ? AppTheme.colors.brand : AppTheme.colors.surface1)
                                .cornerRadius(AppTheme.layout.radiusCard)
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.horizontal, AppTheme.layout.margin)
            }
        }
    }
}
