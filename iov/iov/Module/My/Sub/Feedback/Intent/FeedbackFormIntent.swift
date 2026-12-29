//
//  FeedbackFormIntent.swift
//  iov
//
//  Created by CR IOS-APP-DSN-CR-046 on 2026/12/29.
//

import Foundation

/// 意见反馈表单 Intent（IOS-APP-DSN-CR-046 §1/§3）。
///
/// 生命周期与纪律：
/// - 本地校验（类型必填 / 内容 1..1000 码点 / 联系方式 ≤100）通过后才发请求；
/// - 图片逐张走「申请 → 预签名直传 → 确认」，每张按 local id 回写，可移除 / 重试；
/// - 提交使用 `Idempotency-Key`：同一意图内失败 / 结果未知保持同键与同 imageIds；
/// - 成功后显示 feedbackNo、清空草稿并重置键；
/// - 401 / 701304 走既有会话失效流程；账号切换 / 退出登录清理草稿与在途回调。
final class FeedbackFormIntent: MviIntentProtocol, FeedbackFormIntentProtocol {

    private weak var modelAction: FeedbackFormModelActionProtocol?
    private weak var modelRouter: FeedbackFormModelRouterProtocol?
    private let state: FeedbackFormModelStateProtocol

    private let service: FeedbackServiceProtocol
    private let sessionExpiryHandler: () -> Void
    private let userIdProvider: () -> String?

    /// 上下文代次：账号切换 / 会话失效递增，丢弃旧上下文迟到响应
    private var contextGeneration = 0
    private var didSetup = false

    init(model: FeedbackFormModel,
         service: FeedbackServiceProtocol = AppDependencies.shared.feedbackService,
         sessionExpiryHandler: @escaping () -> Void = { AuthEnvironment.shared.handleSessionExpired() },
         userIdProvider: @escaping () -> String? = { AuthEnvironment.shared.sessionRepository.loadSession()?.userId }) {
        self.modelAction = model
        self.modelRouter = model
        self.state = model
        self.service = service
        self.sessionExpiryHandler = sessionExpiryHandler
        self.userIdProvider = userIdProvider
    }

    // MARK: - 生命周期

    func viewOnAppear() {
        if !didSetup {
            didSetup = true
            modelAction?.setContextUserId(userIdProvider())
            if !FeedbackPolicy.isValidIdempotencyKey(state.idempotencyKey) {
                modelAction?.setIdempotencyKey(FeedbackPolicy.generateIdempotencyKey())
            }
        }
    }

    func onViewWillAppear() {
        // 成功态跳详情后返回：显示全新可填写表单（草稿与键已在上次成功时清空/重置）
        if state.submittedFeedbackNo != nil {
            modelAction?.setFeedbackNo(nil)
            modelAction?.clearHints()
        }
    }

    func close() {
        modelRouter?.routeBack()
    }

    func onTapMyFeedback() {
        modelRouter?.routeToFeedbackList()
    }

    func onSelectType(_ type: FeedbackType) {
        guard type.isSelectable else { return }
        modelAction?.setType(type)
        if state.validationError == .typeRequired {
            modelAction?.setValidationError(nil)
        }
    }

    func onContentChange(_ text: String) {
        modelAction?.setContent(text)
        if state.validationError == .contentEmpty || state.validationError == .contentTooLong {
            modelAction?.setValidationError(nil)
        }
    }

    func onContactChange(_ text: String) {
        modelAction?.setContact(text)
        if state.validationError == .contactTooLong {
            modelAction?.setValidationError(nil)
        }
    }

    // MARK: - 图片

