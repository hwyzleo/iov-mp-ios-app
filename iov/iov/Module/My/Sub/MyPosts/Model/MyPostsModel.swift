//
//  MyPostsModel.swift
//  iov
//
//  Created by CR IOS-APP-DSN-CR-033 on 2026/12/11.
//

import SwiftUI

final class MyPostsModel: ObservableObject, MyPostsModelStateProtocol {
    @Published private(set) var contentState: MyPostsTypes.Model.ContentState = .loading
    @Published private(set) var items: [ExplorePostItemViewState] = []
    @Published private(set) var hasMore: Bool = false
    @Published private(set) var currentPage: Int = 0
    @Published private(set) var isLoadingMore: Bool = false
    @Published private(set) var bannerError: CommunityFailure?

    let routerSubject = MyPostsRouter.Subjects()
}

// MARK: - Action Protocol

extension MyPostsModel: MyPostsModelActionProtocol {

    func displayLoading() {
        contentState = .loading
    }

    func displayError(text: String) {
        contentState = .error(.unknown)
    }

    func setItems(_ items: [ExplorePostItemViewState]) {
        self.items = Self.merge(existing: [], incoming: items)
    }

    func appendItems(_ items: [ExplorePostItemViewState]) {
        self.items = Self.merge(existing: self.items, incoming: items)
    }

    func setPaging(page: Int, hasMore: Bool) {
        currentPage = max(page, 0)
        self.hasMore = hasMore
    }

    func setLoadingMore(_ loading: Bool) {
        isLoadingMore = loading
    }

    func setBannerError(_ error: CommunityFailure?) {
        bannerError = error
    }

    func clearBannerError() {
        bannerError = nil
    }

    func setContentState(_ state: MyPostsTypes.Model.ContentState) {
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

extension MyPostsModel: MyPostsModelRouterProtocol {

    func closeScreen() {
        routerSubject.close.send()
    }

    func routeToPost(postId: String) {
        let trimmed = postId.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        routerSubject.screen.send(.communityPost(postId: trimmed))
    }
}
