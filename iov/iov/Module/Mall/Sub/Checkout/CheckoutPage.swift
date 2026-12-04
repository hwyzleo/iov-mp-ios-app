//
//  CheckoutPage.swift
//  iov
//
//  Created by CR IOS-APP-DSN-CR-018 on 2026/12/03.
//

import SwiftUI

// MARK: - Types

enum CheckoutPageTypes {
    enum Model {
        enum ContentState: Equatable {
            case loading
            case content
            case error(MallFailure)
        }
    }
}

// MARK: - State

protocol CheckoutPageModelStateProtocol {
    var contentState: CheckoutPageTypes.Model.ContentState { get }
    var items: [MallCartItemViewState] { get }
    var totalFen: Int64 { get }
    var addresses: [MallAddressViewState] { get }
    var selectedAddressId: String? { get }
    var submitting: Bool { get }
    var resultOrder: MallOrderViewState? { get }
    var presentationError: MallFailure? { get }
}

protocol CheckoutPageModelActionProtocol: MviModelActionProtocol {
    func displayLoading()
    func updateItems(_ items: [MallCartItemViewState], totalFen: Int64)
    func updateAddresses(_ addresses: [MallAddressViewState], selectedId: String?)
    func selectAddress(id: String?)
    func setSubmitting(_ submitting: Bool)
    func updateResult(_ order: MallOrderViewState)
    func displayError(_ failure: MallFailure)
    func displayBlockingError(_ failure: MallFailure)
    func clearError()
}

protocol CheckoutPageIntentProtocol: MviIntentProtocol {
    func viewOnAppear()
    func onSelectAddress(id: String?)
    func onSubmit()
    func onDismissError()
}

// MARK: - Model

final class CheckoutPageModel: ObservableObject, CheckoutPageModelStateProtocol, CheckoutPageModelActionProtocol {
    @Published private(set) var contentState: CheckoutPageTypes.Model.ContentState = .loading
    @Published private(set) var items: [MallCartItemViewState] = []
    @Published private(set) var totalFen: Int64 = 0
    @Published private(set) var addresses: [MallAddressViewState] = []
    @Published private(set) var selectedAddressId: String?
    @Published private(set) var submitting = false
    @Published private(set) var resultOrder: MallOrderViewState?
    @Published private(set) var presentationError: MallFailure?

    func displayLoading() { contentState = .loading }
    func updateItems(_ items: [MallCartItemViewState], totalFen: Int64) {
        self.items = items
        self.totalFen = totalFen
    }
    func updateAddresses(_ addresses: [MallAddressViewState], selectedId: String?) {
        self.addresses = addresses
        if let selectedId = selectedId, addresses.contains(where: { $0.addressId == selectedId }) {
            selectedAddressId = selectedId
        } else {
            selectedAddressId = addresses.first(where: \.isDefault)?.addressId ?? addresses.first?.addressId
        }
        if case .error = contentState {
            return
        }
        contentState = .content
    }
    func selectAddress(id: String?) { selectedAddressId = id }
    func setSubmitting(_ submitting: Bool) { self.submitting = submitting }
    func updateResult(_ order: MallOrderViewState) { resultOrder = order }
    func displayError(_ failure: MallFailure) { presentationError = failure }
    func displayError(text: String) { presentationError = .other(code: "", message: text) }
    func displayBlockingError(_ failure: MallFailure) { contentState = .error(failure) }
    func clearError() { presentationError = nil }
}

// MARK: - Intent

final class CheckoutPageIntent: CheckoutPageIntentProtocol {
    private weak var model: CheckoutPageModel?
    private let service: MallServiceProtocol
    private let itemIds: [String]
    private var didLoad = false

    init(itemIds: [String], model: CheckoutPageModel, service: MallServiceProtocol = RealMallService()) {
        self.itemIds = itemIds
        self.model = model
        self.service = service
    }

    func viewOnAppear() {
        guard !didLoad else { return }
        didLoad = true
        model?.displayLoading()
        loadCart()
        loadAddresses()
    }

    func onSelectAddress(id: String?) {
        model?.selectAddress(id: id)
    }

    func onSubmit() {
        guard let model = model, !model.submitting else { return }
        guard !itemIds.isEmpty else {
            model.displayError(.invalidArgument(nil))
            return
        }
        model.setSubmitting(true)
        service.createOrder(itemIds: itemIds, addressId: model.selectedAddressId) { [weak self] result in
            guard let self = self else { return }
            switch result {
            case let .success(dto):
                guard let order = MallViewStateMapper.order(dto) else {
                    self.model?.setSubmitting(false)
                    self.model?.displayError(.invalidResponse)
                    return
                }
                self.pay(order: order)
            case let .failure(failure):
                self.model?.setSubmitting(false)
                self.model?.displayError(failure)
            }
        }
    }

