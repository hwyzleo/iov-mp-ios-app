//
//  CommunityGroupModel.swift
//  iov
//
//  Created by CR IOS-APP-DSN-CR-026 on 2026/12/08.
//

import SwiftUI

final class CommunityGroupModel: ObservableObject, CommunityGroupModelStateProtocol {
    @Published private(set) var contentState: CommunityGroupTypes.Model.ContentState = .loading
    @Published private(set) var group: CommunityGroupViewState?
    @Published private(set) var posts: CommunityGroupPostsViewState?
    @Published private(set) var isLoadingMore = false
    @Published private(set) var presentationError: CommunityFailure?

    let routerSubject = CommunityGroupRouter.Subjects()
}

// MARK: - Action Protocol

extension CommunityGroupModel: CommunityGroupModelActionProtocol {

    func displayLoading() {
        if group == nil {
            contentState = .loading
        }
    }

    func displayError(text: String) {
        displayGroupError(.unknown)
    }

    func applyGroup(_ group: CommunityGroupViewState) {
        self.group = group
        contentState = .content
        presentationError = nil
    }

    func displayGroupError(_ failure: CommunityFailure) {
        if group == nil {
            contentState = .error(failure)
        } else {
            presentationError = failure
        }
    }

    func applyPosts(_ posts: CommunityGroupPostsViewState) {
        self.posts = posts
        isLoadingMore = false
        presentationError = nil
    }

    func appendPosts(_ posts: CommunityGroupPostsViewState) {
        isLoadingMore = false
        guard let current = self.posts, current.groupId == posts.groupId else { return }
        var seen = Set(current.items.map(\.id))
        var merged = current.items
        for item in posts.items where !seen.contains(item.id) {
            seen.insert(item.id)
            merged.append(item)
        }
        self.posts = CommunityGroupPostsViewState(groupId: current.groupId,
                                                  items: merged,
                                                  total: posts.total,
                                                  page: posts.page,
                                                  size: posts.size,
                                                  hasMore: posts.hasMore)
        presentationError = nil
    }

    func displayPostsError(_ failure: CommunityFailure) {
        isLoadingMore = false
        presentationError = failure
    }

    func beginLoadMore() {
        isLoadingMore = true
        presentationError = nil
    }

    func setPresentationError(_ failure: CommunityFailure?) {
        presentationError = failure
    }
}

// MARK: - Route

extension CommunityGroupModel: CommunityGroupModelRouterProtocol {
    func closeScreen() {}

    func routeToCommunityPost(postId: String) {
        routerSubject.screen.send(.communityPost(postId: postId))
    }
}
