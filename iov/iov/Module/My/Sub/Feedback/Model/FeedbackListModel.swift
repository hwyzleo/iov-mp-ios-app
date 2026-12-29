//
//  FeedbackListModel.swift
//  iov
//
//  Created by CR IOS-APP-DSN-CR-046 on 2026/12/29.
//

import SwiftUI

final class FeedbackListModel: ObservableObject, FeedbackListModelStateProtocol {
    @Published private(set) var contentState: FeedbackTypes.Model.ListContentState = .loading
    @Published private(set) var items: [FeedbackListItemDTO] = []
    @Published private(set) var hasMore: Bool = false
    @Published private(set) var currentPage: Int = 0
    @Published private(set) var isLoadingMore: Bool = false
    @Published private(set) var bannerError: FeedbackFailure?
    @Published private(set) var contextUserId: String?
}

// MARK: - Action Protocol

extension FeedbackListModel: FeedbackListModelActionProtocol {
    func displayLoading() {
        contentState = .loading
    }

    func displayError(text: String) {
        contentState = .error(.unknown)
    }

    func setContentState(_ state: FeedbackTypes.Model.ListContentState) {
        contentState = state
    }

    func setItems(_ items: [FeedbackListItemDTO]) {
        self.items = Self.merge(existing: [], incoming: items)
    }

    func appendItems(_ items: [FeedbackListItemDTO]) {
        self.items = Self.merge(existing: self.items, incoming: items)
    }

    func setPaging(page: Int, hasMore: Bool) {
        currentPage = max(page, 0)
        self.hasMore = hasMore
    }

    func setLoadingMore(_ loading: Bool) {
        isLoadingMore = loading
    }

    func setBannerError(_ error: FeedbackFailure?) {
        bannerError = error
    }

    func clearBannerError() {
        bannerError = nil
    }

    func setContextUserId(_ userId: String?) {
        contextUserId = userId
    }

    func resetAll() {
        contentState = .loading
        items = []
        hasMore = false
        currentPage = 0
        isLoadingMore = false
        bannerError = nil
        contextUserId = nil
    }

    /// 按 feedbackNo 去重，保持服务端顺序（缺失编号的条目已在服务层过滤）
    private static func merge(existing: [FeedbackListItemDTO],
                              incoming: [FeedbackListItemDTO]) -> [FeedbackListItemDTO] {
        var seen = Set(existing.map(\.feedbackNo))
        var result = existing
        for item in incoming where !item.feedbackNo.isEmpty && !seen.contains(item.feedbackNo) {
            seen.insert(item.feedbackNo)
            result.append(item)
        }
        return result
    }
}

// MARK: - Route

extension FeedbackListModel: FeedbackListModelRouterProtocol {
    func routeToDetail(feedbackNo: String) {
        let no = FeedbackPolicy.trimmed(feedbackNo)
        guard !no.isEmpty else { return }
        AppRouter.shared.push(.my(.feedbackDetail(feedbackNo: no)))
    }

    func routeBack() {
        AppRouter.shared.pop()
    }
    func closeScreen() {
        AppRouter.shared.pop()
    }
}
