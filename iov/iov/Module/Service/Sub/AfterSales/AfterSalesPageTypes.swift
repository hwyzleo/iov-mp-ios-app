//
//  AfterSalesPageTypes.swift
//  iov
//
//  Created by CR IOS-APP-DSN-CR-048 on 2026/12/30.
//
//  售后三个原生落地页共享状态类型（IOS-APP-DSN-CR-048 §6）。
//

import Foundation

/// 门店详情页 / 售后预约占位页状态。
enum AfterSalesStorePageState: Equatable {
    case loading
    case content(ServiceAfterSalesStore)
    case notFound
    case loginRequired
    case error(ServiceAfterSalesFailure)
}

/// 附近门店列表页复用售后组件状态机（位置矩阵 / 空态 / 错误态完全一致）。
typealias AfterSalesStoreListPageState = ServiceAfterSalesState
