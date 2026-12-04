//
//  OrderPage.swift
//  iov
//
//  Created by CR IOS-APP-DSN-CR-018 on 2026/12/03.
//

import SwiftUI

// MARK: - Types

enum OrderPageTypes {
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

protocol OrderPageModelStateProtocol {
    var contentState: OrderPageTypes.Model.ContentState { get }
    var orders: [MallOrderViewState] { get }
    var hasMore: Bool { get }
    var isLoadingMore: Bool { get }
    var busyOrderId: String? { get }
    var detail: MallOrderViewState? { get }
    var presentationError: MallFailure? { get }
}

protocol OrderPageModelActionProtocol: MviModelActionProtocol {
    func displayLoading()
    func displayEmpty()
    func updateOrders(_ orders: [MallOrderViewState], hasMore: Bool, append: Bool)
    func setLoadingMore(_ loading: Bool)
    func setBusyOrder(_ orderId: String?)
    func updateDetail(_ order: MallOrderViewState?)
    func displayError(_ failure: MallFailure)
    func displayBlockingError(_ failure: MallFailure)
    func clearError()
}

protocol OrderPageIntentProtocol: MviIntentProtocol {
    func viewOnAppear()
    func onRefresh()
    func onLoadMore()
    func onTapOrder(orderId: String)
    func onCloseDetail()
    func onPay(orderId: String)
    func onCancel(orderId: String)
    func onDismissError()
}

// MARK: - Model

final class OrderPageModel: ObservableObject, OrderPageModelStateProtocol, OrderPageModelActionProtocol {
    @Published private(set) var contentState: OrderPageTypes.Model.ContentState = .loading
    @Published private(set) var orders: [MallOrderViewState] = []
    @Published private(set) var hasMore = false
    @Published private(set) var isLoadingMore = false
    @Published private(set) var busyOrderId: String?
    @Published private(set) var detail: MallOrderViewState?
    @Published private(set) var presentationError: MallFailure?

    private var loadedIds: Set<String> = []

    func displayLoading() {
        contentState = .loading
        presentationError = nil
    }

    func displayEmpty() { contentState = .empty }

    func updateOrders(_ orders: [MallOrderViewState], hasMore: Bool, append: Bool) {
        if append {
            let fresh = orders.filter { loadedIds.insert($0.orderId).inserted }
            self.orders.append(contentsOf: fresh)
        } else {
            loadedIds = Set(orders.map(\.orderId))
            self.orders = orders
        }
        self.hasMore = hasMore
        contentState = self.orders.isEmpty ? .empty : .content
    }

    func setLoadingMore(_ loading: Bool) { isLoadingMore = loading }
    func setBusyOrder(_ orderId: String?) { busyOrderId = orderId }
    func updateDetail(_ order: MallOrderViewState?) {
        detail = order
        // 详情返回的权威状态同步回列表
        guard let order = order, let index = orders.firstIndex(where: { $0.orderId == order.orderId }) else { return }
        orders[index] = order
    }
    func displayError(_ failure: MallFailure) { presentationError = failure }
    func displayError(text: String) { presentationError = .other(code: "", message: text) }
    func displayBlockingError(_ failure: MallFailure) { contentState = .error(failure) }
    func clearError() { presentationError = nil }
}

// MARK: - Intent

final class OrderPageIntent: OrderPageIntentProtocol {
    private weak var model: OrderPageModel?
    private let service: MallServiceProtocol
    private var didLoad = false
    private var page = 0
    private var total: Int64 = 0
    private var loading = false

    init(model: OrderPageModel, service: MallServiceProtocol = RealMallService()) {
        self.model = model
        self.service = service
    }

    func viewOnAppear() {
        guard !didLoad else { return }
        didLoad = true
        load(page: 0, append: false)
    }

    func onRefresh() {
        load(page: 0, append: false)
    }

    func onLoadMore() {
        guard hasMore, !loading else { return }
        load(page: page + 1, append: true)
    }

    func onTapOrder(orderId: String) {
        service.orderDetail(orderId: orderId) { [weak self] result in
            guard let self = self else { return }
            switch result {
            case let .success(dto):
                self.model?.updateDetail(MallViewStateMapper.order(dto))
            case let .failure(failure):
                self.model?.displayError(failure)
            }
        }
    }

    func onCloseDetail() {
        model?.updateDetail(nil)
    }

    func onPay(orderId: String) {
        mutate(orderId: orderId) { [weak self] completion in
            self?.service.payOrder(orderId: orderId, completion: completion)
        }
    }

    func onCancel(orderId: String) {
        mutate(orderId: orderId) { [weak self] completion in
            self?.service.cancelOrder(orderId: orderId, completion: completion)
        }
    }

    func onDismissError() {
        model?.clearError()
    }

    private var hasMore: Bool { Int64((page + 1) * MallPaging.pageSize) < total }

