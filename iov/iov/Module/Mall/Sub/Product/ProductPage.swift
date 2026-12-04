//
//  ProductPage.swift
//  iov
//
//  Created by CR IOS-APP-DSN-CR-018 on 2026/12/03.
//

import Kingfisher
import SwiftUI

// MARK: - Types

enum ProductPageTypes {
    enum Model {
        enum ContentState: Equatable {
            case loading
            case content(MallProductDetailViewState)
            case error(MallFailure)
        }
    }
}

// MARK: - State

protocol ProductPageModelStateProtocol {
    var contentState: ProductPageTypes.Model.ContentState { get }
    var quantity: Int { get }
    var busy: Bool { get }
    var toastKey: String? { get }
}

// MARK: - Actions

protocol ProductPageModelActionProtocol: MviModelActionProtocol {
    func displayLoading()
    func updateContent(_ detail: MallProductDetailViewState)
    func displayError(_ failure: MallFailure)
    func setQuantity(_ quantity: Int)
    func setBusy(_ busy: Bool)
    func showToast(_ key: String?)
}

protocol ProductPageIntentProtocol: MviIntentProtocol {
    func viewOnAppear()
    func onIncreaseQuantity()
    func onDecreaseQuantity()
    func onAddToCart(completion: ((Bool) -> Void)?)
    func onDismissToast()
    func onRetry()
}

// MARK: - Model

final class ProductPageModel: ObservableObject, ProductPageModelStateProtocol, ProductPageModelActionProtocol {
    @Published private(set) var contentState: ProductPageTypes.Model.ContentState = .loading
    @Published private(set) var quantity: Int = 1
    @Published private(set) var busy = false
    @Published private(set) var toastKey: String?

    func displayLoading() { contentState = .loading }
    func updateContent(_ detail: MallProductDetailViewState) { contentState = .content(detail) }
    func displayError(_ failure: MallFailure) { contentState = .error(failure) }
    func displayError(text: String) { contentState = .error(.other(code: "", message: text)) }
    func setQuantity(_ quantity: Int) { self.quantity = min(max(quantity, 1), 99) }
    func incrementQuantity() { setQuantity(quantity + 1) }
    func decrementQuantity() { setQuantity(quantity - 1) }
    func setBusy(_ busy: Bool) { self.busy = busy }
    func showToast(_ key: String?) { toastKey = key }
}

// MARK: - Intent

final class ProductPageIntent: ProductPageIntentProtocol {
    private weak var model: ProductPageModel?
    private let service: MallServiceProtocol
    private let productId: String
    private var didLoad = false

    init(productId: String,
         model: ProductPageModel,
         service: MallServiceProtocol = RealMallService()) {
        self.productId = productId
        self.model = model
        self.service = service
    }

    func viewOnAppear() {
        guard !didLoad else { return }
        didLoad = true
        load()
    }

    func onRetry() {
        load()
    }

    private func load() {
        model?.displayLoading()
        service.productDetail(productId: productId) { [weak self] result in
            guard let self = self else { return }
            switch result {
            case let .success(dto):
                guard let detail = MallViewStateMapper.productDetail(dto) else {
                    self.model?.displayError(.contentUnavailable)
                    return
                }
                self.model?.updateContent(detail)
            case let .failure(failure):
                self.model?.displayError(failure)
            }
        }
    }

    func onIncreaseQuantity() {
        model?.incrementQuantity()
    }

    func onDecreaseQuantity() {
        model?.decrementQuantity()
    }

    func onAddToCart(completion: ((Bool) -> Void)?) {
        guard let model = model, !model.busy else {
            completion?(false)
            return
        }
        model.setBusy(true)
        service.addToCart(productId: productId, quantity: model.quantity) { [weak self] result in
            guard let self = self else { return }
            self.model?.setBusy(false)
            switch result {
            case .success:
                self.model?.showToast("mall_added_to_cart")
                completion?(true)
            case let .failure(failure):
                self.model?.displayError(failure)
                completion?(false)
            }
        }
    }

