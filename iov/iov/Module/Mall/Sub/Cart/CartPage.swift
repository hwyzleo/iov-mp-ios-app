//
//  CartPage.swift
//  iov
//
//  Created by CR IOS-APP-DSN-CR-018 on 2026/12/03.
//

import SwiftUI

// MARK: - Types

enum CartPageTypes {
    enum Model {
        enum ContentState: Equatable {
            case loading
            case content
            case empty
            case error(MallFailure)
        }
    }
}

// MARK: - State

protocol CartPageModelStateProtocol {
    var contentState: CartPageTypes.Model.ContentState { get }
    var cart: MallCartViewState { get }
    var selectedItemIds: Set<String> { get }
    var busy: Bool { get }
    var presentationError: MallFailure? { get }
    var selectedTotalFen: Int64 { get }
    var isAllSelected: Bool { get }
}

// MARK: - Actions

protocol CartPageModelActionProtocol: MviModelActionProtocol {
    func displayLoading()
    func updateCart(_ cart: MallCartViewState)
    func displayError(_ failure: MallFailure)
    func displayBlockingError(_ failure: MallFailure)
    func clearError()
    func setBusy(_ busy: Bool)
    func toggleSelection(itemId: String)
    func selectAll(_ selected: Bool)
}

protocol CartPageIntentProtocol: MviIntentProtocol {
    func viewOnAppear()
    func onRefresh()
    func onToggleSelection(itemId: String)
    func onToggleSelectAll()
    func onChangeQuantity(itemId: String, quantity: Int)
    func onRemove(itemId: String)
    func onDismissError()
}

// MARK: - Model

final class CartPageModel: ObservableObject, CartPageModelStateProtocol, CartPageModelActionProtocol {
    @Published private(set) var contentState: CartPageTypes.Model.ContentState = .loading
    @Published private(set) var cart: MallCartViewState = .empty
    @Published private(set) var selectedItemIds: Set<String> = []
    @Published private(set) var busy = false
    @Published private(set) var presentationError: MallFailure?

    var selectedTotalFen: Int64 {
        cart.items
            .filter { selectedItemIds.contains($0.itemId) }
            .reduce(Int64(0)) { partial, item in
                partial + (item.amountFen ?? MallMoney.amount(priceFen: item.priceFen, quantity: item.quantity) ?? 0)
            }
    }

    var isAllSelected: Bool {
        !cart.items.isEmpty && cart.items.allSatisfy { selectedItemIds.contains($0.itemId) }
    }

    func displayLoading() {
        contentState = .loading
        presentationError = nil
    }

    func updateCart(_ cart: MallCartViewState) {
        self.cart = cart
        contentState = cart.items.isEmpty ? .empty : .content
        // 选择态与最新条目求交；首次或全空时默认全选在售条目
        var valid = Set(cart.items.map(\.itemId))
        if selectedItemIds.isEmpty {
            selectedItemIds = Set(cart.items.filter(\.isOnSale).map(\.itemId))
        } else {
            valid.formIntersection(selectedItemIds)
            selectedItemIds = valid
        }
    }

    func displayError(_ failure: MallFailure) {
        presentationError = failure
    }

    func displayError(text: String) {
        presentationError = .other(code: "", message: text)
    }

    func displayBlockingError(_ failure: MallFailure) {
        contentState = .error(failure)
    }

    func clearError() {
        presentationError = nil
    }

    func setBusy(_ busy: Bool) {
        self.busy = busy
    }

    func toggleSelection(itemId: String) {
        if selectedItemIds.contains(itemId) {
            selectedItemIds.remove(itemId)
        } else {
            selectedItemIds.insert(itemId)
        }
    }

    func selectAll(_ selected: Bool) {
        selectedItemIds = selected ? Set(cart.items.map(\.itemId)) : []
    }
}

// MARK: - Intent

final class CartPageIntent: CartPageIntentProtocol {
    private weak var model: CartPageModel?
    private let service: MallServiceProtocol
    private var didLoad = false
    private var busy = false

    init(model: CartPageModel, service: MallServiceProtocol = RealMallService()) {
        self.model = model
        self.service = service
    }

    func viewOnAppear() {
        guard !didLoad else { return }
        didLoad = true
        load()
    }

    func onRefresh() {
        load()
    }

    func onToggleSelection(itemId: String) {
        model?.toggleSelection(itemId: itemId)
    }

    func onToggleSelectAll() {
        guard let model = model else { return }
        model.selectAll(!model.isAllSelected)
    }

