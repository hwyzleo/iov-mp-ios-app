//
//  CommunityGroupModelProtocol.swift
//  iov
//
//  Created by CR IOS-APP-DSN-CR-026 on 2026/12/08.
//

import SwiftUI

// MARK: - View State

protocol CommunityGroupModelStateProtocol: AnyObject {
    var contentState: CommunityGroupTypes.Model.ContentState { get }
    var group: CommunityGroupViewState? { get }
    var posts: CommunityGroupPostsViewState? { get }
    var isLoadingMore: Bool { get }
    /// 关注 / 取关在途的作者（该卡片按钮置灰，其余卡片不受影响）
    var followingUserIds: Set<String> { get }
    var presentationError: CommunityFailure? { get }
}

// MARK: - Intent Action

protocol CommunityGroupModelActionProtocol: MviModelActionProtocol {
    func displayLoading()
    func applyGroup(_ group: CommunityGroupViewState)
    func displayGroupError(_ failure: CommunityFailure)
    func applyPosts(_ posts: CommunityGroupPostsViewState)
    func appendPosts(_ posts: CommunityGroupPostsViewState)
    func displayPostsError(_ failure: CommunityFailure)
    func beginLoadMore()
    /// 关注 / 取关在途标记
    func beginFollow(userId: String)
    func endFollow(userId: String)
    /// 关注 / 取关成功：局部回写群帖子内该作者的关注态（不整页重载）
    func applyFollowResult(userId: String, followed: Bool)
    func setPresentationError(_ failure: CommunityFailure?)
}

// MARK: - Route

protocol CommunityGroupModelRouterProtocol: MviModelRouterProtocol {
    func routeToCommunityPost(postId: String)
    /// 他人主页（CR-034）
    func routeToUserProfile(userId: String)
    /// 话题帖子列表（CR-041）
    func routeToCommunityTopic(topicId: String, name: String?)
}
