//
//  FeedbackFormModel.swift
//  iov
//
//  Created by CR IOS-APP-DSN-CR-046 on 2026/12/29.
//

import SwiftUI

final class FeedbackFormModel: ObservableObject, FeedbackFormModelStateProtocol {
    @Published private(set) var type: FeedbackType?
    @Published private(set) var content: String = ""
    @Published private(set) var contact: String = ""
    @Published private(set) var images: [FeedbackFormImage] = []
    @Published private(set) var isSubmitting: Bool = false
    @Published private(set) var submittedFeedbackNo: String?
    @Published private(set) var idempotencyKey: String
    @Published private(set) var validationError: FeedbackValidationError?
    @Published private(set) var bannerError: FeedbackFailure?
    @Published private(set) var resultUnknown: Bool = false
    @Published private(set) var imageRejection: FeedbackImageRejection?
    @Published private(set) var blockingImageError: Bool = false
    @Published private(set) var contextUserId: String?

    init(idempotencyKey: String = FeedbackPolicy.generateIdempotencyKey()) {
        self.idempotencyKey = idempotencyKey
    }

    var contentState: FeedbackTypes.Model.FormContentState {
        if let no = submittedFeedbackNo { return .success(feedbackNo: no) }
        return isSubmitting ? .submitting : .editing
    }

    var remainingImageSlots: Int {
        FeedbackPolicy.remainingImageSlots(currentCount: images.count)
    }

    /// pending / uploading / failed 任一存在均阻断提交
    var hasBlockingImages: Bool {
        images.contains { !$0.state.isUploaded }
    }

    var contentCodePointCount: Int {
        FeedbackPolicy.codePointCount(content)
    }

    /// 提交按钮可用口径：本地校验通过 + 无上传中/失败图片 + 未提交中
    var canSubmit: Bool {
        guard !isSubmitting, submittedFeedbackNo == nil else { return false }
        guard FeedbackPolicy.validate(type: type, content: content, contact: contact) == nil else { return false }
        return !hasBlockingImages
    }
}

// MARK: - Action Protocol

extension FeedbackFormModel: FeedbackFormModelActionProtocol {
    func displayLoading() {}
    func displayError(text: String) {
        bannerError = .unknown
    }

    func setType(_ type: FeedbackType?) {
        self.type = type
    }

    func setContent(_ text: String) {
        content = text
    }

    func setContact(_ text: String) {
        contact = text
    }

    func setImages(_ images: [FeedbackFormImage]) {
        self.images = images
        if !images.isEmpty { blockingImageError = false }
    }

    func appendImages(_ images: [FeedbackFormImage], rejection: FeedbackImageRejection?) {
        guard !images.isEmpty else {
            imageRejection = rejection
            return
        }
        if let rejection = rejection {
            imageRejection = rejection
        }
        let slots = remainingImageSlots
        guard slots > 0 else {
            imageRejection = rejection ?? .tooMany
            return
        }
        self.images.append(contentsOf: Array(images.prefix(slots)))
        blockingImageError = false
    }

    func removeImage(id: String) {
        images.removeAll { $0.id == id }
        if images.allSatisfy({ $0.state.isUploaded }) {
            blockingImageError = false
        }
    }

    func setImageState(id: String, state: FeedbackFormImageState) {
        guard let index = images.firstIndex(where: { $0.id == id }) else { return }
        images[index].state = state
        if state.isUploaded, images.allSatisfy({ $0.state.isUploaded }) {
            blockingImageError = false
        }
    }

    func markUploadedImagesFailed(_ failure: FeedbackFailure) {
        for index in images.indices {
            if case let .uploaded(objectId, _) = images[index].state {
                images[index].state = .failed(failure, objectId: objectId)
            }
        }
    }

    func setImageRejection(_ rejection: FeedbackImageRejection?) {
        imageRejection = rejection
    }

    func setValidationError(_ error: FeedbackValidationError?) {
        validationError = error
    }

    func setBannerError(_ failure: FeedbackFailure?, resultUnknown: Bool) {
        bannerError = failure
        self.resultUnknown = resultUnknown
    }

    func setBlockingImageError(_ value: Bool) {
        blockingImageError = value
    }

    func beginSubmit() {
        isSubmitting = true
        validationError = nil
        bannerError = nil
        resultUnknown = false
        blockingImageError = false
    }

    func endSubmit() {
        isSubmitting = false
    }

    func setSubmitting(_ value: Bool) {
        isSubmitting = value
    }

    func displaySubmitted(feedbackNo: String, nextIdempotencyKey: String) {
        isSubmitting = false
        submittedFeedbackNo = feedbackNo
        validationError = nil
        bannerError = nil
        resultUnknown = false
        imageRejection = nil
        blockingImageError = false
        // 成功：清空草稿并重置幂等键（下一次新反馈使用新键）
        type = nil
        content = ""
        contact = ""
        images = []
        idempotencyKey = nextIdempotencyKey
    }

    func setFeedbackNo(_ feedbackNo: String?) {
        submittedFeedbackNo = feedbackNo
    }

    func setIdempotencyKey(_ key: String) {
        idempotencyKey = key
    }

    func setContextUserId(_ userId: String?) {
        contextUserId = userId
    }

    func clearDraft(nextIdempotencyKey: String) {
        type = nil
        content = ""
        contact = ""
        images = []
        validationError = nil
        bannerError = nil
        resultUnknown = false
        imageRejection = nil
        blockingImageError = false
        submittedFeedbackNo = nil
        isSubmitting = false
        idempotencyKey = nextIdempotencyKey
    }

    func resetAll(nextIdempotencyKey: String) {
        clearDraft(nextIdempotencyKey: nextIdempotencyKey)
        contextUserId = nil
    }

    func clearHints() {
        validationError = nil
        bannerError = nil
        resultUnknown = false
        imageRejection = nil
        blockingImageError = false
    }
}

// MARK: - Route

extension FeedbackFormModel: FeedbackFormModelRouterProtocol {
    func routeToFeedbackList() {
        AppRouter.shared.push(.my(.feedbackList))
    }

    func routeToFeedbackDetail(feedbackNo: String) {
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
