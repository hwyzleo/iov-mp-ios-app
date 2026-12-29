//
//  FeedbackListModelProtocol.swift
//  iov
//
//  Created by CR IOS-APP-DSN-CR-046 on 2026/12/29.
//

import Foundation

// MARK: - View State

protocol FeedbackListModelStateProtocol {
    var contentState: FeedbackTypes.Model.ListContentState { get }
    var items: [FeedbackListItemDTO] { get }
    var hasMore: Bool { get }
    var currentPage: Int { get }
    var isLoadingMore: Bool { get }
    var bannerError: FeedbackFailure? { get }
    var contextUserId: String? { get }
}

// MARK: - Intent Action

protocol FeedbackListModelActionProtocol: MviModelActionProtocol {
    func setContentState(_ state: FeedbackTypes.Model.ListContentState)
    func setItems(_ items: [FeedbackListItemDTO])
    func appendItems(_ items: [FeedbackListItemDTO])
    func setPaging(page: Int, hasMore: Bool)
    func setLoadingMore(_ loading: Bool)
    func setBannerError(_ error: FeedbackFailure?)
    func clearBannerError()
    func setContextUserId(_ userId: String?)
    func resetAll()
}

// MARK: - Route

protocol FeedbackListModelRouterProtocol: MviModelRouterProtocol {
    func routeToDetail(feedbackNo: String)
    func routeBack()
}
