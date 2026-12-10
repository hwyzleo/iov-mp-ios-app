//
//  CommunityActivityModelRouterProtocol.swift
//  iov
//
//  Created by CR IOS-APP-DSN-CR-027 on 2026/12/09.
//

import Foundation

/// 活动详情暂不需要跳转其他业务页面（评论 / 点赞均就地处理），
/// 保留协议以与既有 MVI 结构一致，后续如需跳转只扩展本协议。
protocol CommunityActivityModelRouterProtocol: MviModelRouterProtocol {
}
