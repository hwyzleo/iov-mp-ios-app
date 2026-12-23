//
//  VehicleModel.swift
//  iov
//
//  Created by hwyz_leo on 2024/9/1.
//

import SwiftUI

final class MarketingIndexModel: ObservableObject, MarketingIndexModelStateProtocol {
    @Published var contentState: MarketingTypes.Model.MarketingIndexContentState = .content
    @Published var saleModelList: [SaleModelMp] = []
    @Published var selectedSaleModelIndex: Int = 0
}

// MARK: - Action Protocol

extension MarketingIndexModel: MarketingIndexModelActionProtocol {
    func displayError(text: String) {
        contentState = .error(text: text)
    }
    func displayLoading() {
        contentState = .loading
    }
    func displayNoOrder() {
        contentState = .content
    }
    func displaySaleModelList(saleModelList: [SaleModelMp]) {
        self.saleModelList = saleModelList
        // 静默刷新时保持当前选中车型（不再每次回到第一台车）
        if saleModelList.isEmpty || !saleModelList.indices.contains(selectedSaleModelIndex) {
            self.selectedSaleModelIndex = 0
        }
        contentState = .content
    }
    func selectSaleModel(index: Int) {
        guard index >= 0 && index < saleModelList.count else { return }
        self.selectedSaleModelIndex = index
    }
    func getCurrentSaleModel() -> SaleModelMp? {
        guard selectedSaleModelIndex >= 0 && selectedSaleModelIndex < saleModelList.count else { return nil }
        return saleModelList[selectedSaleModelIndex]
    }
}

// MARK: - Route

extension MarketingIndexModel: MarketingIndexModelRouterProtocol {
    func routeToModelVariantSelection() {
    }
    func routeToModelConfig() {
    }
    func routeToOrderDetail() {
    }
    func routeToLogin() {
    }
    func closeScreen() {
    }
}

extension MarketingTypes.Model {
    enum MarketingIndexContentState {
        case loading
        case content
        case error(text: String)
    }
}

// MARK: - 纯逻辑：心愿单取数

/// 心愿单详情取数 id：优先路由传入，其次当前选中车辆；空白一律视为不可用（不发请求）。
enum MarketingWishlistLookup {
    static func id(routeOrderNo: String, currentVehicleId: String?) -> String? {
        let trimmedRoute = routeOrderNo.trimmingCharacters(in: .whitespacesAndNewlines)
        if !trimmedRoute.isEmpty { return trimmedRoute }
        guard let current = currentVehicleId?.trimmingCharacters(in: .whitespacesAndNewlines),
              !current.isEmpty else {
            return nil
        }
        return current
    }

    /// 当前选中车辆**且确实是心愿单**时才返回 id。
    /// 订单 / 已交付车辆返回 nil，避免用订单号去请求 `/wishlist/{id}`（服务端 201011）。
    static func currentWishlistId() -> String? {
        guard let vehicle = VehicleManager.shared.getCurrentVehicle(),
              vehicle.type == .WISHLIST else {
            return nil
        }
        let id = vehicle.id.trimmingCharacters(in: .whitespacesAndNewlines)
        return id.isEmpty ? nil : id
    }
}
