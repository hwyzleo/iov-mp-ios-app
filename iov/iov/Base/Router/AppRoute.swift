//
//  AppRoute.swift
//  iov
//
//  Created by iov on 2026/6/3.
//

import SwiftUI

/// 全局路由枚举
enum AppRoute: Hashable, Identifiable {
    case marketing(MarketingRoute)
    case community(CommunityRoute)
    case service(ServiceRoute)
    case mall(MallRoute)
    case my(MyRoute)
    case login
    
    var id: String {
        switch self {
        case .marketing(let route): return "marketing_\(route)"
        case .community(let route): return "community_\(route)"
        case .service(let route): return "service_\(route)"
        case .mall(let route): return "mall_\(route)"
        case .my(let route): return "my_\(route)"
        case .login: return "login"
        }
    }
}

/// Service模块路由枚举
enum ServiceRoute: Hashable {
    case index
    /// 受控 H5 外链页（仅经服务域白名单校验后进入）
    case web(URL)
    /// 售后门店详情（IOS-APP-DSN-CR-048 §6）
    case afterSalesStore(dealershipCode: String)
    /// 附近售后门店列表（可选高亮当前门店）
    case afterSalesStoreList(highlightDealershipCode: String?)
    /// 售后预约占位页（仅门店信息 + 预约功能建设中）
    case afterSalesBooking(dealershipCode: String)
}

