//
//  CommunityUserProfileModel.swift
//  iov
//
//  Created by CR IOS-APP-DSN-CR-034 on 2026/12/12.
//

import SwiftUI

final class CommunityUserProfileModel: ObservableObject, CommunityUserProfileModelStateProtocol {
    @Published private(set) var contentState: CommunityUserProfileTypes.Model.ContentState = .loading
    @Published private(set) var profile: CommunityUserProfileViewState?
    @Published private(set) var posts: [ExplorePostItemViewState] = []
    @Published private(set) var hasMorePosts: Bool = false
    @Published private(set) var currentPage: Int = 0
    @Published private(set) var isLoadingMore: Bool = false
    @Published private(set) var isSubmittingFollow: Bool = false
    @Published private(set) var bannerError: CommunityFailure?

    let routerSubject = CommunityUserProfileRouter.Subjects()
}

// MARK: - Action Protocol

extension CommunityUserProfileModel: CommunityUserProfileModelActionProtocol {

    func displayLoading() {
        contentState = .loading
    }

    func displayError(text: String) {
        contentState = .error(.unknown)
    }

    func displayError(_ failure: CommunityFailure) {
        contentState = .error(failure)
    }

    func displayInvisible() {
        profile = nil
        posts = []
        hasMorePosts = false
        currentPage = 0
        bannerError = nil
        contentState = .invisible
    }

    func applyProfile(_ profile: CommunityUserProfileViewState) {
        self.profile = profile
    }

    func setItems(_ items: [ExplorePostItemViewState]) {
        posts = Self.merge(existing: [], incoming: items)
    }

    func appendItems(_ items: [ExplorePostItemViewState]) {
        posts = Self.merge(existing: posts, incoming: items)
    }

    func setPaging(page: Int, hasMore: Bool) {
        currentPage = max(page, 0)
        hasMorePosts = hasMore
    }

    func setLoadingMore(_ loading: Bool) {
        isLoadingMore = loading
    }

    func beginFollowUpdate() {
        isSubmittingFollow = true
    }

    func endFollowUpdate() {
        isSubmittingFollow = false
    }

    func applyFollowResult(followed: Bool, followerCount: Int) {
        guard let current = profile else { return }
        profile = CommunityUserProfileViewState(userId: current.userId,
                                                nickname: current.nickname,
                                                avatarURL: current.avatarURL,
                                                followerCount: followerCount,
                                                followeeCount: current.followeeCount,
                                                postCount: current.postCount,
                                                followed: followed,
                                                isSelf: current.isSelf,
                                                profileVisible: current.profileVisible)
    }

    func setBannerError(_ error: CommunityFailure?) {
        bannerError = error
    }

    func clearBannerError() {
        bannerError = nil
    }

    func setContentState(_ state: CommunityUserProfileTypes.Model.ContentState) {
        contentState = state
    }

    /// 按 `postId` 去重合并，保持服务端顺序（翻页重叠不产生重复行）
    private static func merge(existing: [ExplorePostItemViewState],
                              incoming: [ExplorePostItemViewState]) -> [ExplorePostItemViewState] {
        var seen = Set(existing.map(\.postId))
        var result = existing
        for item in incoming where !seen.contains(item.postId) {
            seen.insert(item.postId)
            result.append(item)
        }
        return result
    }
}

// MARK: - Route

extension CommunityUserProfileModel: CommunityUserProfileModelRouterProtocol {

    func closeScreen() {
        routerSubject.close.send()
    }

    func routeToPost(postId: String) {
        let trimmed = postId.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        routerSubject.screen.send(.communityPost(postId: trimmed))
    }
}
