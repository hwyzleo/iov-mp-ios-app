//
//  FeedbackFormModelProtocol.swift
//  iov
//
//  Created by CR IOS-APP-DSN-CR-046 on 2026/12/29.
//

import Foundation

// MARK: - View State

protocol FeedbackFormModelStateProtocol {
    var contentState: FeedbackTypes.Model.FormContentState { get }
    var type: FeedbackType? { get }
    var content: String { get }
    var contact: String { get }
    var images: [FeedbackFormImage] { get }
    var isSubmitting: Bool { get }
    var submittedFeedbackNo: String? { get }
    var idempotencyKey: String { get }
    var validationError: FeedbackValidationError? { get }
    var bannerError: FeedbackFailure? { get }
    var resultUnknown: Bool { get }
    var imageRejection: FeedbackImageRejection? { get }
    var blockingImageError: Bool { get }
    var contextUserId: String? { get }
    var remainingImageSlots: Int { get }
    var hasBlockingImages: Bool { get }
    var canSubmit: Bool { get }
    var contentCodePointCount: Int { get }
}

// MARK: - Intent Action

protocol FeedbackFormModelActionProtocol: MviModelActionProtocol {
    func setType(_ type: FeedbackType?)
    func setContent(_ text: String)
    func setContact(_ text: String)
    func setImages(_ images: [FeedbackFormImage])
    func appendImages(_ images: [FeedbackFormImage], rejection: FeedbackImageRejection?)
    func removeImage(id: String)
    func setImageState(id: String, state: FeedbackFormImageState)
    func markUploadedImagesFailed(_ failure: FeedbackFailure)
    func setImageRejection(_ rejection: FeedbackImageRejection?)
    func setValidationError(_ error: FeedbackValidationError?)
    func setBannerError(_ failure: FeedbackFailure?, resultUnknown: Bool)
    func setBlockingImageError(_ value: Bool)
    func beginSubmit()
    func endSubmit()
    func setSubmitting(_ value: Bool)
    func displaySubmitted(feedbackNo: String, nextIdempotencyKey: String)
    func setFeedbackNo(_ feedbackNo: String?)
    func setIdempotencyKey(_ key: String)
    func setContextUserId(_ userId: String?)
    func clearDraft(nextIdempotencyKey: String)
    func resetAll(nextIdempotencyKey: String)
    func clearHints()
}

// MARK: - Route

protocol FeedbackFormModelRouterProtocol: MviModelRouterProtocol {
    func routeToFeedbackList()
    func routeToFeedbackDetail(feedbackNo: String)
    func routeBack()
}
