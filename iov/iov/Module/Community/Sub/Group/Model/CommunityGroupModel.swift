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
    @Published private(set) var followingUserIds: Set<String> = []
    @Published private(set) var presentationError: CommunityFailure?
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

    func beginFollow(userId: String) {
        followingUserIds.insert(userId)
    }

    func endFollow(userId: String) {
        followingUserIds.remove(userId)
    }

    func applyFollowResult(userId: String, followed: Bool) {
        guard let current = posts else { return }
        let items = current.items.map { $0.userId == userId ? $0.withFollowed(followed) : $0 }
        posts = CommunityGroupPostsViewState(groupId: current.groupId,
                                             items: items,
                                             total: current.total,
                                             page: current.page,
                                             size: current.size,
                                             hasMore: current.hasMore)
    }

    func setPresentationError(_ failure: CommunityFailure?) {
        presentationError = failure
    }
}

// MARK: - Route

extension CommunityGroupModel: CommunityGroupModelRouterProtocol {
    func closeScreen() {}

    func routeToCommunityPost(postId: String) {
        AppRouter.shared.push(.community(.communityPost(postId: postId)))
    }

    func routeToUserProfile(userId: String) {
        let trimmed = userId.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        AppRouter.shared.push(.community(.userProfile(userId: trimmed)))
    }

    func routeToCommunityTopic(topicId: String, name: String?) {
        let trimmed = topicId.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        let trimmedName = (name ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        AppRouter.shared.push(.community(.communityTopic(topicId: trimmed,
                                                         name: trimmedName.isEmpty ? nil : trimmedName)))
    }
}
