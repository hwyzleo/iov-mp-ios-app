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
    /// 当前卡片展示的那台车/心愿单的 id（动作必须与展示一致，不能再去读全局当前车辆）
    @Published private(set) var currentVehicleId: String?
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
        self.currentVehicleId = nil
        contentState = .content
    }
    func displayMyVehicle(vehicle: MyVehicleVo) {
        self.hasOrder = true
        self.currentVehicleId = vehicle.id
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
        self.currentVehicleId = nil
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

// MARK: - 纯逻辑：卡片语义与心愿单取数

/// 购车首页车辆卡片的语义分支。
///
/// 只有 `WISHLIST` 才是「我的心愿单 / 立即订购 / 心愿单详情」；
/// `ORDER`（订单各阶段）与 `ACTIVATED`（650/900 已交付/已完成）一律按订单语义处理。
/// 历史实现用 `currentVehicleType == .ORDER ? 订单 : 心愿单` 二分，导致已交付车辆被误判成心愿单，
/// 进而用订单号去请求 `/wishlist/{id}`（服务端 201011 心愿单不存在）。
enum MarketingIndexCardMode: Equatable {
    case wishlist
    case order

    static func resolve(_ type: VehicleType) -> MarketingIndexCardMode {
        return type == .WISHLIST ? .wishlist : .order
    }

    var isWishlist: Bool { self == .wishlist }
}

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
