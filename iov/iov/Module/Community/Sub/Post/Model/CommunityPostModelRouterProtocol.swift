//
//  CommunityPostModelRouterProtocol.swift
//  iov
//
//  Created by CR IOS-APP-DSN-CR-026 on 2026/12/08.
//

import Foundation

protocol CommunityPostModelRouterProtocol: MviModelRouterProtocol {
    func routeToGroup(groupId: String)
    /// 编辑帖子（CR-032）
    func routeToEdit(postId: String)
    /// 转发帖子（CR-032）
    func routeToRepost(postId: String)
}