    func onChangeQuantity(itemId: String, quantity: Int) {
        guard !busy, quantity >= 1 else { return }
        mutate { [weak self] completion in
            self?.service.updateCartQuantity(itemId: itemId, quantity: quantity, completion: completion)
        }
    }

    func onRemove(itemId: String) {
        guard !busy else { return }
        mutate { [weak self] completion in
            self?.service.removeCartItem(itemId: itemId, completion: completion)
        }
    }

    func onDismissError() {
        model?.clearError()
    }

    private func load() {
        model?.displayLoading()
        service.cart { [weak self] result in
            guard let self = self else { return }
            switch result {
            case let .success(dto):
                self.model?.updateCart(MallViewStateMapper.cart(dto))
            case let .failure(failure):
                if failure == .cartItemNotFound {
                    self.model?.updateCart(.empty)
                } else {
                    self.model?.displayBlockingError(failure)
                }
            }
        }
    }

    private func mutate(_ request: (@escaping (Result<MallCart, MallFailure>) -> Void) -> Void) {
        busy = true
        model?.setBusy(true)
        request { [weak self] result in
            guard let self = self else { return }
            self.busy = false
            self.model?.setBusy(false)
            switch result {
            case let .success(dto):
                self.model?.updateCart(MallViewStateMapper.cart(dto))
            case let .failure(failure):
                self.model?.displayError(failure)
                // 条目不存在（106003）：以服务端为准刷新购物车
                if failure == .cartItemNotFound {
                    self.load()
                }
            }
        }
    }
}

// MARK: - View

struct CartPage: View {
    @StateObject private var model: CartPageModel
    private let intent: CartPageIntentProtocol

    @StateObject private var login = MallLoginCoordinator()
    @State private var showCheckout = false

    init(service: MallServiceProtocol = RealMallService()) {
        let model = CartPageModel()
        _model = StateObject(wrappedValue: model)
        intent = CartPageIntent(model: model, service: service)
    }

    var body: some View {
        VStack(spacing: 0) {
            TopBackTitleBar(titleLocal: LocalizedStringKey("mall_cart"))
            content
            if model.contentState == .content {
                bottomBar
            }
        }
        .background(AppTheme.colors.background)
        // 页面自带 `TopBackTitleBar`；不隐藏系统导航栏会和它叠出两个返回按钮
        .navigationBarHidden(true)
        .onAppear {
            login.requireLogin {
                intent.viewOnAppear()
            }
        }
        .fullScreenCover(isPresented: $login.showLogin, onDismiss: {
            login.handleLoginDismissed()
        }) {
            LoginPage.buildMobileLogin()
        }
        .navigationDestination(isPresented: $showCheckout) {
            CheckoutPage.build(itemIds: Array(model.selectedItemIds))
        }
    }

    @ViewBuilder
    private var content: some View {
        switch model.contentState {
        case .loading:
            Spacer()
            MallLoadingView()
            Spacer()
        case .empty:
            Spacer()
            MallEmptyStateView(textKey: "mall_cart_empty")
            Spacer()
        case let .error(failure):
            Spacer()
            MallErrorStateView(failure: failure) { intent.onRefresh() }
            Spacer()
        case .content:
            ScrollView {
                VStack(spacing: 12) {
                    if let failure = model.presentationError {
                        MallErrorBanner(failure: failure) { intent.onDismissError() }
                    }
                    ForEach(model.cart.items) { item in
                        CartRow(item: item,
                                selected: model.selectedItemIds.contains(item.id),
                                onToggle: { intent.onToggleSelection(itemId: item.id) },
                                onDecrease: { intent.onChangeQuantity(itemId: item.id, quantity: item.quantity - 1) },
                                onIncrease: { intent.onChangeQuantity(itemId: item.id, quantity: item.quantity + 1) },
                                onRemove: { intent.onRemove(itemId: item.id) })
                    }
                    Spacer().frame(height: 20)
                }
                .padding(.horizontal, AppTheme.layout.margin)
                .padding(.top, 8)
            }
            .scrollIndicators(.hidden)
        }
    }

