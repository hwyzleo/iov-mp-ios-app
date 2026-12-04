//
//  MallPage_Components.swift
//  iov
//
//  Created by CR IOS-APP-DSN-CR-018 on 2026/12/03.
//

import Kingfisher
import SwiftUI

// MARK: - 空 / 错误 / 加载

struct MallEmptyStateView: View {
    var textKey: String = "mall_empty"

    var body: some View {
        VStack(spacing: 12) {
            AppIcon(systemName: "bag")
                .font(.system(size: 34))
                .foregroundColor(AppTheme.colors.textTertiary)
            Text(LocalizedStringKey(textKey))
                .font(AppTheme.fonts.body)
                .foregroundColor(AppTheme.colors.textSecondary)
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 48)
    }
}

struct MallLoadingView: View {
    var body: some View {
        ProgressView()
            .progressViewStyle(.circular)
            .tint(AppTheme.colors.brand)
            .scaleEffect(1.6)
            .frame(maxWidth: .infinity)
            .padding(.vertical, 48)
    }
}

/// 首屏阻塞错误（带重试）
struct MallErrorStateView: View {
    let failure: MallFailure
    var retry: (() -> Void)?

    var body: some View {
        VStack(spacing: 14) {
            Text(LocalizedStringKey(failure.messageKey))
                .font(AppTheme.fonts.body)
                .foregroundColor(AppTheme.colors.textSecondary)
                .multilineTextAlignment(.center)
            if let retry = retry, failure.isRetryable {
                Button(action: retry) {
                    Text(LocalizedStringKey("mall_retry"))
                        .font(AppTheme.fonts.body)
                        .foregroundColor(AppTheme.colors.brand)
                        .padding(.horizontal, 20)
                        .padding(.vertical, 8)
                        .overlay(
                            RoundedRectangle(cornerRadius: AppTheme.layout.radiusCard)
                                .stroke(AppTheme.colors.brand, lineWidth: 1)
                        )
                }
                .buttonStyle(.plain)
            }
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 48)
        .padding(.horizontal, AppTheme.layout.margin)
    }
}

/// 非阻塞错误条（刷新 / 分页 / 目标解析失败，不清空已加载内容）
struct MallErrorBanner: View {
    let failure: MallFailure
    var dismiss: () -> Void

    var body: some View {
        HStack(spacing: 8) {
            AppIcon(systemName: "exclamationmark.circle")
                .foregroundColor(AppTheme.colors.brand)
            Text(LocalizedStringKey(failure.messageKey))
                .font(AppTheme.fonts.subtext)
                .foregroundColor(AppTheme.colors.textSecondary)
                .lineLimit(2)
            Spacer(minLength: 0)
            Button(action: dismiss) {
                AppIcon(systemName: "xmark")
                    .font(.system(size: 11, weight: .bold))
                    .foregroundColor(AppTheme.colors.textTertiary)
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .background(AppTheme.colors.surface1)
        .cornerRadius(AppTheme.layout.radiusBadge)
        .padding(.horizontal, AppTheme.layout.margin)
    }
}

// MARK: - 封面 / 价格

struct MallCoverImage: View {
    let url: URL?
    var height: CGFloat?
    var cornerRadius: CGFloat = AppTheme.layout.radiusCard

    var body: some View {
        // 用 `Color.clear` 占位 + overlay 放图片：
        // 直接把 `resizable().scaledToFill()` 当布局主体时，图片会按自身比例报出一个更大的最小宽度，
        // 在网格/窄容器里会把整行撑宽（表现为卡片被屏幕边缘遮住）。
        Color.clear
            .frame(maxWidth: .infinity)
            .frame(height: height)
            .overlay {
                if let url = url {
                    KFImage(url)
                        .placeholder { placeholder }
                        .resizable()
                        .scaledToFill()
                } else {
                    placeholder
                }
            }
            .clipped()
            .cornerRadius(cornerRadius)
    }

    private var placeholder: some View {
        ZStack {
            AppTheme.colors.surface1
            AppIcon(systemName: "photo")
                .font(.system(size: 22))
                .foregroundColor(AppTheme.colors.textTertiary)
        }
    }
}

struct MallPriceLabel: View {
    let product: MallProductViewState
    var priceFont: Font = .system(size: 16, weight: .bold, design: .rounded)

    var body: some View {
        HStack(alignment: .firstTextBaseline, spacing: 4) {
            if let price = product.priceText {
                Text(price)
                    .font(priceFont)
                    .foregroundColor(AppTheme.colors.brand)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
            }
            if product.showsOriginalPrice, let original = product.originalPriceText {
                Text(original)
                    .font(.system(size: 11))
                    .foregroundColor(AppTheme.colors.textTertiary)
                    .strikethrough(true, color: AppTheme.colors.textTertiary)
                    .lineLimit(1)
                    .minimumScaleFactor(0.7)
            }
        }
        // 价格文本不允许重开一行或把卡片撑宽（否则两列网格会超出屏宽）
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}

// MARK: - 商品卡片 / 网格

struct MallProductCard: View {
    let product: MallProductViewState
    var action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 6) {
                MallCoverImage(url: product.coverURL, height: 124)
                Text(product.title)
                    .font(.system(size: 13, weight: .medium))
                    .foregroundColor(AppTheme.colors.textPrimary)
                    .lineLimit(2)
                    .multilineTextAlignment(.leading)
                    .frame(maxWidth: .infinity, alignment: .leading)
                MallPriceLabel(product: product)
                Spacer(minLength: 0)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(8)
            .background(AppTheme.colors.surface1)
            .cornerRadius(AppTheme.layout.radiusCard)
        }
        .buttonStyle(.plain)
    }
}

/// 横排商品行：窄容器（如分类页右侧）用行式布局，避免两列网格被挤到溢出
struct MallProductRow: View {
    let product: MallProductViewState
    var action: () -> Void

