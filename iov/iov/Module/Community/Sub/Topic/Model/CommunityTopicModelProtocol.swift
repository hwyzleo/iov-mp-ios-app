//
//  CommunityTopicModelProtocol.swift
//  iov
//
//  Created by CR IOS-APP-DSN-CR-041 on 2026/12/24.
//

import SwiftUI

// MARK: - View State

protocol CommunityTopicModelStateProtocol: AnyObject {
    var contentState: CommunityTopicTypes.ContentState { get }
    var posts: CommunityTopicPostsViewState? { get }
    var isLoadingMore: Bool { get }
    /// 关注 / 取关在途的作者（该卡片按钮置灰，其余卡片不受影响）
    var followingUserIds: Set<String> { get }
    var presentationError: CommunityFailure? { get }
}

// MARK: - Intent Action

protocol CommunityTopicModelActionProtocol: MviModelActionProtocol {
    func displayLoading()
    func applyPosts(_ posts: CommunityTopicPostsViewState)
    func appendPosts(_ posts: CommunityTopicPostsViewState)
    func displayError(_ failure: CommunityFailure)
    func displayPostsError(_ failure: CommunityFailure)
    func beginLoadMore()
    /// 关注 / 取关在途标记
    func beginFollow(userId: String)
    func endFollow(userId: String)
    /// 关注 / 取关成功：局部回写该作者的关注态（不整页重载）
    func applyFollowResult(userId: String, followed: Bool)
    func setPresentationError(_ failure: CommunityFailure?)
}

// MARK: - Route

protocol CommunityTopicModelRouterProtocol: MviModelRouterProtocol {
    func routeToCommunityPost(postId: String)
    func routeToUserProfile(userId: String)
    /// 话题帖子列表（卡片话题 chip）
    func routeToCommunityTopic(topicId: String, name: String?)
}