    private var bottomBar: some View {
        HStack(spacing: 12) {
            Button {
                intent.onToggleSelectAll()
            } label: {
                HStack(spacing: 6) {
                    AppIcon(systemName: model.isAllSelected ? "checkmark.circle.fill" : "circle")
                        .foregroundColor(model.isAllSelected ? AppTheme.colors.brand : AppTheme.colors.textTertiary)
                    Text(LocalizedStringKey("mall_select_all"))
                        .font(AppTheme.fonts.subtext)
                        .foregroundColor(AppTheme.colors.textSecondary)
                }
            }
            .buttonStyle(.plain)

            Spacer()

            VStack(alignment: .trailing, spacing: 2) {
                Text(LocalizedStringKey("mall_total"))
                    .font(.system(size: 10))
                    .foregroundColor(AppTheme.colors.textTertiary)
                Text(MallMoney.display(fen: model.selectedTotalFen) ?? MallMoney.display(fen: 0)!)
                    .font(.system(size: 16, weight: .bold, design: .rounded))
                    .foregroundColor(AppTheme.colors.brand)
            }

            Button {
                showCheckout = true
            } label: {
                Text(LocalizedStringKey("mall_checkout"))
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundColor(model.selectedItemIds.isEmpty ? AppTheme.colors.textTertiary : .black)
                    .padding(.horizontal, 22)
                    .padding(.vertical, 10)
                    .background(model.selectedItemIds.isEmpty ? AppTheme.colors.surface1 : AppTheme.colors.brand)
                    .cornerRadius(AppTheme.layout.radiusPanel)
            }
            .buttonStyle(.plain)
            .disabled(model.selectedItemIds.isEmpty || model.busy)
        }
        .padding(.horizontal, AppTheme.layout.margin)
        .padding(.vertical, 10)
        .background(AppTheme.colors.background)
    }
}

// MARK: - 行

private struct CartRow: View {
    let item: MallCartItemViewState
    let selected: Bool
    var onToggle: () -> Void
    var onDecrease: () -> Void
    var onIncrease: () -> Void
    var onRemove: () -> Void

    var body: some View {
        HStack(alignment: .top, spacing: 10) {
            Button(action: onToggle) {
                AppIcon(systemName: selected ? "checkmark.circle.fill" : "circle")
                    .foregroundColor(selected ? AppTheme.colors.brand : AppTheme.colors.textTertiary)
            }
            .buttonStyle(.plain)
            .padding(.top, 2)

            MallCoverImage(url: item.coverURL, height: 76, cornerRadius: AppTheme.layout.radiusBadge)
                .frame(width: 76)

            VStack(alignment: .leading, spacing: 6) {
                Text(item.title)
                    .font(.system(size: 14, weight: .medium))
                    .foregroundColor(AppTheme.colors.textPrimary)
                    .lineLimit(2)

                if !item.isOnSale {
                    Text(LocalizedStringKey("mall_product_off_sale"))
                        .font(.system(size: 10))
                        .foregroundColor(AppTheme.colors.textTertiary)
                }

                HStack {
                    Text(item.priceText ?? "")
                        .font(.system(size: 14, weight: .bold, design: .rounded))
                        .foregroundColor(AppTheme.colors.brand)
                    Spacer()
                    quantityControl
                }

                HStack {
                    Spacer()
                    Button(action: onRemove) {
                        AppIcon(systemName: "trash")
                            .font(.system(size: 12))
                            .foregroundColor(AppTheme.colors.textTertiary)
                    }
                    .buttonStyle(.plain)
                }
            }
        }
        .padding(10)
        .background(AppTheme.colors.surface1)
        .cornerRadius(AppTheme.layout.radiusCard)
    }

    private var quantityControl: some View {
        HStack(spacing: 8) {
            Button(action: onDecrease) {
                AppIcon(systemName: "minus")
                    .font(.system(size: 10, weight: .bold))
                    .frame(width: 20, height: 20)
                    .background(AppTheme.colors.background)
                    .cornerRadius(AppTheme.layout.radiusBadge)
            }
            .buttonStyle(.plain)
            .disabled(item.quantity <= 1)

            Text("\(item.quantity)")
                .font(.system(size: 13, weight: .medium))
                .foregroundColor(AppTheme.colors.textPrimary)
                .frame(minWidth: 18)

            Button(action: onIncrease) {
                AppIcon(systemName: "plus")
                    .font(.system(size: 10, weight: .bold))
                    .frame(width: 20, height: 20)
                    .background(AppTheme.colors.background)
                    .cornerRadius(AppTheme.layout.radiusBadge)
            }
            .buttonStyle(.plain)
        }
        .foregroundColor(AppTheme.colors.textPrimary)
    }
}

// MARK: - Build

extension CartPage {
    static func build() -> some View {
        CartPage()
    }
}