    func onAddImages(_ payloads: [FeedbackImagePayload]) {
        guard !payloads.isEmpty else { return }
        let currentCount = state.images.count
        var accepted: [FeedbackFormImage] = []
        var rejection: FeedbackImageRejection?

        for payload in payloads {
            if let reason = FeedbackImageProcessor.rejection(contentType: payload.contentType,
                                                             size: Int64(payload.data.count),
                                                             currentImageCount: currentCount + accepted.count) {
                if rejection == nil { rejection = reason }
                continue
            }
            accepted.append(FeedbackFormImage(id: "local-\(UUID().uuidString)",
                                              data: payload.data,
                                              filename: payload.filename,
                                              contentType: payload.contentType,
                                              state: .pending))
        }

        modelAction?.appendImages(accepted, rejection: rejection)
        let generation = contextGeneration
        let userId = userIdProvider()
        for image in accepted {
            startUpload(imageId: image.id, generation: generation, userId: userId)
        }
    }

    func reportImageRejection(_ rejection: FeedbackImageRejection) {
        modelAction?.setImageRejection(rejection)
    }

    func onRetryImage(id: String) {
        guard let image = state.images.first(where: { $0.id == id }),
              image.state.failure != nil else { return }
        let generation = contextGeneration
        let userId = userIdProvider()
        startUpload(imageId: id, generation: generation, userId: userId)
    }

    func onRemoveImage(id: String) {
        let objectId = state.images.first(where: { $0.id == id })?.state.objectId
        modelAction?.removeImage(id: id)
        guard let objectId = objectId, !objectId.isEmpty else { return }
        // 本地先移除；删除失败不阻塞（服务端 24h 临时清理兜底）
        service.deleteImage(objectId: objectId) { _ in }
    }

    private func startUpload(imageId: String, generation: Int, userId: String?) {
        guard let image = state.images.first(where: { $0.id == imageId }) else { return }
        let previousObjectId = image.state.objectId
        modelAction?.setImageState(id: imageId, state: .uploading(objectId: previousObjectId))
        let request = FeedbackUploadRequestDTO(originalFilename: image.filename,
                                               contentType: image.contentType,
                                               size: Int64(image.data.count))
        service.requestImageUpload(request) { [weak self] result in
            guard let self = self, self.isCurrentContext(generation: generation, userId: userId),
                  self.state.images.contains(where: { $0.id == imageId }) else { return }
            switch result {
            case let .failure(failure):
                self.handleUploadFailure(imageId: imageId, failure: failure, objectId: previousObjectId)
            case let .success(upload):
                self.modelAction?.setImageState(id: imageId, state: .uploading(objectId: upload.objectId))
                self.performPut(imageId: imageId,
                                upload: upload,
                                generation: generation,
                                userId: userId)
            }
        }
    }

    private func performPut(imageId: String,
                            upload: FeedbackUploadDTO,
                            generation: Int,
                            userId: String?) {
        guard let image = state.images.first(where: { $0.id == imageId }) else { return }
        let contentType = upload.contentType.flatMap { FeedbackPolicy.normalizedContentType($0) } ?? image.contentType
        service.uploadImageBinary(url: upload.uploadUrl, data: image.data, contentType: contentType) { [weak self] result in
            guard let self = self, self.isCurrentContext(generation: generation, userId: userId),
                  self.state.images.contains(where: { $0.id == imageId }) else { return }
            switch result {
            case let .failure(failure):
                self.handleUploadFailure(imageId: imageId, failure: failure, objectId: upload.objectId)
            case .success:
                self.confirmUpload(imageId: imageId,
                                   objectId: upload.objectId,
                                   generation: generation,
                                   userId: userId)
            }
        }
    }

    private func confirmUpload(imageId: String,
                               objectId: String,
                               generation: Int,
                               userId: String?) {
        service.completeImageUpload(objectId: objectId) { [weak self] result in
            guard let self = self, self.isCurrentContext(generation: generation, userId: userId),
                  self.state.images.contains(where: { $0.id == imageId }) else { return }
            switch result {
            case let .failure(failure):
                self.handleUploadFailure(imageId: imageId, failure: failure, objectId: objectId)
            case let .success(complete):
                guard complete.isUploaded else {
                    self.handleUploadFailure(imageId: imageId, failure: .imageUnavailable, objectId: objectId)
                    return
                }
                self.modelAction?.setImageState(id: imageId,
                                                state: .uploaded(objectId: objectId, imageId: objectId))
            }
        }
    }

