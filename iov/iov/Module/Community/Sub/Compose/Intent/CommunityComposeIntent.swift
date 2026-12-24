//
//  CommunityComposeIntent.swift
//  iov
//
//  Created by CR IOS-APP-DSN-CR-032 on 2026/12/11.
//

import Foundation

final class CommunityComposeIntent: MviIntentProtocol {

    private weak var modelAction: CommunityComposeModelActionProtocol?
    private weak var modelRouter: CommunityComposeModelRouterProtocol?
    private weak var modelState: CommunityComposeModelStateProtocol?

    private let mode: CommunityComposeMode
    private let service: CommunityServiceProtocol

    /// 原帖加载代次：仅用于丢弃迟到的预填响应
    private var generation = 0
    private var isOriginalPostLoading = false

    /// 话题选择器代次：关闭 / 重开 / 重试递增，丢弃迟到响应
    private var topicsGeneration = 0
    /// 话题分页游标（当前已应用页码，0 基）
    private var topicsPage = 0
    private var topicsSize = CommunityTopicPicker.pageSize

    init(model: CommunityComposeModelActionProtocol & CommunityComposeModelRouterProtocol & CommunityComposeModelStateProtocol,
         mode: CommunityComposeMode,
         service: CommunityServiceProtocol = RealCommunityService()) {
        self.modelAction = model
        self.modelRouter = model
        self.modelState = model
        self.mode = mode
        self.service = service
    }

    func viewOnAppear() {
        guard !mode.isCreate else { return }
        guard modelState?.originalPost == nil, !isOriginalPostLoading else { return }
        loadOriginalPost()
    }
}

extension CommunityComposeIntent: CommunityComposeIntentProtocol {

    func updateText(_ text: String) {
        modelAction?.updateText(text)
    }

    func addImages(_ payloads: [CommunityComposeImagePayload]) {
        guard mode.allowsImages, !payloads.isEmpty else { return }
        guard let state = modelState else { return }

        var accepted: [CommunityComposeImageViewState] = []
        var rejection: CommunityComposeImageRejection?
        var nextCount = state.images.count

        for payload in payloads {
            let reason = CommunityComposeRules.rejection(contentType: payload.contentType,
                                                        size: Int64(payload.data.count),
                                                        currentImageCount: nextCount)
            if let reason = reason {
                // 同类问题只提示第一条，避免连续弹多条
                if rejection == nil { rejection = reason }
                continue
            }
            nextCount += 1
            accepted.append(CommunityComposeImageViewState(id: "local-\(UUID().uuidString)",
                                                          data: payload.data,
                                                          filename: payload.filename,
                                                          contentType: payload.contentType,
                                                          state: .pending))
        }

        modelAction?.appendImages(accepted)
        if let rejection = rejection {
            modelAction?.displayImageRejection(rejection)
        }
        // 逐张上传：每张独立链路，单张失败可重试 / 移除，不阻塞整单
        for image in accepted {
            startUpload(id: image.id)
        }
    }

    func reportImageRejection(_ reason: CommunityComposeImageRejection) {
        modelAction?.displayImageRejection(reason)
    }

    func retryImage(id: String) {
        guard let image = modelState?.images.first(where: { $0.id == id }) else { return }
        guard image.state.failure != nil else { return }
        startUpload(id: id)
    }

    func removeImage(id: String) {
        modelAction?.removeImage(id: id)
    }

    func onSelectLocation(_ location: CommunityPostLocation) {
        guard mode.allowsLocation else { return }
        let normalized = CommunityComposeRules.normalizedLocation(location)
        guard let normalized = normalized else {
            modelAction?.clearLocation()
            return
        }
        guard normalized.isValidForSubmission else {
            modelAction?.setPresentationError(.invalidArgument)
            return
        }
        modelAction?.applyLocation(normalized)
    }

    func onClearLocation() {
        guard mode.allowsLocation else { return }
        modelAction?.clearLocation()
    }

    // MARK: - 话题选择（CR-040）

    func onUpdateCursorOffset(_ offset: Int) {
        modelAction?.updateCursorOffset(offset)
    }

