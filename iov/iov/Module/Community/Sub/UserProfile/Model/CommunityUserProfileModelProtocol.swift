//
//  CommunityUserProfileModelProtocol.swift
//  iov
//
//  Created by CR IOS-APP-DSN-CR-034 on 2026/12/12.
//

import Foundation

// MARK: - View State

protocol CommunityUserProfileModelStateProtocol: AnyObject {
    var contentState: CommunityUserProfileTypes.Model.ContentState { get }
    /// 主页头部（`contentState == .content` 时非空）
    var profile: CommunityUserProfileViewState? { get }
    var posts: [ExplorePostItemViewState] { get }
    var hasMorePosts: Bool { get }
    /// 已成功加载的帖子页码（0 基）
    var currentPage: Int { get }
    var isLoadingMore: Bool { get }
    /// 关注 / 取关在途（按钮置灰防重复）
    var isSubmittingFollow: Bool { get }
    var bannerError: CommunityFailure? { get }
    var routerSubject: CommunityUserProfileRouter.Subjects { get }
}

// MARK: - Intent Action

protocol CommunityUserProfileModelActionProtocol: MviModelActionProtocol {
    func displayLoading()
    func displayError(_ failure: CommunityFailure)
    func displayInvisible()
    func applyProfile(_ profile: CommunityUserProfileViewState)
    func setItems(_ items: [ExplorePostItemViewState])
    func appendItems(_ items: [ExplorePostItemViewState])
    func setPaging(page: Int, hasMore: Bool)
    func setLoadingMore(_ loading: Bool)
    func beginFollowUpdate()
    func endFollowUpdate()
    /// 关注 / 取关成功：`followed` 与 `followerCount` 以服务端返回为准
    func applyFollowResult(followed: Bool, followerCount: Int)
    func setBannerError(_ error: CommunityFailure?)
    func clearBannerError()
    func setContentState(_ state: CommunityUserProfileTypes.Model.ContentState)
}

// MARK: - Route

protocol CommunityUserProfileModelRouterProtocol: MviModelRouterProtocol {
    /// 进入帖子详情（复用社区帖子详情页）
    func routeToPost(postId: String)
}
