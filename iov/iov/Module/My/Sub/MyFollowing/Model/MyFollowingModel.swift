//
//  MyFollowingModel.swift
//  iov
//
//  Created by CR IOS-APP-DSN-CR-034 on 2026/12/12.
//

import SwiftUI

final class MyFollowingModel: ObservableObject, MyFollowingModelStateProtocol {
    @Published private(set) var contentState: MyFollowingTypes.Model.ContentState = .loading
    @Published private(set) var items: [CommunityUserRefViewState] = []
    @Published private(set) var hasMore: Bool = false
    @Published private(set) var currentPage: Int = 0
    @Published private(set) var isLoadingMore: Bool = false
    @Published private(set) var operatingUserId: String?
    @Published private(set) var bannerError: CommunityFailure?

    let routerSubject = MyFollowingRouter.Subjects()
}

// MARK: - Action Protocol

extension MyFollowingModel: MyFollowingModelActionProtocol {

    func displayLoading() {
        contentState = .loading
    }

    func displayError(text: String) {
        contentState = .error(.unknown)
    }

    func setItems(_ items: [CommunityUserRefViewState]) {
        self.items = Self.merge(existing: [], incoming: items)
    }

    func appendItems(_ items: [CommunityUserRefViewState]) {
        self.items = Self.merge(existing: self.items, incoming: items)
    }

    func setPaging(page: Int, hasMore: Bool) {
        currentPage = max(page, 0)
        self.hasMore = hasMore
    }

    func setLoadingMore(_ loading: Bool) {
        isLoadingMore = loading
    }

    func replaceItem(_ item: CommunityUserRefViewState) {
        guard let index = items.firstIndex(where: { $0.userId == item.userId }) else { return }
        items[index] = item
    }

    func removeItem(userId: String) {
        items.removeAll { $0.userId == userId }
    }

    func setOperatingUser(_ userId: String?) {
        operatingUserId = userId
    }

    func setBannerError(_ error: CommunityFailure?) {
        bannerError = error
    }

    func clearBannerError() {
        bannerError = nil
    }

    func setContentState(_ state: MyFollowingTypes.Model.ContentState) {
        contentState = state
    }

    /// 按 `userId` 去重合并，保持服务端顺序（翻页重叠不产生重复行）
    private static func merge(existing: [CommunityUserRefViewState],
                              incoming: [CommunityUserRefViewState]) -> [CommunityUserRefViewState] {
        var seen = Set(existing.map(\.userId))
        var result = existing
        for item in incoming where !seen.contains(item.userId) {
            seen.insert(item.userId)
            result.append(item)
        }
        return result
    }
}

// MARK: - Route

extension MyFollowingModel: MyFollowingModelRouterProtocol {

    func closeScreen() {
        routerSubject.close.send()
    }

    func routeToUserProfile(userId: String) {
        let trimmed = userId.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        routerSubject.screen.send(.userProfile(userId: trimmed))
    }
}