    func onOpenTopicPicker() {
        guard mode.allowsTopics else { return }
        modelAction?.openTopicPicker()
        loadTopicsFirstPage()
    }

    func onDismissTopicPicker() {
        guard mode.allowsTopics else { return }
        topicsGeneration += 1
        modelAction?.closeTopicPicker()
    }

    func onRetryTopics() {
        guard mode.allowsTopics else { return }
        modelAction?.openTopicPicker()
        loadTopicsFirstPage()
    }

    func onLoadMoreTopics() {
        guard mode.allowsTopics, let state = modelState else { return }
        guard state.showsTopicPicker,
              state.topicsState == .content,
              state.topicsHasMore,
              !state.isLoadingMoreTopics else { return }
        let generation = topicsGeneration
        let nextPage = topicsPage + 1
        let size = topicsSize > 0 ? topicsSize : CommunityTopicPicker.pageSize
        modelAction?.beginLoadMoreTopics()
        service.loadTopics(page: nextPage, size: size) { [weak self] result in
            guard let self = self else { return }
            self.onMain {
                guard generation == self.topicsGeneration, self.modelState?.showsTopicPicker == true else { return }
                switch result {
                case let .success(page):
                    self.topicsPage = max(nextPage, page.page)
                    self.topicsSize = page.size > 0 ? page.size : size
                    self.modelAction?.applyTopicPage(page, append: true)
                case let .failure(failure):
                    self.modelAction?.displayTopicsLoadMoreError(failure)
                    self.handleAuthFailure(failure)
                }
            }
        }
    }

    func onSelectTopic(_ topic: CommunityTopicViewState) {
        guard mode.allowsTopics, let state = modelState else { return }
        let selection = NSRange(location: max(state.cursorOffset, 0), length: 0)
        switch CommunityTopicInsertion.insert(topicName: topic.name,
                                              into: state.text,
                                              selection: selection) {
        case let .success(result):
            modelAction?.applyTopicInsertion(result)
        case let .failure(failure):
            modelAction?.displayTopicInsertionFailure(failure)
        }
    }

    func onDismissTopicInsertionFailure() {
        modelAction?.clearTopicInsertionFailure()
    }

    func submit() {
        guard let state = modelState else { return }
        guard CommunityComposeRules.canSubmit(mode: state.mode,
                                              text: state.text,
                                              images: state.images,
                                              isSubmitting: state.isSubmitting) else {
            modelAction?.setPresentationError(.invalidArgument)
            return
        }
        let content = CommunityComposeRules.normalizedContent(state.text)
        let images = CommunityComposeRules.accessURLs(from: state.images)
        let location = mode.allowsLocation ? CommunityComposeRules.normalizedLocation(state.location) : nil
        if let location = location, !location.isValidForSubmission {
            modelAction?.setPresentationError(.invalidArgument)
            return
        }
        modelAction?.beginSubmit()

        switch mode {
        case .create:
            service.createPost(content: content, images: images, location: location) { [weak self] result in
                self?.handleSubmit(result)
            }
        case let .edit(postId):
            service.updatePost(postId: postId, content: content, images: images, location: location) { [weak self] result in
                self?.handleSubmit(result)
            }
        case let .repost(postId):
            service.repostPost(postId: postId, content: content) { [weak self] result in
                self?.handleSubmit(result)
            }
        }
    }

    func dismissImageRejection() {
        modelAction?.dismissImageRejection()
    }

    func dismissPresentationError() {
        modelAction?.setPresentationError(nil)
    }

    func onSuccessToastDismissed() {
        modelAction?.clearToast()
        modelRouter?.closeScreen()
    }

    func close() {
        modelRouter?.closeScreen()
    }
}

// MARK: - Private

private extension CommunityComposeIntent {

    // MARK: 原帖预填

    func loadOriginalPost() {
        guard let postId = mode.postId, !postId.isEmpty else {
            modelAction?.displayLoadError(.invalidArgument)
            return
        }
        isOriginalPostLoading = true
        generation += 1
        let currentGeneration = generation
        modelAction?.displayLoading()

        service.loadPostDetail(postId: postId) { [weak self] result in
            guard let self = self else { return }
            self.onMain {
                guard currentGeneration == self.generation else { return }
                self.isOriginalPostLoading = false
                switch result {
                case let .success(detail):
                    self.modelAction?.applyOriginalPost(detail.post)
                case let .failure(failure):
                    self.modelAction?.displayLoadError(failure)
                    self.handleAuthFailure(failure)
                }
            }
        }
    }