    private func load(page: Int, append: Bool) {
        guard !loading else { return }
        loading = true
        if append {
            model?.setLoadingMore(true)
        } else if model?.orders.isEmpty ?? true {
            model?.displayLoading()
        }
        service.orders(page: page, size: MallPaging.pageSize) { [weak self] result in
            guard let self = self else { return }
            self.loading = false
            self.model?.setLoadingMore(false)
            switch result {
            case let .success(dto):
                let orders = MallViewStateMapper.orders(dto.items ?? [])
                self.page = page
                self.total = dto.total ?? Int64(orders.count)
                self.model?.updateOrders(orders, hasMore: self.hasMore, append: append)
            case let .failure(failure):
                if append || !self.modelSnapshotIsEmpty {
                    self.model?.displayError(failure)
                } else {
                    self.model?.displayBlockingError(failure)
                }
            }
        }
    }

    private var modelSnapshotIsEmpty: Bool {
        // 首屏失败才阻塞；已有内容时失败仅提示
        guard let model = model else { return true }
        return model.orders.isEmpty
    }

    private func mutate(orderId: String,
                        request: (@escaping (Result<MallOrder, MallFailure>) -> Void) -> Void) {
        guard model?.busyOrderId == nil else { return }
        model?.setBusyOrder(orderId)
        request { [weak self] result in
            guard let self = self else { return }
            self.model?.setBusyOrder(nil)
            switch result {
            case let .success(dto):
                if let order = MallViewStateMapper.order(dto) {
                    self.model?.updateDetail(order)
                }
                self.onRefresh()
            case let .failure(failure):
                self.model?.displayError(failure)
            }
        }
    }
}

// MARK: - View

struct OrderPage: View {
    @StateObject private var model: OrderPageModel
    private let intent: OrderPageIntentProtocol

    init(service: MallServiceProtocol = RealMallService()) {
        let model = OrderPageModel()
        _model = StateObject(wrappedValue: model)
        intent = OrderPageIntent(model: model, service: service)
    }

    var body: some View {
        VStack(spacing: 0) {
            TopBackTitleBar(titleLocal: LocalizedStringKey("mall_orders"))
            content
        }
        .background(AppTheme.colors.background)
        // 页面自带 `TopBackTitleBar`；不隐藏系统导航栏会和它叠出两个返回按钮
        .navigationBarHidden(true)
        .onAppear { intent.viewOnAppear() }
        .navigationDestination(isPresented: Binding(
            get: { model.detail != nil },
            set: { if !$0 { intent.onCloseDetail() } }
        )) {
            if let order = model.detail {
                OrderDetailView(order: order,
                                busy: model.busyOrderId == order.orderId,
                                onPay: { intent.onPay(orderId: order.orderId) },
                                onCancel: { intent.onCancel(orderId: order.orderId) })
            }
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
            MallEmptyStateView(textKey: "mall_orders_empty")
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
                    ForEach(model.orders) { order in
                        OrderRow(order: order) {
                            intent.onTapOrder(orderId: order.orderId)
                        }
                        .onAppear {
                            guard model.hasMore, !model.isLoadingMore, order.orderId == model.orders.last?.orderId else { return }
                            intent.onLoadMore()
                        }
                    }
                    if model.hasMore {
                        MallLoadMoreFooter(isLoading: model.isLoadingMore)
                    }
                    Spacer().frame(height: 20)
                }
                .padding(.horizontal, AppTheme.layout.margin)
                .padding(.top, 8)
            }
            .scrollIndicators(.hidden)
        }
    }
}

// MARK: - 行

private struct OrderRow: View {
    let order: MallOrderViewState
    var action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Text(order.orderNo)
                        .font(AppTheme.fonts.subtext)
                        .foregroundColor(AppTheme.colors.textSecondary)
                    Spacer()
                    Text(LocalizedStringKey(order.status.titleKey))
                        .font(.system(size: 12, weight: .semibold))
                        .foregroundColor(statusColor)
                }
                ForEach(order.items.prefix(2)) { item in
                    HStack {
                        Text(item.title)
                            .font(.system(size: 13))
                            .foregroundColor(AppTheme.colors.textPrimary)
                            .lineLimit(1)
                        Spacer()
                        Text("×\(item.quantity)")
                            .font(AppTheme.fonts.subtext)
                            .foregroundColor(AppTheme.colors.textSecondary)
                    }
                }
                HStack {
                    Text(String(format: NSLocalizedString("mall_items_count", comment: ""), order.itemQuantity))
                        .font(.system(size: 11))
                        .foregroundColor(AppTheme.colors.textTertiary)
                    Spacer()
                    Text(order.totalAmountText ?? "")
                        .font(.system(size: 15, weight: .bold, design: .rounded))
                        .foregroundColor(AppTheme.colors.brand)
                }
            }
            .padding(12)
            .background(AppTheme.colors.surface1)
            .cornerRadius(AppTheme.layout.radiusCard)
        }
        .buttonStyle(.plain)
    }

    private var statusColor: Color {
        switch order.status {
        case .pendingPayment: return AppTheme.colors.brand
        case .paid, .finished: return AppTheme.colors.electric
        case .cancelled: return AppTheme.colors.textTertiary
        case .unknown: return AppTheme.colors.textSecondary
        }
    }
}