    var body: some View {
        Button(action: action) {
            HStack(spacing: 10) {
                MallCoverImage(url: product.coverURL, height: 76, cornerRadius: AppTheme.layout.radiusBadge)
                    .frame(width: 76)
                VStack(alignment: .leading, spacing: 6) {
                    Text(product.title)
                        .font(.system(size: 13, weight: .medium))
                        .foregroundColor(AppTheme.colors.textPrimary)
                        .lineLimit(2)
                        .multilineTextAlignment(.leading)
                        .frame(maxWidth: .infinity, alignment: .leading)
                    Spacer(minLength: 0)
                    MallPriceLabel(product: product, priceFont: .system(size: 15, weight: .bold, design: .rounded))
                }
                .frame(maxWidth: .infinity, alignment: .leading)
            }
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(8)
            .background(AppTheme.colors.surface1)
            .cornerRadius(AppTheme.layout.radiusCard)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

/// 两列商品网格；`loadMore` 在最后一条出现时触发一次
///
/// 用「分块 HStack」而不是 `LazyVGrid`：`LazyVGrid` 的 flexible 列在滚动容器里会按内容理想宽度算列宽，
/// 商品标题/价格偏长时会把整行撑宽到超出屏宽（表现为两侧卡片被屏幕遮住）。
struct MallProductGrid: View {
    let products: [MallProductViewState]
    var isLoadingMore: Bool = false
    var hasMore: Bool = false
    var onTap: (String) -> Void
    var loadMore: (() -> Void)?

    private var rows: [[MallProductViewState]] {
        stride(from: 0, to: products.count, by: 2).map {
            Array(products[$0..<min($0 + 2, products.count)])
        }
    }

    var body: some View {
        LazyVStack(spacing: 10) {
            ForEach(rows.indices, id: \.self) { index in
                HStack(alignment: .top, spacing: 10) {
                    ForEach(rows[index]) { product in
                        MallProductCard(product: product) {
                            onTap(product.id)
                        }
                        .frame(maxWidth: .infinity)
                        .onAppear {
                            guard hasMore, !isLoadingMore, product.id == products.last?.id else { return }
                            loadMore?()
                        }
                    }
                    // 奇数个时补齐占位，保证最后一行卡片宽度与上一行一致
                    if rows[index].count == 1 {
                        Color.clear
                            .frame(maxWidth: .infinity)
                    }
                }
            }
        }
    }
}

// MARK: - 区块标题

struct MallSectionHeader: View {
    let titleKey: String
    var trailingTextKey: String?
    var action: (() -> Void)?

    var body: some View {
        HStack {
            Text(LocalizedStringKey(titleKey))
                .font(AppTheme.fonts.title1)
                .foregroundColor(AppTheme.colors.textPrimary)
            Spacer()
            if let trailingTextKey = trailingTextKey {
                Button {
                    action?()
                } label: {
                    HStack(spacing: 2) {
                        Text(LocalizedStringKey(trailingTextKey))
                            .font(AppTheme.fonts.subtext)
                        AppIcon(systemName: "chevron.right")
                            .font(.system(size: 10))
                    }
                    .foregroundColor(AppTheme.colors.textSecondary)
                }
                .buttonStyle(.plain)
            }
        }
    }
}

// MARK: - 主按钮

struct MallPrimaryButton: View {
    let titleKey: String
    var enabled: Bool = true
    var action: () -> Void

    var body: some View {
        Button(action: action) {
            Text(LocalizedStringKey(titleKey))
                .font(.system(size: 15, weight: .semibold))
                .foregroundColor(enabled ? AppTheme.colors.onBrand : AppTheme.colors.textTertiary)
                .frame(maxWidth: .infinity)
                .padding(.vertical, 12)
                .background(enabled ? AppTheme.colors.brand : AppTheme.colors.surface1)
                .cornerRadius(AppTheme.layout.radiusPanel)
        }
        .buttonStyle(.plain)
        .disabled(!enabled)
    }
}