    // MARK: 话题列表（CR-040）

    func loadTopicsFirstPage() {
        topicsGeneration += 1
        let generation = topicsGeneration
        topicsPage = 0
        topicsSize = CommunityTopicPicker.pageSize
        service.loadTopics(page: 0, size: topicsSize) { [weak self] result in
            guard let self = self else { return }
            self.onMain {
                guard generation == self.topicsGeneration, self.modelState?.showsTopicPicker == true else { return }
                switch result {
                case let .success(page):
                    self.topicsPage = max(page.page, 0)
                    self.topicsSize = page.size > 0 ? page.size : CommunityTopicPicker.pageSize
                    self.modelAction?.applyTopicPage(page, append: false)
                case let .failure(failure):
                    self.modelAction?.displayTopicsError(failure)
                    self.handleAuthFailure(failure)
                }
            }
        }
    }

    // MARK: 图片上传链路（申请 → 直传 → 完成确认）

    func startUpload(id: String) {
        guard let image = modelState?.images.first(where: { $0.id == id }) else { return }
        // 只允许「待上传」或「失败重试」进入链路，避免同一条链路重复发起
        switch image.state {
        case .pending, .failed:
            break
        case .uploading, .uploaded:
            return
        }
        // 预填的原图（服务端 accessUrl）无本地字节，无需上传
        guard !image.data.isEmpty else { return }
        let data = image.data
        modelAction?.beginImageUpload(id: id)

        service.requestImageUpload(filename: image.filename,
                                   contentType: image.contentType,
                                   size: Int64(data.count)) { [weak self] result in
            guard let self = self else { return }
            self.onMain {
                switch result {
                case let .success(task):
                    self.uploadBinary(task: task, imageId: id, data: data)
                case let .failure(failure):
                    self.modelAction?.failImageUpload(id: id, failure: failure)
                    self.handleAuthFailure(failure)
                }
            }
        }
    }

    func uploadBinary(task: CommunityImageUploadTaskViewState, imageId: String, data: Data) {
        service.uploadImageBinary(task: task, data: data) { [weak self] result in
            guard let self = self else { return }
            self.onMain {
                switch result {
                case .success:
                    self.completeUpload(task: task, imageId: imageId)
                case let .failure(failure):
                    self.modelAction?.failImageUpload(id: imageId, failure: failure)
                    self.handleAuthFailure(failure)
                }
            }
        }
    }

    func completeUpload(task: CommunityImageUploadTaskViewState, imageId: String) {
        service.completeImageUpload(objectId: task.objectId) { [weak self] result in
            guard let self = self else { return }
            self.onMain {
                switch result {
                case let .success(uploaded):
                    self.modelAction?.applyImageUploaded(id: imageId, accessURL: uploaded.accessURL)
                case let .failure(failure):
                    self.modelAction?.failImageUpload(id: imageId, failure: failure)
                    self.handleAuthFailure(failure)
                }
            }
        }
    }

    // MARK: 提交

    func handleSubmit(_ result: Result<ExplorePostItemViewState, CommunityFailure>) {
        self.onMain {
            switch result {
            case .success:
                self.modelAction?.displaySubmitted(mode: self.mode)
            case let .failure(failure):
                self.modelAction?.displaySubmitError(failure)
                self.handleAuthFailure(failure)
            }
        }
    }

    /// 认证失效走既有会话失效流程（其余失败由页面内图片状态 / 提示条表达）
    func handleAuthFailure(_ failure: CommunityFailure) {
        if failure == .unauthorized {
            AuthEnvironment.shared.handleSessionExpired()
        }
    }

    func onMain(_ action: @escaping () -> Void) {
        if Thread.isMainThread {
            action()
        } else {
            DispatchQueue.main.async(execute: action)
        }
    }
}
