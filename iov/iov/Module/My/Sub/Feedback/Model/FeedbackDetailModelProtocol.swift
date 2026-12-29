//
//  FeedbackDetailModelProtocol.swift
//  iov
//
//  Created by CR IOS-APP-DSN-CR-046 on 2026/12/29.
//

import Foundation

// MARK: - View State

protocol FeedbackDetailModelStateProtocol {
    var contentState: FeedbackTypes.Model.DetailContentState { get }
    var detail: FeedbackDetailDTO? { get }
    var images: [FeedbackImageDTO] { get }
    var bannerError: FeedbackFailure? { get }
    var contextUserId: String? { get }
}

// MARK: - Intent Action

protocol FeedbackDetailModelActionProtocol: MviModelActionProtocol {
    func setContentState(_ state: FeedbackTypes.Model.DetailContentState)
    func setDetail(_ detail: FeedbackDetailDTO?)
    func setBannerError(_ error: FeedbackFailure?)
    func clearBannerError()
    func setContextUserId(_ userId: String?)
    func resetAll()
}

// MARK: - Route

protocol FeedbackDetailModelRouterProtocol: MviModelRouterProtocol {
    func routeBack()
}