    func onDismissError() {
        model?.clearError()
    }

    private func pay(order: MallOrderViewState) {
        service.payOrder(orderId: order.orderId) { [weak self] result in
            guard let self = self else { return }
            self.model?.setSubmitting(false)
            switch result {
            case let .success(dto):
                guard let paid = MallViewStateMapper.order(dto) else {
                    self.model?.displayError(.invalidResponse)
                    return
                }
                self.model?.updateResult(paid)
            case let .failure(failure):
                // 下单已成功、支付失败：以服务端订单为准展示，不伪造已支付
                self.model?.displayError(failure)
                self.model?.updateResult(order)
            }
        }
    }

    private func loadCart() {
        service.cart { [weak self] result in
            guard let self = self else { return }
            switch result {
            case let .success(dto):
                let cart = MallViewStateMapper.cart(dto)
                let selected = cart.items.filter { self.itemIds.contains($0.itemId) }
                let total = selected.reduce(Int64(0)) { partial, item in
                    partial + (item.amountFen ?? MallMoney.amount(priceFen: item.priceFen, quantity: item.quantity) ?? 0)
                }
                self.model?.updateItems(selected, totalFen: total)
            case let .failure(failure):
                self.model?.displayBlockingError(failure)
            }
        }
    }

    private func loadAddresses() {
        service.addresses { [weak self] result in
            guard let self = self else { return }
            switch result {
            case let .success(dtos):
                self.model?.updateAddresses(MallViewStateMapper.addresses(dtos), selectedId: nil)
            case let .failure(failure):
                // 地址为可选：读取失败不阻断下单，仅提示
                self.model?.displayError(failure)
                self.model?.updateAddresses([], selectedId: nil)
            }
        }
    }
}

// MARK: - View

struct CheckoutPage: View {
    @StateObject private var model: CheckoutPageModel
    private let intent: CheckoutPageIntentProtocol

    @Environment(\.dismiss) private var dismiss
    @State private var showAddressPicker = false
    @State private var showOrders = false

    init(itemIds: [String], service: MallServiceProtocol = RealMallService()) {
        let model = CheckoutPageModel()
        _model = StateObject(wrappedValue: model)
        intent = CheckoutPageIntent(itemIds: itemIds, model: model, service: service)
    }

    var body: some View {
        VStack(spacing: 0) {
            TopBackTitleBar(titleLocal: LocalizedStringKey("mall_checkout"))
            if let order = model.resultOrder {
                result(order)
            } else {
                content
                submitBar
            }
        }
        .background(AppTheme.colors.background)
        // 页面自带 `TopBackTitleBar`；不隐藏系统导航栏会和它叠出两个返回按钮
        .navigationBarHidden(true)
        .onAppear { intent.viewOnAppear() }
        .sheet(isPresented: $showAddressPicker) {
            AddressPage.build { address in
                intent.onSelectAddress(id: address.addressId)
                showAddressPicker = false
            }
        }
        .navigationDestination(isPresented: $showOrders) {
            OrderPage.build()
        }
    }

    @ViewBuilder
    private var content: some View {
        switch model.contentState {
        case .loading:
            Spacer()
            MallLoadingView()
            Spacer()
        case let .error(failure):
            Spacer()
            MallErrorStateView(failure: failure) { intent.viewOnAppear() }
            Spacer()
        case .content:
            ScrollView {
                VStack(spacing: 12) {
                    if let failure = model.presentationError {
                        MallErrorBanner(failure: failure) { intent.onDismissError() }
                    }
                    addressCard
                    itemsCard
                    Spacer().frame(height: 20)
                }
                .padding(.horizontal, AppTheme.layout.margin)
                .padding(.top, 8)
            }
            .scrollIndicators(.hidden)
        }
    }

