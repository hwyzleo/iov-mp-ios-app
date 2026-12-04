//
//  MallPage_Category.swift
//  iov
//
//  Created by hwyz_leo on 2024/9/1.
//

import SwiftUI

// MARK: - 分类频道（两级类目 + 商品列表）

extension MallPage {

    struct Category: View {
        @ObservedObject var model: MallModel
        var intent: MallIntentProtocol

        private var state: MallModelStateProtocol { model }

        var body: some View {
            VStack(spacing: 0) {
                if state.categories.isEmpty {
                    MallLoadingView()
                } else {
                    HStack(alignment: .top, spacing: 0) {
                        primaryList
                        Divider().background(AppTheme.colors.borderSubtle)
                        secondaryContent
                            // HStack 会按子视图理想宽度布局；不显式撑满时商品区会被挤成一条窄列
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                }
            }
        }

        // MARK: 一级类目

        private var primaryList: some View {
            ScrollView(showsIndicators: false) {
                VStack(spacing: 0) {
                    ForEach(state.categories) { category in
                        Button {
                            intent.onSelectCategory(code: category.code)
                        } label: {
                            HStack(spacing: 0) {
                                Rectangle()
                                    .fill(isSelected(category) ? AppTheme.colors.brand : Color.clear)
                                    .frame(width: 3, height: 18)
                                Text(category.name)
                                    .font(.system(size: 13, weight: isSelected(category) ? .semibold : .regular))
                                    .foregroundColor(isSelected(category) ? AppTheme.colors.textPrimary : AppTheme.colors.textSecondary)
                                    .lineLimit(1)
                                    .padding(.vertical, 14)
                                    .padding(.leading, 12)
                                Spacer(minLength: 4)
                            }
                            .contentShape(Rectangle())
                        }
                        .buttonStyle(.plain)
                    }
                }
                .padding(.bottom, 40)
            }
            .frame(width: 96)
        }

        // MARK: 二级类目 + 商品

        private var secondaryContent: some View {
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 12) {
                    if let parent = selectedParent, !parent.children.isEmpty {
                        childChips(parent: parent)
                    }

                    if state.products.isEmpty {
                        if state.isLoadingMore || state.presentationError == nil {
                            MallLoadingView()
                        } else {
                            MallEmptyStateView(textKey: "mall_empty")
                        }
                    } else {
                        // 右侧面板窄（约 265pt），用行式列表而不是两列网格，避免卡片被左侧类目遮住
                        LazyVStack(spacing: 10) {
                            ForEach(state.products) { product in
                                MallProductRow(product: product) {
                                    intent.onTapProduct(id: product.id)
                                }
                                .onAppear {
                                    guard state.hasMoreProducts,
                                          !state.isLoadingMore,
                                          product.id == state.products.last?.id else { return }
                                    intent.onLoadMore()
                                }
                            }
                        }
                        .frame(maxWidth: .infinity, alignment: .leading)
                    }

                    if state.hasMoreProducts {
                        MallLoadMoreFooter(isLoading: state.isLoadingMore)
                    }
                    Spacer().frame(height: 40)
                }
                .padding(.horizontal, 10)
                .padding(.top, 4)
            }
        }

        private func childChips(parent: MallCategoryViewState) -> some View {
            ScrollView(.horizontal, showsIndicators: false) {
                HStack(spacing: 8) {
                    chip(titleKey: nil,
                         title: (LocalizedStringKey("mall_category_all")),
                         selected: state.selectedCategoryCode == parent.code) {
                        intent.onSelectCategory(code: parent.code)
                    }
                    ForEach(parent.children) { child in
                        chip(titleKey: nil,
                             title: LocalizedStringKey(child.name),
                             selected: state.selectedCategoryCode == child.code) {
                            intent.onSelectCategory(code: child.code)
                        }
                    }
                }
                .padding(.vertical, 2)
            }
        }

        private func chip(titleKey: String?,
                          title: LocalizedStringKey,
                          selected: Bool,
                          action: @escaping () -> Void) -> some View {
            Button(action: action) {
                Text(title)
                    .font(.system(size: 12))
                    .foregroundColor(selected ? AppTheme.colors.onBrand : AppTheme.colors.textSecondary)
                    .padding(.horizontal, 12)
                    .padding(.vertical, 6)
                    .background(selected ? AppTheme.colors.brand : AppTheme.colors.surface1)
                    .cornerRadius(AppTheme.layout.radiusCard)
            }
            .buttonStyle(.plain)
        }

        // MARK: 选中态

        private func isSelected(_ category: MallCategoryViewState) -> Bool {
            guard let selected = state.selectedCategoryCode else { return false }
            if category.code == selected { return true }
            return category.children.contains(where: { $0.code == selected })
        }

        private var selectedParent: MallCategoryViewState? {
            guard let selected = state.selectedCategoryCode else { return nil }
            if let direct = state.categories.first(where: { $0.code == selected }) { return direct }
            return state.categories.first { $0.children.contains(where: { $0.code == selected }) }
        }
    }
}
