//
//  FeedbackDetailModel.swift
//  iov
//
//  Created by CR IOS-APP-DSN-CR-046 on 2026/12/29.
//

import SwiftUI

final class FeedbackDetailModel: ObservableObject, FeedbackDetailModelStateProtocol {
    @Published private(set) var contentState: FeedbackTypes.Model.DetailContentState = .loading
    @Published private(set) var detail: FeedbackDetailDTO?
    @Published private(set) var bannerError: FeedbackFailure?
    @Published private(set) var contextUserId: String?

    /// 仅输出合法 URL 且按 sortNo 排序的图片（非法 URL 丢弃不崩溃）
    var images: [FeedbackImageDTO] {
        FeedbackViewStateMapper.validImages(detail?.images ?? [])
    }
}

// MARK: - Action Protocol

extension FeedbackDetailModel: FeedbackDetailModelActionProtocol {
    func displayLoading() {
        contentState = .loading
    }

    func displayError(text: String) {
        contentState = .error(.unknown)
    }

    func setContentState(_ state: FeedbackTypes.Model.DetailContentState) {
        contentState = state
    }

    func setDetail(_ detail: FeedbackDetailDTO?) {
        self.detail = detail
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
        detail = nil
        bannerError = nil
        contextUserId = nil
    }
}

// MARK: - Route

extension FeedbackDetailModel: FeedbackDetailModelRouterProtocol {
    func routeBack() {
        AppRouter.shared.pop()
    }
    func closeScreen() {
        AppRouter.shared.pop()
    }
}
