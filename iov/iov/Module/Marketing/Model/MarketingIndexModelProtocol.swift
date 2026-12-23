//
//  VehicleModelProtocol.swift
//  iov
//
//  Created by hwyz_leo on 2024/9/1.
//

import SwiftUI

// MARK: - View State

protocol MarketingIndexModelStateProtocol {
    var contentState: MarketingTypes.Model.MarketingIndexContentState { get }
    var saleModelList: [SaleModelMp] { get }
    var selectedSaleModelIndex: Int { get }
}

// MARK: - Intent Action

protocol MarketingIndexModelActionProtocol: MviModelActionProtocol {
    /// 显示购车页（车型展示 + 立即订购）
    func displayNoOrder()
    func displaySaleModelList(saleModelList: [SaleModelMp])
    func selectSaleModel(index: Int)
    func getCurrentSaleModel() -> SaleModelMp?
}

// MARK: - Route

protocol MarketingIndexModelRouterProtocol: MviModelRouterProtocol {
    /// 跳转至车型版本选择页
    func routeToModelVariantSelection()
    /// 跳转至车型配置页
    func routeToModelConfig()
    /// 跳转至订单详情页
    func routeToOrderDetail()
    /// 跳转至登录页
    func routeToLogin()
}
