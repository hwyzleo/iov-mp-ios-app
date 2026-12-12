//
//  MyPostsModelProtocol.swift
//  iov
//
//  Created by CR IOS-APP-DSN-CR-033 on 2026/12/11.
//

import Foundation

// MARK: - View State

protocol MyPostsModelStateProtocol {
    var contentState: MyPostsTypes.Model.ContentState { get }
    var items: [ExplorePostItemViewState] { get }
    var hasMore: Bool { get }
    /// 已成功加载的页码（0 基）；加载更多时 +1
    var currentPage: Int { get }
    var isLoadingMore: Bool { get }
    var bannerError: CommunityFailure? { get }
    var routerSubject: MyPostsRouter.Subjects { get }
}

// MARK: - Intent Action

protocol MyPostsModelActionProtocol: MviModelActionProtocol {
    func setItems(_ items: [ExplorePostItemViewState])
    func appendItems(_ items: [ExplorePostItemViewState])
    func setPaging(page: Int, hasMore: Bool)
    func setLoadingMore(_ loading: Bool)
    func setBannerError(_ error: CommunityFailure?)
    func clearBannerError()
    func setContentState(_ state: MyPostsTypes.Model.ContentState)
}

// MARK: - Route

protocol MyPostsModelRouterProtocol: MviModelRouterProtocol {
    /// 进入帖子详情（复用社区帖子详情页）
    func routeToPost(postId: String)
}