    func onDismissToast() {
        model?.showToast(nil)
    }
}

// MARK: - View

struct ProductPage: View {
    @StateObject private var model: ProductPageModel
    private let intent: ProductPageIntentProtocol

    @StateObject private var login = MallLoginCoordinator()
    @State private var showCart = false

    init(productId: String,
         service: MallServiceProtocol = RealMallService()) {
        let model = ProductPageModel()
        _model = StateObject(wrappedValue: model)
        intent = ProductPageIntent(productId: productId, model: model, service: service)
    }

    var body: some View {
        VStack(spacing: 0) {
            TopBackTitleBar(titleLocal: LocalizedStringKey("mall_product_detail"))
            switch model.contentState {
            case .loading:
                Spacer()
                MallLoadingView()
                Spacer()
            case let .error(failure):
                Spacer()
                MallErrorStateView(failure: failure) { intent.onRetry() }
                Spacer()
            case let .content(detail):
                content(detail)
                bottomBar(detail)
            }
        }
        .background(AppTheme.colors.background)
        // 页面自带 `TopBackTitleBar`；不隐藏系统导航栏会和它叠出两个返回按钮
        .navigationBarHidden(true)
        .onAppear { intent.viewOnAppear() }
        .overlay(alignment: .bottom) {
            if let toast = model.toastKey {
                Text(LocalizedStringKey(toast))
                    .font(AppTheme.fonts.body)
                    .foregroundColor(AppTheme.colors.textPrimary)
                    .padding(.horizontal, 16)
                    .padding(.vertical, 10)
                    .background(AppTheme.colors.maskOpaque)
                    .cornerRadius(AppTheme.layout.radiusCard)
                    .padding(.bottom, 90)
                    .onAppear {
                        DispatchQueue.main.asyncAfter(deadline: .now() + 1.5) {
                            intent.onDismissToast()
                        }
                    }
            }
        }
        .fullScreenCover(isPresented: $login.showLogin, onDismiss: {
            login.handleLoginDismissed()
        }) {
            LoginPage.buildMobileLogin()
        }
        .navigationDestination(isPresented: $showCart) {
            CartPage.build()
        }
    }

    // MARK: 内容

