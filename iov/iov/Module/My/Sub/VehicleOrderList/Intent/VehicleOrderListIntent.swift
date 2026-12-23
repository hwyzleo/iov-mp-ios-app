//
//  VehicleOrderListIntent.swift
//  iov
//
//  Created by CR IOS-APP-DSN-CR-038 on 2026/12/23.
//

import Foundation

/// 「购车订单」列表 Intent（IOS-APP-DSN-CR-038）。
///
/// 纪律：
/// - 只消费 VSO 既有契约 `getValidVehicleSaleOrderList`，不本地伪造订单；
/// - 点击条目进入既有订单详情（`order.detail` 路由）续办，锁单/尾款/取消/重新支付等复用既有能力；
/// - 状态以服务端 `orderState` 为准，本地只做展示映射。
final class VehicleOrderListIntent: MviIntentProtocol, VehicleOrderListIntentProtocol {

    private weak var modelAction: VehicleOrderListModelActionProtocol?
    private weak var modelRouter: VehicleOrderListModelRouterProtocol?

    private let service: MarketingServiceProtocol

    /// 首屏是否已成功发起过（`viewOnAppear` 可能被重复触发）
    private var didLoad = false

    init(model: VehicleOrderListModelActionProtocol & VehicleOrderListModelRouterProtocol,
         service: MarketingServiceProtocol = AppDependencies.shared.marketingService) {
        self.modelAction = model
        self.modelRouter = model
        self.service = service
    }

    // MARK: - 生命周期

    func viewOnAppear() {
        guard !didLoad else { return }
        didLoad = true
        load()
    }

    func onRetry() {
        load()
    }

    func onTapOrder(_ item: VehicleOrderListItemViewState) {
        let trimmed = item.orderNo.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        let initialView = VehicleOrderDetailInitialView(orderState: item.orderState) ?? .order
        modelRouter?.routeToOrderDetail(orderNo: trimmed, initialView: initialView)
    }

    // MARK: - 私有流程

    private func load() {
        modelAction?.setLoading(true)
        modelAction?.displayLoading()
        service.getValidVehicleSaleOrderList { [weak self] result in
            self?.modelAction?.setLoading(false)
            switch result {
            case .success(let res):
                guard res.isSuccess, let list = res.data else {
                    self?.modelAction?.displayError(text: res.message ?? "请求异常")
                    return
                }
                let items = list.map { VehicleOrderListItemViewState.map($0) }
                self?.modelAction?.setItems(items)
                self?.modelAction?.setContentState(.content)
            case .failure:
                self?.modelAction?.displayError(text: "请求异常")
            }
        }
    }
}
