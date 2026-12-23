//
//  VehicleOrderListModel.swift
//  iov
//
//  Created by CR IOS-APP-DSN-CR-038 on 2026/12/23.
//

import SwiftUI

final class VehicleOrderListModel: ObservableObject, VehicleOrderListModelStateProtocol {
    @Published private(set) var contentState: VehicleOrderListTypes.Model.ContentState = .loading
    @Published private(set) var items: [VehicleOrderListItemViewState] = []
    @Published private(set) var isLoading: Bool = false
}

// MARK: - Action Protocol

extension VehicleOrderListModel: VehicleOrderListModelActionProtocol {
    func displayLoading() {
        contentState = .loading
    }

    func displayError(text: String) {
        contentState = .error
    }

    func setItems(_ items: [VehicleOrderListItemViewState]) {
        self.items = items
    }

    func setContentState(_ state: VehicleOrderListTypes.Model.ContentState) {
        contentState = state
    }

    func setLoading(_ loading: Bool) {
        isLoading = loading
    }
}

// MARK: - Route

extension VehicleOrderListModel: VehicleOrderListModelRouterProtocol {
    func closeScreen() {
        AppRouter.shared.pop()
    }

    func routeToOrderDetail(orderNo: String, initialView: VehicleOrderDetailInitialView) {
        AppRouter.shared.push(.marketing(.orderDetail(orderNo: orderNo, initialView: initialView)))
    }
}
