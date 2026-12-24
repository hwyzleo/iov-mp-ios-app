//
//  CommunityComposeModel.swift
//  iov
//
//  Created by CR IOS-APP-DSN-CR-032 on 2026/12/11.
//

import SwiftUI

final class CommunityComposeModel: ObservableObject, CommunityComposeModelStateProtocol {

    let mode: CommunityComposeMode

    @Published private(set) var contentState: CommunityComposeTypes.Model.ContentState
    @Published private(set) var text: String = ""
    @Published private(set) var images: [CommunityComposeImageViewState] = []
    @Published private(set) var originalPost: ExplorePostItemViewState?
    /// 已选地点（发帖 / 编辑可带；CR-039）
    @Published private(set) var location: CommunityPostLocation?
    /// 正文光标位置（UTF-16 偏移；CR-040 话题插入位置）
    @Published private(set) var cursorOffset: Int = 0
    /// 话题选择器是否展示（sheet）
    @Published private(set) var showsTopicPicker = false
    /// 话题选择器条目（置顶优先，保持服务端顺序）
    @Published private(set) var topics: [CommunityTopicViewState] = []
    /// 话题选择器加载状态
    @Published private(set) var topicsState: CommunityTopicPickerState = .idle
    @Published private(set) var isLoadingMoreTopics = false
    @Published private(set) var topicsHasMore = false
    @Published private(set) var topicsLoadMoreError: CommunityFailure?
    @Published private(set) var topicInsertionFailure: CommunityTopicInsertionFailure?
    @Published private(set) var isSubmitting = false
    @Published private(set) var imageRejection: CommunityComposeImageRejection?
    @Published private(set) var presentationError: CommunityFailure?
    @Published private(set) var toast: CommunityComposeTypes.Model.Toast?
    @Published private(set) var isLoadingOriginalPost = false

    /// 已预填过原帖：重复进入（视图重建）不再覆盖用户输入
    private var didPrefill = false

    init(mode: CommunityComposeMode) {
        self.mode = mode
        // 发帖模式无预填，直接进入可编辑态
        self.contentState = mode.isCreate ? .content : .loading
        self.isLoadingOriginalPost = !mode.isCreate
    }

    /// 规则唯一入口：正文 / 图片 / 提交态联合判定
    var canSubmit: Bool {
        return CommunityComposeRules.canSubmit(mode: mode,
                                               text: text,
                                               images: images,
                                               isSubmitting: isSubmitting)
    }

    var remainingImageSlots: Int {
        return CommunityComposeRules.remainingImageSlots(currentImageCount: images.count)
    }

    func isTopicAdded(_ name: String) -> Bool {
        return CommunityTopicInsertion.containsTopic(name, in: text)
    }
}

// MARK: - Action Protocol

extension CommunityComposeModel: CommunityComposeModelActionProtocol {

    func displayLoading() {
        isLoadingOriginalPost = true
        if originalPost == nil {
            contentState = .loading
        }
    }

    func displayError(text: String) {
        displayLoadError(.unknown)
    }

    func updateText(_ text: String) {
        self.text = text
        // 正文变短时光标不得悬空（钳到文本末尾）
        cursorOffset = min(max(cursorOffset, 0), text.utf16.count)
    }

    func applyOriginalPost(_ post: ExplorePostItemViewState) {
        originalPost = post
        isLoadingOriginalPost = false
        contentState = .content
        presentationError = nil
        prefetchIfNeeded(post)
    }

    func applyLocation(_ location: CommunityPostLocation?) {
        let normalized = CommunityComposeRules.normalizedLocation(location)
        self.location = normalized
        presentationError = nil
    }

    func clearLocation() {
        location = nil
        presentationError = nil
    }

    // MARK: 话题选择器（CR-040）

    func updateCursorOffset(_ offset: Int) {
        cursorOffset = min(max(offset, 0), text.utf16.count)
    }

    func openTopicPicker() {
        showsTopicPicker = true
        topics = []
        topicsState = .loading
        isLoadingMoreTopics = false
        topicsHasMore = false
        topicsLoadMoreError = nil
        topicInsertionFailure = nil
    }

    func closeTopicPicker() {
        showsTopicPicker = false
        isLoadingMoreTopics = false
    }

    func beginLoadMoreTopics() {
        isLoadingMoreTopics = true
        topicsLoadMoreError = nil
    }

