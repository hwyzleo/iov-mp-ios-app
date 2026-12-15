//
//  MyFollowingModelProtocol.swift
//  iov
//
//  Created by CR IOS-APP-DSN-CR-034 on 2026/12/12.
//

import Foundation

// MARK: - View State

protocol MyFollowingModelStateProtocol {
    var contentState: MyFollowingTypes.Model.ContentState { get }
    var items: [CommunityUserRefViewState] { get }
    var hasMore: Bool { get }
    /// 已成功加载的页码（0 基）；加载更多时 +1
    var currentPage: Int { get }
    var isLoadingMore: Bool { get }
    /// 关注 / 取关在途的用户（该行按钮置灰，其余行不受影响）
    var operatingUserId: String? { get }
    var bannerError: CommunityFailure? { get }
    var routerSubject: MyFollowingRouter.Subjects { get }
}

// MARK: - Intent Action

protocol MyFollowingModelActionProtocol: MviModelActionProtocol {
    func displayLoading()
    func setItems(_ items: [CommunityUserRefViewState])
    func appendItems(_ items: [CommunityUserRefViewState])
    func setPaging(page: Int, hasMore: Bool)
    func setLoadingMore(_ loading: Bool)
    /// 局部更新单行关注状态（不整页重载）
    func replaceItem(_ item: CommunityUserRefViewState)
    /// 取关成功：从列表移除该项
    func removeItem(userId: String)
    func setOperatingUser(_ userId: String?)
    func setBannerError(_ error: CommunityFailure?)
    func clearBannerError()
    func setContentState(_ state: MyFollowingTypes.Model.ContentState)
}

// MARK: - Route

protocol MyFollowingModelRouterProtocol: MviModelRouterProtocol {
    /// 进入该用户他人主页
    func routeToUserProfile(userId: String)
}