// MARK: - 详情

struct OrderDetailView: View {
    let order: MallOrderViewState
    let busy: Bool
    var onPay: () -> Void
    var onCancel: () -> Void

    var body: some View {
        VStack(spacing: 0) {
            TopBackTitleBar(titleLocal: LocalizedStringKey("mall_order_detail"))
            ScrollView {
                VStack(alignment: .leading, spacing: 12) {
                    statusCard
                    if order.hasAddressSnapshot { addressCard }
                    itemsCard
                    Spacer().frame(height: 16)
                }
                .padding(.horizontal, AppTheme.layout.margin)
                .padding(.top, 8)
            }
            .scrollIndicators(.hidden)
            if order.status.canPay || order.status.canCancel {
                actions
            }
        }
        .background(AppTheme.colors.background)
    }

    private var statusCard: some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(LocalizedStringKey(order.status.titleKey))
                .font(AppTheme.fonts.title1)
                .foregroundColor(AppTheme.colors.textPrimary)
            Text(order.orderNo)
                .font(AppTheme.fonts.subtext)
                .foregroundColor(AppTheme.colors.textSecondary)
            if let created = order.createdAt, let date = Self.date(ms: created) {
                Text(String(format: NSLocalizedString("mall_order_created_at", comment: ""), Self.format(date)))
                    .font(AppTheme.fonts.subtext)
                    .foregroundColor(AppTheme.colors.textTertiary)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(12)
        .background(AppTheme.colors.surface1)
        .cornerRadius(AppTheme.layout.radiusCard)
    }

    private var addressCard: some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack(spacing: 8) {
                Text(order.receiverName ?? "")
                    .font(.system(size: 14, weight: .semibold))
                    .foregroundColor(AppTheme.colors.textPrimary)
                Text(order.receiverPhone ?? "")
                    .font(AppTheme.fonts.subtext)
                    .foregroundColor(AppTheme.colors.textSecondary)
            }
            Text(order.receiverAddress ?? "")
                .font(AppTheme.fonts.subtext)
                .foregroundColor(AppTheme.colors.textSecondary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(12)
        .background(AppTheme.colors.surface1)
        .cornerRadius(AppTheme.layout.radiusCard)
    }

    private var itemsCard: some View {
        VStack(spacing: 0) {
            ForEach(order.items) { item in
                HStack(spacing: 10) {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(item.title)
                            .font(.system(size: 13))
                            .foregroundColor(AppTheme.colors.textPrimary)
                        Text("\(item.priceText ?? "") ×\(item.quantity)")
                            .font(AppTheme.fonts.subtext)
                            .foregroundColor(AppTheme.colors.textSecondary)
                    }
                    Spacer()
                    Text(item.amountText ?? "")
                        .font(.system(size: 13, weight: .medium))
                        .foregroundColor(AppTheme.colors.textPrimary)
                }
                .padding(.vertical, 10)
                if item.id != order.items.last?.id {
                    Divider().background(AppTheme.colors.borderSubtle)
                }
            }
            Divider().background(AppTheme.colors.borderSubtle)
            HStack {
                Text(LocalizedStringKey("mall_total"))
                    .font(AppTheme.fonts.body)
                    .foregroundColor(AppTheme.colors.textSecondary)
                Spacer()
                Text(order.totalAmountText ?? "")
                    .font(.system(size: 18, weight: .bold, design: .rounded))
                    .foregroundColor(AppTheme.colors.brand)
            }
            .padding(.vertical, 12)
        }
        .padding(.horizontal, 12)
        .background(AppTheme.colors.surface1)
        .cornerRadius(AppTheme.layout.radiusCard)
    }

    private var actions: some View {
        HStack(spacing: 12) {
            if order.status.canCancel {
                Button(action: onCancel) {
                    Text(LocalizedStringKey("mall_cancel_order"))
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundColor(AppTheme.colors.textPrimary)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 12)
                        .background(AppTheme.colors.surface1)
                        .cornerRadius(AppTheme.layout.radiusPanel)
                }
                .buttonStyle(.plain)
                .disabled(busy)
            }
            if order.status.canPay {
                Button(action: onPay) {
                    Text(LocalizedStringKey("mall_pay_now"))
                        .font(.system(size: 14, weight: .semibold))
                        .foregroundColor(AppTheme.colors.onBrand)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 12)
                        .background(AppTheme.colors.brand)
                        .cornerRadius(AppTheme.layout.radiusPanel)
                }
                .buttonStyle(.plain)
                .disabled(busy)
            }
        }
        .padding(.horizontal, AppTheme.layout.margin)
        .padding(.vertical, 10)
    }

    static func date(ms: Int64) -> Date? {
        guard ms > 0 else { return nil }
        return Date(timeIntervalSince1970: Double(ms) / 1000)
    }

    static func format(_ date: Date) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "zh_CN")
        formatter.dateFormat = "yyyy-MM-dd HH:mm"
        return formatter.string(from: date)
    }
}

// MARK: - Build

extension OrderPage {
    static func build() -> some View {
        OrderPage()
    }
}