    private func content(_ detail: MallProductDetailViewState) -> some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 12) {
                ProductImagePager(urls: detail.imageURLs)

                VStack(alignment: .leading, spacing: 8) {
                    Text(detail.title)
                        .font(.system(size: 18, weight: .bold))
                        .foregroundColor(AppTheme.colors.textPrimary)

                    if let summary = detail.summary, !summary.isEmpty {
                        Text(summary)
                            .font(AppTheme.fonts.subtext)
                            .foregroundColor(AppTheme.colors.textSecondary)
                    }

                    HStack(alignment: .firstTextBaseline, spacing: 8) {
                        if let price = detail.priceText {
                            Text(price)
                                .font(.system(size: 22, weight: .bold, design: .rounded))
                                .foregroundColor(AppTheme.colors.brand)
                        }
                        if detail.showsOriginalPrice, let original = detail.originalPriceText {
                            Text(original)
                                .font(.system(size: 12))
                                .foregroundColor(AppTheme.colors.textTertiary)
                                .strikethrough(true, color: AppTheme.colors.textTertiary)
                        }
                    }
                }
                .padding(.horizontal, AppTheme.layout.margin)

                Divider().background(AppTheme.colors.borderSubtle)

                ProductBodyView(detail: detail)
                    .padding(.horizontal, AppTheme.layout.margin)

                Spacer().frame(height: 40)
            }
        }
        .scrollIndicators(.hidden)
    }

    // MARK: 底部操作

    private func bottomBar(_ detail: MallProductDetailViewState) -> some View {
        HStack(spacing: 12) {
            quantityStepper

            Button {
                login.requireLogin {
                    intent.onAddToCart(completion: nil)
                }
            } label: {
                Text(LocalizedStringKey("mall_add_to_cart"))
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundColor(AppTheme.colors.brand)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 12)
                    .overlay(
                        RoundedRectangle(cornerRadius: AppTheme.layout.radiusPanel)
                            .stroke(AppTheme.colors.brand, lineWidth: 1)
                    )
            }
            .buttonStyle(.plain)
            .disabled(model.busy)

            Button {
                login.requireLogin {
                    intent.onAddToCart { success in
                        if success { showCart = true }
                    }
                }
            } label: {
                Text(LocalizedStringKey("mall_buy_now"))
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundColor(AppTheme.colors.onBrand)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 12)
                    .background(AppTheme.colors.brand)
                    .cornerRadius(AppTheme.layout.radiusPanel)
            }
            .buttonStyle(.plain)
            .disabled(model.busy)
        }
        .padding(.horizontal, AppTheme.layout.margin)
        .padding(.vertical, 10)
        .background(AppTheme.colors.background)
    }

    private var quantityStepper: some View {
        HStack(spacing: 6) {
            Button {
                intent.onDecreaseQuantity()
            } label: {
                AppIcon(systemName: "minus")
                    .font(.system(size: 11, weight: .bold))
                    .frame(width: 24, height: 24)
            }
            .buttonStyle(.plain)

            Text("\(model.quantity)")
                .font(.system(size: 14, weight: .medium))
                .foregroundColor(AppTheme.colors.textPrimary)
                .frame(minWidth: 20)

            Button {
                intent.onIncreaseQuantity()
            } label: {
                AppIcon(systemName: "plus")
                    .font(.system(size: 11, weight: .bold))
                    .frame(width: 24, height: 24)
            }
            .buttonStyle(.plain)
        }
        .foregroundColor(AppTheme.colors.textPrimary)
        .padding(.horizontal, 6)
        .padding(.vertical, 4)
        .background(AppTheme.colors.surface1)
        .cornerRadius(AppTheme.layout.radiusCard)
    }
}

// MARK: - 图片轮播

struct ProductImagePager: View {
    let urls: [URL]
    @State private var selection = 0

    var body: some View {
        Group {
            if urls.isEmpty {
                MallCoverImage(url: nil, height: 300, cornerRadius: 0)
            } else {
                TabView(selection: $selection) {
                    ForEach(Array(urls.enumerated()), id: \.offset) { index, url in
                        KFImage(url)
                            .resizable()
                            .scaledToFill()
                            .frame(maxWidth: .infinity)
                            .frame(height: 300)
                            .clipped()
                            .tag(index)
                    }
                }
                .frame(height: 300)
                .tabViewStyle(.page(indexDisplayMode: urls.count > 1 ? .always : .never))
            }
        }
    }
}

// MARK: - 富文本正文

struct ProductBodyView: View {
    let detail: MallProductDetailViewState
    @State private var bodyHeight: CGFloat = 1

    var body: some View {
        Group {
            if let html = detail.bodyHTML, !html.isEmpty {
                ExploreArticleHTMLView(html: html,
                                       isScrollEnabled: false,
                                       onContentHeightChange: { height in
                                           guard abs(bodyHeight - height) > 0.5 else { return }
                                           bodyHeight = height
                                       })
                    .frame(maxWidth: .infinity)
                    .frame(height: max(bodyHeight, 1))
            } else if let text = detail.bodyText, !text.isEmpty {
                Text(text)
                    .font(AppTheme.fonts.body)
                    .foregroundColor(AppTheme.colors.textSecondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
            } else {
                Text(LocalizedStringKey("mall_product_no_detail"))
                    .font(AppTheme.fonts.subtext)
                    .foregroundColor(AppTheme.colors.textTertiary)
                    .frame(maxWidth: .infinity, alignment: .leading)
            }
        }
    }
}

// MARK: - Build

extension ProductPage {
    static func build(productId: String) -> some View {
        ProductPage(productId: productId)
    }
}
