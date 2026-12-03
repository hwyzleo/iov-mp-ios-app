//
//  VehicleModel.swift
//  iov
//
//  Created by hwyz_leo on 2024/9/1.
//

import SwiftUI

final class MarketingIndexModel: ObservableObject, MarketingIndexModelStateProtocol {
    @Published var contentState: MarketingTypes.Model.MarketingIndexContentState = .content
    @Published var hasOrder: Bool = false
    /// 当前选择车辆的类型
    @Published var currentVehicleType: VehicleType = .ACTIVATED
    @Published var orderState: OrderState = .WISHLIST
    @Published var saleModelImages: [String] = []
    @Published var totalPrice: Decimal = 0
    @Published var saleModelDesc: String = ""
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
        self.hasOrder = false
        contentState = .content
    }
    func displayMyVehicle(vehicle: MyVehicleVo) {
        self.hasOrder = true
        // OTD-VSO-DSN-CR-009 / CR-016：650 已交付、900 已完成即进入车辆场景，不依赖云端 type 是否映射
        let vehicleType = VehicleType.resolve(cloudType: vehicle.type, state: vehicle.state)
        if vehicleType == .ACTIVATED {
            self.currentVehicleType = .ACTIVATED
            self.orderState = OrderState(rawValue: vehicle.state) ?? .COMPLETED
        } else {
            switch vehicle.type {
            case "WISHLIST":
                self.currentVehicleType = .WISHLIST
                self.orderState = .WISHLIST
            case "ORDER":
                self.currentVehicleType = .ORDER
                // OTD-VSO-DSN-CR-005：不再将未知状态兜底成“待支付”，否则失效单会展示
                // 一个必然失败的支付按钮；未知状态统一按终态（无支付动作）处理。
                self.orderState = OrderState(rawValue: vehicle.state) ?? .EXPIRED
            default:
                self.currentVehicleType = .ORDER
                self.orderState = .EXPIRED
            }
        }
        self.saleModelImages = vehicle.saleModelImages ?? []
        self.totalPrice = vehicle.totalPrice ?? 0
        self.saleModelDesc = vehicle.saleModelDesc ?? ""
        contentState = .content
    }
    func displayVehicle() {
        AppGlobalState.shared.needRefresh = true
        self.hasOrder = true
        self.currentVehicleType = .ACTIVATED
        self.orderState = .COMPLETED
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
