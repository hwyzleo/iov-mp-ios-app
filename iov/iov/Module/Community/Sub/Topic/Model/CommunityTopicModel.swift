//
//  CommunityTopicModel.swift
//  iov
//
//  Created by CR IOS-APP-DSN-CR-041 on 2026/12/24.
//

import SwiftUI

final class CommunityTopicModel: ObservableObject, CommunityTopicModelStateProtocol {
    @Published private(set) var contentState: CommunityTopicTypes.ContentState = .loading
    @Published private(set) var posts: CommunityTopicPostsViewState?
    @Published private(set) var isLoadingMore = false
    @Published private(set) var followingUserIds: Set<String> = []
    @Published private(set) var presentationError: CommunityFailure?
}

// MARK: - Action Protocol

extension CommunityTopicModel: CommunityTopicModelActionProtocol {

    func displayLoading() {
        if posts == nil {
            contentState = .loading
        }
    }

    func displayError(text: String) {
        displayError(.unknown)
    }

    func applyPosts(_ posts: CommunityTopicPostsViewState) {
        self.posts = posts
        isLoadingMore = false
        contentState = .content
        presentationError = nil
    }

    func appendPosts(_ posts: CommunityTopicPostsViewState) {
        isLoadingMore = false
        guard let current = self.posts, current.topicId == posts.topicId else { return }
        var seen = Set(current.items.map(\.id))
        var merged = current.items
        for item in posts.items where !seen.contains(item.id) {
            seen.insert(item.id)
            merged.append(item)
        }
        self.posts = CommunityTopicPostsViewState(topicId: current.topicId,
                                                  items: merged,
                                                  total: posts.total,
                                                  page: posts.page,
                                                  size: posts.size,
                                                  hasMore: posts.hasMore)
        presentationError = nil
    }

    func displayError(_ failure: CommunityFailure) {
        isLoadingMore = false
        if posts == nil {
            contentState = .error(failure)
        } else {
            presentationError = failure
        }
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
        posts = CommunityTopicPostsViewState(topicId: current.topicId,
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

extension CommunityTopicModel: CommunityTopicModelRouterProtocol {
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