    private func handleUploadFailure(imageId: String, failure: FeedbackFailure, objectId: String?) {
        if failure.requiresLogin {
            sessionExpiryHandler()
        }
        modelAction?.setImageState(id: imageId, state: .failed(failure, objectId: objectId))
    }

    private func isCurrentContext(generation: Int, userId: String?) -> Bool {
        generation == contextGeneration && userIdProvider() == userId
    }

    // MARK: - 提交

    func onSubmit() {
        guard !state.isSubmitting, state.submittedFeedbackNo == nil else { return }
        if let error = FeedbackPolicy.validate(type: state.type, content: state.content, contact: state.contact) {
            modelAction?.setValidationError(error)
            return
        }
        modelAction?.setValidationError(nil)
        guard !state.hasBlockingImages else {
            modelAction?.setBlockingImageError(true)
            return
        }
        guard let type = state.type, type.isSelectable else {
            modelAction?.setValidationError(.typeRequired)
            return
        }
        let imageIds = state.images.compactMap { $0.state.objectId }
        guard imageIds.count == state.images.count else {
            modelAction?.setBlockingImageError(true)
            return
        }
        var key = state.idempotencyKey
        if !FeedbackPolicy.isValidIdempotencyKey(key) {
            key = FeedbackPolicy.generateIdempotencyKey()
            modelAction?.setIdempotencyKey(key)
        }
        let request = FeedbackCreateRequestDTO(type: type,
                                                content: FeedbackPolicy.normalizedContent(state.content),
                                                contact: FeedbackPolicy.normalizedContact(state.contact),
                                                imageIds: imageIds.isEmpty ? nil : imageIds)
        let generation = contextGeneration
        let userId = userIdProvider()
        modelAction?.beginSubmit()
        service.submitFeedback(request, idempotencyKey: key) { [weak self] result in
            guard let self = self, self.isCurrentContext(generation: generation, userId: userId) else { return }
            switch result {
            case let .success(created):
                guard created.isValid else {
                    self.handleSubmitFailure(.invalidResponse)
                    return
                }
                self.modelAction?.displaySubmitted(feedbackNo: created.feedbackNo,
                                                   nextIdempotencyKey: FeedbackPolicy.generateIdempotencyKey())
            case let .failure(failure):
                self.handleSubmitFailure(failure)
            }
        }
    }

    private func handleSubmitFailure(_ failure: FeedbackFailure) {
        modelAction?.setSubmitting(false)
        if failure.requiresLogin {
            sessionExpiryHandler()
        }
        if failure == .imageUnavailable || failure == .invalidArgument(.imageInvalid) {
            // 服务端拒绝图片：标红截图以便重试 / 移除
            modelAction?.markUploadedImagesFailed(failure)
        }
        modelAction?.setBannerError(failure, resultUnknown: failure.isResultUncertain)
    }

    func onSuccessViewDetail() {
        guard let feedbackNo = state.submittedFeedbackNo else { return }
        modelRouter?.routeToFeedbackDetail(feedbackNo: feedbackNo)
    }

    func onSuccessBack() {
        modelAction?.setFeedbackNo(nil)
        modelAction?.clearHints()
        modelRouter?.routeBack()
    }

    func onDismissHint() {
        modelAction?.clearHints()
    }

    // MARK: - 账号隔离

    func onContextChanged() {
        let newUserId = userIdProvider()
        guard newUserId != state.contextUserId else { return }
        contextGeneration += 1
        let nextKey = FeedbackPolicy.generateIdempotencyKey()
        modelAction?.resetAll(nextIdempotencyKey: nextKey)
        modelAction?.setContextUserId(newUserId)
    }
}
