//
//  CommunityPostModelRouterProtocol.swift
//  iov
//
//  Created by CR IOS-APP-DSN-CR-026 on 2026/12/08.
//

import Foundation

protocol CommunityPostModelRouterProtocol: MviModelRouterProtocol {
    func routeToGroup(groupId: String)
    /// 进入作者 / 评论作者的他人主页（CR-034）
    func routeToUserProfile(userId: String)
    /// 编辑帖子（CR-032）
    func routeToEdit(postId: String)
    /// 转发帖子（CR-032）
    func routeToRepost(postId: String)
    /// 话题帖子列表（CR-041）
    func routeToCommunityTopic(topicId: String, name: String?)
}