    func applyTopicPage(_ page: CommunityTopicPageViewState, append: Bool) {
        isLoadingMoreTopics = false
        topicsLoadMoreError = nil
        topicsHasMore = page.hasMore
        if append {
            var seen = Set(topics.map { $0.topicId })
            for topic in page.items where !seen.contains(topic.topicId) {
                seen.insert(topic.topicId)
                topics.append(topic)
            }
            if topics.isEmpty {
                topicsState = .empty
            } else if topicsState != .content {
                topicsState = .content
            }
        } else {
            topics = page.items
            topicsState = page.items.isEmpty ? .empty : .content
        }
    }

    func displayTopicsError(_ failure: CommunityFailure) {
        isLoadingMoreTopics = false
        if topics.isEmpty {
            topicsState = .error(failure)
        } else {
            topicsLoadMoreError = failure
        }
    }

    func displayTopicsLoadMoreError(_ failure: CommunityFailure) {
        isLoadingMoreTopics = false
        topicsLoadMoreError = failure
    }

    func applyTopicInsertion(_ result: CommunityTopicInsertionResult) {
        text = result.text
        cursorOffset = min(max(result.cursor, 0), result.text.utf16.count)
        topicInsertionFailure = nil
        showsTopicPicker = false
        isLoadingMoreTopics = false
    }

    func displayTopicInsertionFailure(_ failure: CommunityTopicInsertionFailure) {
        topicInsertionFailure = failure
    }

    func clearTopicInsertionFailure() {
        topicInsertionFailure = nil
    }

    func displayLoadError(_ failure: CommunityFailure) {
        isLoadingOriginalPost = false
        if originalPost == nil {
            contentState = .error(failure)
        } else {
            presentationError = failure
        }
    }

    func appendImages(_ images: [CommunityComposeImageViewState]) {
        guard !images.isEmpty else { return }
        let accepted = Array(images.prefix(remainingImageSlots))
        self.images.append(contentsOf: accepted)
        imageRejection = nil
    }

    func removeImage(id: String) {
        images.removeAll { $0.id == id }
    }

    func beginImageUpload(id: String) {
        updateImage(id: id) { image in
            image.state = .uploading
        }
        presentationError = nil
    }

    func applyImageUploaded(id: String, accessURL: URL) {
        updateImage(id: id) { image in
            image.state = .uploaded(accessURL: accessURL)
        }
    }

    func failImageUpload(id: String, failure: CommunityFailure) {
        updateImage(id: id) { image in
            image.state = .failed(failure)
        }
    }

    func displayImageRejection(_ rejection: CommunityComposeImageRejection) {
        imageRejection = rejection
    }

    func dismissImageRejection() {
        imageRejection = nil
    }

    func beginSubmit() {
        isSubmitting = true
        presentationError = nil
    }

    func endSubmit() {
        isSubmitting = false
    }

    func displaySubmitted(mode: CommunityComposeMode) {
        isSubmitting = false
        presentationError = nil
        toast = mode.isEdit ? .updatedPending : .submittedPending
    }

    func displaySubmitError(_ failure: CommunityFailure) {
        isSubmitting = false
        presentationError = failure
    }

    func setPresentationError(_ failure: CommunityFailure?) {
        presentationError = failure
    }

    func clearToast() {
        toast = nil
    }

    // MARK: - Private

    /// 编辑模式预填正文、原图与地点（原图已是服务端 `accessUrl`，无需重新上传）
    private func prefetchIfNeeded(_ post: ExplorePostItemViewState) {
        guard mode.isEdit, !didPrefill else { return }
        didPrefill = true
        if text.isEmpty, let content = post.content {
            text = content
        }
        if location == nil, let existing = post.location {
            location = CommunityComposeRules.normalizedLocation(existing)
        }
        guard images.isEmpty else { return }
        images = post.images.compactMap { image in
            guard let url = image.url else { return nil }
            return CommunityComposeImageViewState(id: "prefill-\(images.count)-\(url.absoluteString)",
                                                 data: Data(),
                                                 filename: url.lastPathComponent,
                                                 contentType: "",
                                                 state: .uploaded(accessURL: url))
        }
    }

    private func updateImage(id: String, mutate: (inout CommunityComposeImageViewState) -> Void) {
        guard let index = images.firstIndex(where: { $0.id == id }) else { return }
        var image = images[index]
        mutate(&image)
        images[index] = image
    }
}

// MARK: - Route

extension CommunityComposeModel: CommunityComposeModelRouterProtocol {
    func closeScreen() {
        AppRouter.shared.pop()
    }
}