    private var addressCard: some View {
        Button {
            showAddressPicker = true
        } label: {
            HStack(alignment: .top, spacing: 10) {
                AppIcon(systemName: "mappin.and.ellipse")
                    .foregroundColor(AppTheme.colors.brand)
                if let address = selectedAddress {
                    VStack(alignment: .leading, spacing: 4) {
                        HStack(spacing: 8) {
                            Text(address.receiverName)
                                .font(.system(size: 14, weight: .semibold))
                                .foregroundColor(AppTheme.colors.textPrimary)
                            Text(address.phone)
                                .font(AppTheme.fonts.subtext)
                                .foregroundColor(AppTheme.colors.textSecondary)
                        }
                        Text(address.fullAddress)
                            .font(AppTheme.fonts.subtext)
                            .foregroundColor(AppTheme.colors.textSecondary)
                            .multilineTextAlignment(.leading)
                    }
                } else {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(LocalizedStringKey("mall_select_address"))
                            .font(AppTheme.fonts.body)
                            .foregroundColor(AppTheme.colors.textPrimary)
                        Text(LocalizedStringKey("mall_address_optional_hint"))
                            .font(AppTheme.fonts.subtext)
                            .foregroundColor(AppTheme.colors.textTertiary)
                    }
                }
                Spacer()
                AppIcon(systemName: "chevron.right")
                    .font(.system(size: 12))
                    .foregroundColor(AppTheme.colors.textTertiary)
            }
            .padding(12)
            .background(AppTheme.colors.surface1)
            .cornerRadius(AppTheme.layout.radiusCard)
        }
        .buttonStyle(.plain)
    }

    private var itemsCard: some View {
        VStack(spacing: 0) {
            ForEach(model.items) { item in
                HStack(spacing: 10) {
                    MallCoverImage(url: item.coverURL, height: 56, cornerRadius: AppTheme.layout.radiusHard)
                        .frame(width: 56)
                    VStack(alignment: .leading, spacing: 4) {
                        Text(item.title)
                            .font(.system(size: 13))
                            .foregroundColor(AppTheme.colors.textPrimary)
                            .lineLimit(2)
                        Text("×\(item.quantity)")
                            .font(AppTheme.fonts.subtext)
                            .foregroundColor(AppTheme.colors.textSecondary)
                    }
                    Spacer()
                    Text(item.amountText ?? item.priceText ?? "")
                        .font(.system(size: 13, weight: .medium))
                        .foregroundColor(AppTheme.colors.textPrimary)
                }
                .padding(.vertical, 10)
                if item.id != model.items.last?.id {
                    Divider().background(AppTheme.colors.borderSubtle)
                }
            }
            Divider().background(AppTheme.colors.borderSubtle)
            HStack {
                Text(LocalizedStringKey("mall_total"))
                    .font(AppTheme.fonts.body)
                    .foregroundColor(AppTheme.colors.textSecondary)
                Spacer()
                Text(MallMoney.display(fen: model.totalFen) ?? "")
                    .font(.system(size: 18, weight: .bold, design: .rounded))
                    .foregroundColor(AppTheme.colors.brand)
            }
            .padding(.vertical, 12)
        }
        .padding(.horizontal, 12)
        .background(AppTheme.colors.surface1)
        .cornerRadius(AppTheme.layout.radiusCard)
    }

    private var submitBar: some View {
        VStack(spacing: 8) {
            Text(LocalizedStringKey("mall_mock_pay_hint"))
                .font(.system(size: 10))
                .foregroundColor(AppTheme.colors.textTertiary)
            MallPrimaryButton(titleKey: model.submitting ? "mall_submitting" : "mall_submit_and_pay",
                              enabled: !model.submitting && !model.items.isEmpty) {
                intent.onSubmit()
            }
        }
        .padding(.horizontal, AppTheme.layout.margin)
        .padding(.vertical, 10)
    }

    private func result(_ order: MallOrderViewState) -> some View {
        VStack(spacing: 16) {
            Spacer()
            AppIcon(systemName: order.status == .paid || order.status == .finished ? "checkmark.circle.fill" : "clock.badge.exclamationmark")
                .font(.system(size: 54))
                .foregroundColor(order.status == .paid || order.status == .finished ? AppTheme.colors.brand : AppTheme.colors.textSecondary)
            Text(LocalizedStringKey(order.status.titleKey))
                .font(AppTheme.fonts.title1)
                .foregroundColor(AppTheme.colors.textPrimary)
            Text(order.orderNo)
                .font(AppTheme.fonts.subtext)
                .foregroundColor(AppTheme.colors.textSecondary)
            if let total = order.totalAmountText {
                Text(total)
                    .font(.system(size: 20, weight: .bold, design: .rounded))
                    .foregroundColor(AppTheme.colors.brand)
            }
            Spacer()
            HStack(spacing: 12) {
                Button {
                    dismiss()
                } label: {
                    Text(LocalizedStringKey("mall_back_to_mall"))
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundColor(AppTheme.colors.textPrimary)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 12)
                        .background(AppTheme.colors.surface1)
                        .cornerRadius(AppTheme.layout.radiusPanel)
                }
                .buttonStyle(.plain)

                Button {
                    showOrders = true
                } label: {
                    Text(LocalizedStringKey("mall_view_orders"))
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundColor(AppTheme.colors.onBrand)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 12)
                        .background(AppTheme.colors.brand)
                        .cornerRadius(AppTheme.layout.radiusPanel)
                }
                .buttonStyle(.plain)
            }
            .padding(.horizontal, AppTheme.layout.margin)
            .padding(.bottom, 16)
        }
    }

    private var selectedAddress: MallAddressViewState? {
        model.addresses.first { $0.addressId == model.selectedAddressId }
    }
}

// MARK: - Build

extension CheckoutPage {
    static func build(itemIds: [String]) -> some View {
        CheckoutPage(itemIds: itemIds)
    }
}
