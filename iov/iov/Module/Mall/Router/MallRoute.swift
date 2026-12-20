//
//  MallRoute.swift
//  iov
//
//  Created by iov on 2026/12/16.
//

import Foundation

/// 商城域路由枚举（统一路由，承接旧 `MallRouter.ScreenType`）。
enum MallRoute: Hashable {
    case product(productId: String)
    case topic(topicId: String)
    case cart
    case orders
    case web(url: URL)
}
