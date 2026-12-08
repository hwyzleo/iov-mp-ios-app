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
    var presentationError: CommunityFailure? { get }
    var routerSubject: CommunityGroupRouter.Subjects { get }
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
    func setPresentationError(_ failure: CommunityFailure?)
}

// MARK: - Route

protocol CommunityGroupModelRouterProtocol: MviModelRouterProtocol {
    func routeToCommunityPost(postId: String)
}
