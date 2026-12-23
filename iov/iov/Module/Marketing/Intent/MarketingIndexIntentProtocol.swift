//
//  VehicleIndexIntent.swift
//  iov
//
//  Created by hwyz_leo on 2024/10/6.
//

import Foundation

protocol MarketingIndexIntentProtocol : MviIntentProtocol {
    /// 点击车型配置
    func onTapModelConfig()
    /// 点击选择车型
    func onTapSelectSaleModel(index: Int)
    /// 点击「我的心愿单」入口（进入心愿单详情）
    func onTapWishlist()
}
