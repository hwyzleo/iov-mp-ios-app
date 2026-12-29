//
//  FeedbackModelIntentTests.swift
//  iovTests
//
//  Created by CR IOS-APP-DSN-CR-046 on 2026/12/29.
//

import XCTest
@testable import iov

/// IOS-APP-DSN-CR-046 §3 / §5：表单、列表、详情 MVI 行为与登录门禁。
final class FeedbackModelIntentTests: XCTestCase {

    // MARK: - 表单校验

    func testFormLocalValidationBlocksSubmitWithZeroRequests() {
        let service = FakeFeedbackService()
        let (intent, model) = makeForm(service: service)
        intent.viewOnAppear()

        intent.onSubmit()
        XCTAssertEqual(model.validationError, .typeRequired)
        XCTAssertTrue(service.submitCalls.isEmpty)

        intent.onSelectType(.functionIssue)
        intent.onContentChange("   \n  ")
        intent.onSubmit()
        XCTAssertEqual(model.validationError, .contentEmpty)
        XCTAssertTrue(service.submitCalls.isEmpty)

        intent.onContentChange(String(repeating: "字", count: 1001))
        intent.onSubmit()
        XCTAssertEqual(model.validationError, .contentTooLong)
        XCTAssertTrue(service.submitCalls.isEmpty)

        intent.onContentChange("正常内容")
        intent.onContactChange(String(repeating: "1", count: 101))
        intent.onSubmit()
        XCTAssertEqual(model.validationError, .contactTooLong)
        XCTAssertTrue(service.submitCalls.isEmpty)
        XCTAssertFalse(model.canSubmit)
    }

    func testFormCanSubmitAndTrimsContentAndContact() {
        let service = FakeFeedbackService()
        let (intent, model) = makeForm(service: service)
        intent.viewOnAppear()
        intent.onSelectType(.usageSuggestion)
        intent.onContentChange("  第一行\n第二行  ")
        intent.onContactChange("  13800000000  ")
        XCTAssertTrue(model.canSubmit)
        XCTAssertEqual(model.contentCodePointCount, "  第一行\n第二行  ".unicodeScalars.count,
                       "输入框计数按原始输入 Unicode 码点")
        XCTAssertEqual(model.remainingImageSlots, 4)

        intent.onSubmit()
        XCTAssertEqual(service.submitCalls.count, 1)
        let call = service.submitCalls[0]
        XCTAssertEqual(call.request.typeRaw, "USAGE_SUGGESTION")
        XCTAssertEqual(call.request.content, "第一行\n第二行", "提交内容去首尾空白、保留换行")
        XCTAssertEqual(call.request.contact, "13800000000", "提交联系方式去首尾空白")
        XCTAssertNil(call.request.imageIds)
    }

    // MARK: - 图片上传编排

    func testAddImagesRunsFullUploadChainAndRemovalDeletes() {
        let service = FakeFeedbackService()
        service.requestUploadResult = .success(makeFeedbackUpload(objectId: "obj-1"))
        service.completeResult = .success(FeedbackUploadCompleteDTO(objectId: "obj-1",
                                                                  contentType: "image/jpeg",
                                                                  sizeBytes: 64,
                                                                  statusRaw: "UPLOADED"))
        let (intent, model) = makeForm(service: service)
        intent.viewOnAppear()
        intent.onSelectType(.serviceIssue)
        intent.onContentChange("内容")

        intent.onAddImages([FeedbackImagePayload(data: Data([1, 2, 3]),
                                                filename: "shot.jpg",
                                                contentType: "image/jpeg")])

        XCTAssertEqual(service.requestUploadCalls.count, 1)
        XCTAssertEqual(service.uploadBinaryCalls.count, 1)
        XCTAssertEqual(service.completeCalls, ["obj-1"])
        XCTAssertEqual(model.images.count, 1)
        XCTAssertEqual(model.images.first?.state, .uploaded(objectId: "obj-1", imageId: "obj-1"))
        XCTAssertTrue(model.canSubmit)

        guard let id = model.images.first?.id else { return XCTFail("缺少本地图片") }
        intent.onRemoveImage(id: id)
        XCTAssertTrue(model.images.isEmpty)
        XCTAssertEqual(service.deleteCalls, ["obj-1"], "移除已上传图片需调用删除（失败不阻塞本地移除）")
        XCTAssertEqual(service.deleteResult.feedbackFailure, nil)
    }

    func testUploadFailureRetryAndDeleteFailureDoesNotBlockRemoval() {
        let service = FakeFeedbackService()
        service.requestUploadResult = .failure(.network)
        let (intent, model) = makeForm(service: service)
        intent.viewOnAppear()
        intent.onSelectType(.functionIssue)
        intent.onContentChange("内容")

        intent.onAddImages([FeedbackImagePayload(data: Data([1, 2, 3]),
                                                filename: "shot.jpg",
                                                contentType: "image/jpeg")])
        XCTAssertEqual(model.images.first?.state, .failed(.network, objectId: nil))
        XCTAssertTrue(model.hasBlockingImages)
        XCTAssertFalse(model.canSubmit)
        intent.onSubmit()
        XCTAssertTrue(service.submitCalls.isEmpty, "存在失败图片时禁止提交")
        XCTAssertTrue(model.blockingImageError)

        // 直传失败保留 objectId，重试重新走申请链路
        service.requestUploadResult = .success(makeFeedbackUpload(objectId: "obj-1"))
        service.uploadBinaryResult = .failure(.serviceUnavailable)
        guard let id = model.images.first?.id else { return XCTFail("缺少图片") }
        intent.onRetryImage(id: id)
        XCTAssertEqual(model.images.first?.state, .failed(.serviceUnavailable, objectId: "obj-1"))
        XCTAssertEqual(service.completeCalls, [])

        // 删除失败不阻塞本地移除
        service.deleteResult = .failure(.serviceUnavailable)
        intent.onRemoveImage(id: id)
        XCTAssertTrue(model.images.isEmpty)
        XCTAssertEqual(service.deleteCalls, ["obj-1"])
    }

    func testImageUploadBlocksSubmitUntilUploaded() {
        let service = FakeFeedbackService()
        var pendingCompletion: ((Result<FeedbackUploadDTO, FeedbackFailure>) -> Void)?
        service.requestUploadHandler = { _, completion in pendingCompletion = completion }
        let (intent, model) = makeForm(service: service)
        intent.viewOnAppear()
        intent.onSelectType(.functionIssue)
        intent.onContentChange("内容")

        intent.onAddImages([FeedbackImagePayload(data: Data([1]),
                                                filename: "shot.jpg",
                                                contentType: "image/jpeg")])
        XCTAssertTrue(model.images.first?.state.isUploading ?? false)
        intent.onSubmit()
        XCTAssertTrue(service.submitCalls.isEmpty, "上传中禁止提交")
        XCTAssertTrue(model.blockingImageError)
        XCTAssertNotNil(pendingCompletion)

        service.uploadBinaryResult = .success(200)
        service.completeResult = .success(FeedbackUploadCompleteDTO(objectId: "obj-late",
                                                                  contentType: "image/jpeg",
                                                                  sizeBytes: 1,
                                                                  statusRaw: "UPLOADED"))
        pendingCompletion?(.success(makeFeedbackUpload(objectId: "obj-late")))
        XCTAssertEqual(model.images.first?.state, .uploaded(objectId: "obj-late", imageId: "obj-late"))
        intent.onSubmit()
        XCTAssertEqual(service.submitCalls.count, 1)
        XCTAssertEqual(service.submitCalls.first?.request.imageIds, ["obj-late"])
    }

    func testImageCountLimitFourAndRejection() {
        let service = FakeFeedbackService()
        service.requestUploadResult = .success(makeFeedbackUpload(objectId: "obj-1"))
        service.completeResult = .success(FeedbackUploadCompleteDTO(objectId: "obj-1",
                                                                  contentType: "image/jpeg",
                                                                  sizeBytes: 1,
                                                                  statusRaw: "UPLOADED"))
        let (intent, model) = makeForm(service: service)
        intent.viewOnAppear()
        let payloads = (0..<5).map { index in
            FeedbackImagePayload(data: Data([UInt8(index + 1)]),
                                 filename: "shot-\(index).jpg",
                                 contentType: "image/jpeg")
        }
        intent.onAddImages(payloads)

        XCTAssertEqual(model.images.count, 4)
        XCTAssertEqual(model.imageRejection, .tooMany)
        XCTAssertEqual(service.requestUploadCalls.count, 4, "超额图片不入列、不发请求")
        XCTAssertEqual(model.remainingImageSlots, 0)
    }

    // MARK: - 提交成功 / 结果未知 / 幂等

    func testSubmitSuccessDisplaysFeedbackNoClearsDraftAndResetsKey() {
        let service = FakeFeedbackService()
        let initialKey = "fixed-key-123456"
        let model = FeedbackFormModel(idempotencyKey: initialKey)
        let intent = FeedbackFormIntent(model: model,
                                        service: service,
                                        sessionExpiryHandler: {},
                                        userIdProvider: { "user-1" })
        intent.viewOnAppear()
        intent.onSelectType(.functionIssue)
        intent.onContentChange("内容")
        intent.onContactChange("联系方式")
        intent.onSubmit()

        XCTAssertEqual(model.submittedFeedbackNo, "cfb_1")
        XCTAssertEqual(model.contentState, .success(feedbackNo: "cfb_1"))
        XCTAssertEqual(model.type, nil)
        XCTAssertEqual(model.content, "")
        XCTAssertEqual(model.contact, "")
        XCTAssertTrue(model.images.isEmpty)
        XCTAssertTrue(FeedbackPolicy.isValidIdempotencyKey(model.idempotencyKey))
        XCTAssertNotEqual(model.idempotencyKey, initialKey, "成功后重置幂等键")
        XCTAssertEqual(service.submitCalls.first?.key, initialKey)

        let newKey = model.idempotencyKey
        intent.onViewWillAppear()
        XCTAssertNil(model.submittedFeedbackNo, "成功态返回后展示全新表单")
        intent.onSelectType(.other)
        intent.onContentChange("新反馈")
        intent.onSubmit()
        XCTAssertEqual(service.submitCalls.count, 2)
        XCTAssertEqual(service.submitCalls[1].key, newKey, "新反馈使用新键")
    }

    func testSubmitResultUnknownKeepsSameKeyAndImagesForRetry() {
        let service = FakeFeedbackService()
        service.requestUploadResult = .success(makeFeedbackUpload(objectId: "obj-1"))
        service.completeResult = .success(FeedbackUploadCompleteDTO(objectId: "obj-1",
                                                                  contentType: "image/jpeg",
                                                                  sizeBytes: 1,
                                                                  statusRaw: "UPLOADED"))
        service.submitResult = .failure(.network)
        let (intent, model) = makeForm(service: service, key: "fixed-key-123456")
        intent.viewOnAppear()
        intent.onSelectType(.functionIssue)
        intent.onContentChange("内容")
        intent.onAddImages([FeedbackImagePayload(data: Data([1]),
                                                filename: "shot.jpg",
                                                contentType: "image/jpeg")])
        let imageIdBefore = model.images.first?.state.objectId
        XCTAssertEqual(imageIdBefore, "obj-1")

        intent.onSubmit()
        XCTAssertNil(model.submittedFeedbackNo)
        XCTAssertFalse(model.isSubmitting)
        XCTAssertEqual(model.bannerError, .network)
        XCTAssertTrue(model.resultUnknown)
        XCTAssertEqual(model.content, "内容")
        XCTAssertEqual(model.images.count, 1, "结果未知保留表单与截图")
        XCTAssertEqual(model.idempotencyKey, "fixed-key-123456")
        XCTAssertEqual(service.submitCalls.first?.key, "fixed-key-123456")
        XCTAssertEqual(service.submitCalls.first?.request.imageIds, ["obj-1"])
        let uploadsAfterFirst = service.uploadBinaryCalls.count

        service.submitResult = .success(FeedbackCreateResultDTO(feedbackNo: "cfb_retry",
                                                                statusRaw: "SUBMITTED",
                                                                createdAtText: "2026-12-29T10:00:00Z"))
        intent.onSubmit()
        XCTAssertEqual(service.submitCalls.count, 2)
        XCTAssertEqual(service.submitCalls[1].key, "fixed-key-123456", "重试必须复用同一幂等键")
        XCTAssertEqual(service.submitCalls[1].request.imageIds, ["obj-1"])
        XCTAssertEqual(service.uploadBinaryCalls.count, uploadsAfterFirst, "重试不重复上传图片")
        XCTAssertEqual(model.submittedFeedbackNo, "cfb_retry")
        XCTAssertTrue(model.images.isEmpty, "成功后清空草稿截图")

        // 其他结果不确定错误也保持同键
        let service2 = FakeFeedbackService()
        service2.submitResult = .failure(.serviceUnavailable)
        let (intent2, model2) = makeForm(service: service2, key: "fixed-key-abcdef")
        intent2.viewOnAppear()
        intent2.onSelectType(.other)
        intent2.onContentChange("内容")
        intent2.onSubmit()
        XCTAssertTrue(model2.resultUnknown)
        XCTAssertEqual(model2.idempotencyKey, "fixed-key-abcdef")
    }

    func testSubmitExplicitFailureRetainsDraftAndMarksImagesOnImageFailure() {
        let service = FakeFeedbackService()
        service.requestUploadResult = .success(makeFeedbackUpload(objectId: "obj-1"))
        service.completeResult = .success(FeedbackUploadCompleteDTO(objectId: "obj-1",
                                                                  contentType: "image/jpeg",
                                                                  sizeBytes: 1,
                                                                  statusRaw: "UPLOADED"))
        service.submitResult = .failure(.invalidArgument(.contentInvalid))
        let (intent, model) = makeForm(service: service, key: "fixed-key-123456")
        intent.viewOnAppear()
        intent.onSelectType(.functionIssue)
        intent.onContentChange("内容")
        intent.onAddImages([FeedbackImagePayload(data: Data([1]),
                                                filename: "shot.jpg",
                                                contentType: "image/jpeg")])
        intent.onSubmit()
        XCTAssertEqual(model.bannerError, .invalidArgument(.contentInvalid))
        XCTAssertFalse(model.resultUnknown)
        XCTAssertEqual(model.content, "内容")
        XCTAssertEqual(model.images.count, 1)
        XCTAssertEqual(model.idempotencyKey, "fixed-key-123456")

        service.submitResult = .failure(.imageUnavailable)
        intent.onSubmit()
        XCTAssertEqual(model.images.first?.state.failure, .imageUnavailable,
                       "服务端拒绝图片时标红对应截图以便重试/移除")
        XCTAssertFalse(model.canSubmit, "图片被标失败后禁止提交直至重试/移除")
    }

    func testSubmittingPreventsDuplicateSubmit() {
        let service = FakeFeedbackService()
        var pending: ((Result<FeedbackCreateResultDTO, FeedbackFailure>) -> Void)?
        service.submitHandler = { _, _, completion in pending = completion }
        let (intent, model) = makeForm(service: service, key: "fixed-key-123456")
        intent.viewOnAppear()
        intent.onSelectType(.functionIssue)
        intent.onContentChange("内容")

        intent.onSubmit()
        intent.onSubmit()
        intent.onSubmit()
        XCTAssertEqual(service.submitCalls.count, 1, "提交中禁重复点击")
        XCTAssertTrue(model.isSubmitting)
        XCTAssertFalse(model.canSubmit)

        pending?(.failure(.stateConflict))
        XCTAssertFalse(model.isSubmitting)
        XCTAssertEqual(model.idempotencyKey, "fixed-key-123456")
    }

    func testUnauthorizedSubmitTriggersSessionExpiry() {
        let service = FakeFeedbackService()
        service.submitResult = .failure(.unauthorized)
        var expired = 0
        let model = FeedbackFormModel(idempotencyKey: "fixed-key-123456")
        let intent = FeedbackFormIntent(model: model,
                                        service: service,
                                        sessionExpiryHandler: { expired += 1 },
                                        userIdProvider: { "user-1" })
        intent.viewOnAppear()
        intent.onSelectType(.functionIssue)
        intent.onContentChange("内容")
        intent.onSubmit()
        XCTAssertEqual(expired, 1)
        XCTAssertEqual(model.bannerError, .unauthorized)
        XCTAssertNil(model.submittedFeedbackNo, "会话失效不得伪造提交成功")
    }

    func testFormContextSwitchClearsDraftResetsKeyAndDropsLateSubmit() {
        let service = FakeFeedbackService()
        var pending: ((Result<FeedbackCreateResultDTO, FeedbackFailure>) -> Void)?
        service.submitHandler = { _, _, completion in pending = completion }
        var currentUser: String? = "user-1"
        let model = FeedbackFormModel(idempotencyKey: "fixed-key-123456")
        let intent = FeedbackFormIntent(model: model,
                                        service: service,
                                        sessionExpiryHandler: {},
                                        userIdProvider: { currentUser })
        intent.viewOnAppear()
        intent.onSelectType(.functionIssue)
        intent.onContentChange("旧账号草稿")
        intent.onSubmit()
        XCTAssertEqual(model.contextUserId, "user-1")

        currentUser = "user-2"
        intent.onContextChanged()
        XCTAssertEqual(model.contextUserId, "user-2")
        XCTAssertEqual(model.content, "")
        XCTAssertNil(model.type)
        XCTAssertNotEqual(model.idempotencyKey, "fixed-key-123456", "切换账号重置幂等键")
        XCTAssertNil(model.submittedFeedbackNo)

        pending?(.success(FeedbackCreateResultDTO(feedbackNo: "cfb_old",
                                                  statusRaw: "SUBMITTED",
                                                  createdAtText: nil)))
        XCTAssertNil(model.submittedFeedbackNo, "旧账号迟到响应必须丢弃")
        XCTAssertEqual(model.contentState, .editing)
    }

    func testFormImageUploadSessionExpiryAndContextDrop() {
        let service = FakeFeedbackService()
        var pending: ((Result<FeedbackUploadDTO, FeedbackFailure>) -> Void)?
        service.requestUploadHandler = { _, completion in pending = completion }
        var expired = 0
        var currentUser: String? = "user-1"
        let model = FeedbackFormModel(idempotencyKey: "fixed-key-123456")
        let intent = FeedbackFormIntent(model: model,
                                        service: service,
                                        sessionExpiryHandler: { expired += 1 },
                                        userIdProvider: { currentUser })
        intent.viewOnAppear()
        intent.onAddImages([FeedbackImagePayload(data: Data([1]),
                                                filename: "shot.jpg",
                                                contentType: "image/jpeg")])
        let id = model.images.first?.id ?? ""

        service.uploadBinaryResult = .success(200)
        service.completeResult = .success(FeedbackUploadCompleteDTO(objectId: "obj-1",
                                                                  contentType: "image/jpeg",
                                                                  sizeBytes: 1,
                                                                  statusRaw: "UPLOADED"))
        pending?(.failure(.unauthorized))
        XCTAssertEqual(expired, 1)
        XCTAssertEqual(model.images.first?.state, .failed(.unauthorized, objectId: nil))

        // 上传在途切换账号后，旧响应不得回写
        service.requestUploadHandler = { _, completion in pending = completion }
        intent.onRetryImage(id: id)
        currentUser = "user-2"
        intent.onContextChanged()
        pending?(.success(makeFeedbackUpload(objectId: "obj-old")))
        XCTAssertTrue(model.images.isEmpty, "切换账号清空截图且在途响应丢弃")
    }

    // MARK: - 列表 MVI

    func testListInitialEmptyAndErrorRetry() {
        let service = FakeFeedbackService()
        service.listResult = .success(FeedbackPageDTO(items: [], total: 0, page: 0, size: 10))
        let (intent, model) = makeList(service: service, userId: "user-1")
        intent.viewOnAppear()
        XCTAssertEqual(service.listCalls.count, 1)
        XCTAssertEqual(service.listCalls.first?.page, 0)
        XCTAssertEqual(service.listCalls.first?.size, 10)
        XCTAssertEqual(model.contentState, .empty)
        XCTAssertFalse(model.hasMore)

        service.listResult = .failure(.serviceUnavailable)
        intent.onRetry()
        XCTAssertEqual(model.contentState, .error(.serviceUnavailable))
        XCTAssertTrue(service.listCalls.count == 2)

        service.listResult = .success(FeedbackPageDTO(items: [makeFeedbackListItem(feedbackNo: "cfb_1")],
                                                      total: 1, page: 0, size: 10))
        intent.onRetry()
        XCTAssertEqual(model.contentState, .content)
        XCTAssertEqual(model.items.map(\.feedbackNo), ["cfb_1"])
    }

    func testListPaginationHasMoreDedupeAndLoadMoreFailureKeepsContent() {
        let service = FakeFeedbackService()
        service.listResult = .success(FeedbackPageDTO(items: [makeFeedbackListItem(feedbackNo: "cfb_1"),
                                                              makeFeedbackListItem(feedbackNo: "cfb_2")],
                                                      total: 15, page: 0, size: 10))
        let (intent, model) = makeList(service: service, userId: "user-1")
        intent.viewOnAppear()
        XCTAssertEqual(model.contentState, .content)
        XCTAssertTrue(model.hasMore)
        XCTAssertEqual(model.currentPage, 0)

        service.listHandler = { page, _, completion in
            completion(.success(FeedbackPageDTO(items: [makeFeedbackListItem(feedbackNo: "cfb_2"),
                                                        makeFeedbackListItem(feedbackNo: "cfb_3")],
                                                total: 15, page: page, size: 10)))
        }
        intent.onLoadMore()
        XCTAssertEqual(model.items.map(\.feedbackNo), ["cfb_1", "cfb_2", "cfb_3"], "按 feedbackNo 去重")
        XCTAssertEqual(model.currentPage, 1)
        XCTAssertFalse(model.hasMore, "(1+1)*10 < 15 不成立")
        XCTAssertEqual(service.listCalls.map(\.page), [0, 1])

        let callsBefore = service.listCalls.count
        intent.onLoadMore()
        XCTAssertEqual(service.listCalls.count, callsBefore, "无更多数据不再请求")

        // 加载更多失败：保留已加载内容 + banner
        service.listHandler = nil
        service.listResult = .success(FeedbackPageDTO(items: [makeFeedbackListItem(feedbackNo: "cfb_1")],
                                                      total: 25, page: 0, size: 10))
        intent.onRefresh()
        XCTAssertTrue(model.hasMore)
        service.listResult = .failure(.network)
        intent.onLoadMore()
        XCTAssertEqual(model.items.map(\.feedbackNo), ["cfb_1"], "加载更多失败保留内容")
        XCTAssertEqual(model.bannerError, .network)
        XCTAssertFalse(model.isLoadingMore)
        intent.onDismissBanner()
        XCTAssertNil(model.bannerError)
    }

    func testListRefreshDiscardsLateResponseAndKeepsContentOnFailure() {
        let service = FakeFeedbackService()
        var pending: [(Result<FeedbackPageDTO<FeedbackListItemDTO>, FeedbackFailure>) -> Void] = []
        service.listHandler = { _, _, completion in pending.append(completion) }
        let (intent, model) = makeList(service: service, userId: "user-1")
        intent.viewOnAppear()
        XCTAssertEqual(pending.count, 1)

        intent.onRefresh()
        XCTAssertEqual(pending.count, 2, "刷新作废旧代次并重新请求")
        pending[0](.success(FeedbackPageDTO(items: [makeFeedbackListItem(feedbackNo: "cfb_old")],
                                            total: 1, page: 0, size: 10)))
        XCTAssertTrue(model.items.isEmpty, "旧代次迟到响应丢弃")

        pending[1](.success(FeedbackPageDTO(items: [makeFeedbackListItem(feedbackNo: "cfb_new")],
                                            total: 1, page: 0, size: 10)))
        XCTAssertEqual(model.items.map(\.feedbackNo), ["cfb_new"])
        XCTAssertEqual(model.contentState, .content)

        service.listHandler = { _, _, completion in pending.append(completion) }
        let pendingIndex = pending.count
        intent.onRefresh()
        pending[pendingIndex](.failure(.serviceUnavailable))
        XCTAssertEqual(model.items.map(\.feedbackNo), ["cfb_new"], "刷新失败保留已加载列表")
        XCTAssertEqual(model.contentState, .content)
        XCTAssertEqual(model.bannerError, .serviceUnavailable)
    }

    func testListContextSwitchClearsAndDropsOldAccountResponse() {
        let service = FakeFeedbackService()
        var pending: [(Int, (Result<FeedbackPageDTO<FeedbackListItemDTO>, FeedbackFailure>) -> Void)] = []
        service.listHandler = { page, _, completion in pending.append((page, completion)) }
        var currentUser: String? = "user-1"
        let model = FeedbackListModel()
        let intent = FeedbackListIntent(model: model,
                                        service: service,
                                        sessionExpiryHandler: {},
                                        userIdProvider: { currentUser })
        intent.viewOnAppear()
        XCTAssertEqual(model.contextUserId, "user-1")
        XCTAssertEqual(pending.count, 1)

        currentUser = "user-2"
        intent.onContextChanged()
        XCTAssertEqual(model.contextUserId, "user-2")
        XCTAssertTrue(model.items.isEmpty, "切换账号立即清空旧账号列表")
        XCTAssertEqual(pending.count, 2)

        pending[0].1(.success(FeedbackPageDTO(items: [makeFeedbackListItem(feedbackNo: "cfb_old")],
                                              total: 1, page: 0, size: 10)))
        XCTAssertTrue(model.items.isEmpty, "旧账号迟到响应必须丢弃")

        pending[1].1(.success(FeedbackPageDTO(items: [makeFeedbackListItem(feedbackNo: "cfb_new")],
                                              total: 1, page: 0, size: 10)))
        XCTAssertEqual(model.items.map(\.feedbackNo), ["cfb_new"])

        currentUser = nil
        intent.onContextChanged()
        XCTAssertNil(model.contextUserId)
        XCTAssertTrue(model.items.isEmpty)
        XCTAssertEqual(model.contentState, .empty)
    }

    func testListMissingLoginAndUnauthorizedTriggerSessionExpiry() {
        var expired = 0
        let service = FakeFeedbackService()
        let model = FeedbackListModel()
        let intent = FeedbackListIntent(model: model,
                                        service: service,
                                        sessionExpiryHandler: { expired += 1 },
                                        userIdProvider: { nil })
        intent.viewOnAppear()
        XCTAssertEqual(model.contentState, .error(.unauthorized))
        XCTAssertEqual(expired, 1)
        XCTAssertTrue(service.listCalls.isEmpty, "缺少登录态零请求")

        let service2 = FakeFeedbackService()
        service2.listResult = .failure(.unauthorized)
        var expired2 = 0
        let model2 = FeedbackListModel()
        let intent2 = FeedbackListIntent(model: model2,
                                         service: service2,
                                         sessionExpiryHandler: { expired2 += 1 },
                                         userIdProvider: { "user-1" })
        intent2.viewOnAppear()
        XCTAssertEqual(model2.contentState, .error(.unauthorized))
        XCTAssertEqual(expired2, 1)
    }

    // MARK: - 详情 MVI

    func testDetailLoadsContentAndRefreshFailureKeepsContentWithBanner() {
        let service = FakeFeedbackService()
        service.detailResult = .success(makeDetail())
        let (intent, model) = makeDetail(service: service, userId: "user-1")
        intent.viewOnAppear()
        XCTAssertEqual(model.contentState, .content)
        XCTAssertEqual(model.detail?.feedbackNo, "cfb_1")
        XCTAssertEqual(model.detail?.content, "第一行\n第二行 <script>alert(1)</script>")
        XCTAssertNil(FeedbackViewStateMapper.handleResultText(model.detail!), "空 handleResult 展示空态")
        XCTAssertEqual(model.images.map(\.imageId), ["img-a", "img-b"], "非法 URL 丢弃并按 sortNo 排序")

        service.detailResult = .failure(.network)
        intent.onRefresh()
        XCTAssertEqual(model.contentState, .content, "刷新失败保留已加载内容")
        XCTAssertEqual(model.detail?.feedbackNo, "cfb_1")
        XCTAssertEqual(model.bannerError, .network)
        intent.onDismissBanner()
        XCTAssertNil(model.bannerError)
    }

    func testDetailInitialErrorRetryAndUnauthorized() {
        let service = FakeFeedbackService()
        service.detailResult = .failure(.notFound)
        let (intent, model) = makeDetail(service: service, userId: "user-1")
        intent.viewOnAppear()
        XCTAssertEqual(model.contentState, .error(.notFound))
        XCTAssertEqual(service.detailCalls, ["cfb_1"])

        service.detailResult = .success(makeDetail())
        intent.onRetry()
        XCTAssertEqual(model.contentState, .content)

        service.detailResult = .failure(.unauthorized)
        var expired = 0
        let service2 = FakeFeedbackService()
        service2.detailResult = .failure(.unauthorized)
        let model2 = FeedbackDetailModel()
        let intent2 = FeedbackDetailIntent(model: model2,
                                           feedbackNo: "cfb_1",
                                           service: service2,
                                           sessionExpiryHandler: { expired += 1 },
                                           userIdProvider: { "user-1" })
        intent2.viewOnAppear()
        XCTAssertEqual(model2.contentState, .error(.unauthorized))
        XCTAssertEqual(expired, 1)

        var missingExpired = 0
        let model3 = FeedbackDetailModel()
        let service3 = FakeFeedbackService()
        let intent3 = FeedbackDetailIntent(model: model3,
                                           feedbackNo: "cfb_1",
                                           service: service3,
                                           sessionExpiryHandler: { missingExpired += 1 },
                                           userIdProvider: { nil })
        intent3.viewOnAppear()
        XCTAssertEqual(model3.contentState, .error(.unauthorized))
        XCTAssertEqual(missingExpired, 1)
        XCTAssertTrue(service3.detailCalls.isEmpty)
    }

    func testDetailContextSwitchClearsAndDropsLateResponse() {
        let service = FakeFeedbackService()
        var pending: [(Result<FeedbackDetailDTO, FeedbackFailure>) -> Void] = []
        service.detailHandler = { _, completion in pending.append(completion) }
        var currentUser: String? = "user-1"
        let model = FeedbackDetailModel()
        let intent = FeedbackDetailIntent(model: model,
                                          feedbackNo: "cfb_1",
                                          service: service,
                                          sessionExpiryHandler: {},
                                          userIdProvider: { currentUser })
        intent.viewOnAppear()
        XCTAssertEqual(pending.count, 1)

        currentUser = "user-2"
        intent.onContextChanged()
        XCTAssertEqual(model.contextUserId, "user-2")
        XCTAssertNil(model.detail)
        XCTAssertEqual(pending.count, 2)

        pending[0](.success(makeDetail(feedbackNo: "cfb_old")))
        XCTAssertNil(model.detail, "旧账号迟到详情响应丢弃")

        pending[1](.success(makeDetail(feedbackNo: "cfb_new")))
        XCTAssertEqual(model.detail?.feedbackNo, "cfb_new")
        XCTAssertEqual(model.contentState, .content)

        currentUser = nil
        intent.onContextChanged()
        XCTAssertNil(model.detail)
        XCTAssertEqual(model.contentState, .error(.unauthorized))
    }

    // MARK: - 登录门禁

    func testLoginGateLoggedInRunsImmediately() {
        let gate = CommunityFakeLoginGate(isLoggedIn: true)
        let coordinator = FeedbackLoginCoordinator(gate: gate)
        var runs = 0
        let handled = coordinator.requireLogin { runs += 1 }
        XCTAssertTrue(handled)
        XCTAssertEqual(runs, 1)
        XCTAssertFalse(coordinator.showLogin)
    }

    func testLoginGateLoggedOutResumesOnceAndCancelNotifies() {
        let gate = CommunityFakeLoginGate(isLoggedIn: false)
        let coordinator = FeedbackLoginCoordinator(gate: gate)
        var runs = 0
        var cancelled = 0
        coordinator.onLoginCancelled = { cancelled += 1 }

        XCTAssertFalse(coordinator.requireLogin { runs += 1 })
        XCTAssertTrue(coordinator.showLogin)
        XCTAssertEqual(runs, 0)

        gate.completeLogin()
        XCTAssertEqual(runs, 1, "登录成功后自动续跑一次")
        XCTAssertFalse(coordinator.showLogin)
        gate.completeLogin()
        XCTAssertEqual(runs, 1, "重复登录事件不得重复续跑")

        let gate2 = CommunityFakeLoginGate(isLoggedIn: false)
        let coordinator2 = FeedbackLoginCoordinator(gate: gate2)
        var runs2 = 0
        var cancelled2 = 0
        coordinator2.onLoginCancelled = { cancelled2 += 1 }
        coordinator2.requireLogin { runs2 += 1 }
        coordinator2.handleLoginDismissed()
        gate2.completeLogin()
        XCTAssertEqual(runs2, 0, "取消登录不得续跑")
        XCTAssertEqual(cancelled2, 1)
        coordinator2.handleLoginDismissed()
        XCTAssertEqual(cancelled2, 1, "无待续跑动作不重复提示")
        XCTAssertEqual(cancelled, 0)
    }

    // MARK: - SUT

    private func makeForm(service: FakeFeedbackService,
                          key: String = "fixed-key-123456") -> (FeedbackFormIntent, FeedbackFormModel) {
        let model = FeedbackFormModel(idempotencyKey: key)
        let intent = FeedbackFormIntent(model: model,
                                        service: service,
                                        sessionExpiryHandler: {},
                                        userIdProvider: { "user-1" })
        return (intent, model)
    }

    private func makeList(service: FakeFeedbackService,
                          userId: String?) -> (FeedbackListIntent, FeedbackListModel) {
        let model = FeedbackListModel()
        let intent = FeedbackListIntent(model: model,
                                        service: service,
                                        sessionExpiryHandler: {},
                                        userIdProvider: { userId })
        return (intent, model)
    }

    private func makeDetail(service: FakeFeedbackService,
                            userId: String?) -> (FeedbackDetailIntent, FeedbackDetailModel) {
        let model = FeedbackDetailModel()
        let intent = FeedbackDetailIntent(model: model,
                                          feedbackNo: "cfb_1",
                                          service: service,
                                          sessionExpiryHandler: {},
                                          userIdProvider: { userId })
        return (intent, model)
    }

    private func makeDetail(feedbackNo: String = "cfb_1") -> FeedbackDetailDTO {
        FeedbackDetailDTO(feedbackNo: feedbackNo,
                          typeRaw: "FUNCTION_ISSUE",
                          content: "第一行\n第二行 <script>alert(1)</script>",
                          contact: "   ",
                          source: "APP",
                          statusRaw: "PROCESSING",
                          handleResult: "  ",
                          createdAtText: "2026-12-29T10:00:00Z",
                          updatedAtText: "2026-12-29T11:00:00Z",
                          images: [
                            FeedbackImageDTO(imageId: "img-b", contentType: "image/png", sizeBytes: 2,
                                             sortNo: 2, url: "https://cdn.example.com/b.png"),
                            FeedbackImageDTO(imageId: "img-bad", contentType: "image/png", sizeBytes: 2,
                                             sortNo: 1, url: "javascript:alert(1)"),
                            FeedbackImageDTO(imageId: "img-a", contentType: "image/jpeg", sizeBytes: 1,
                                             sortNo: 1, url: "https://cdn.example.com/a.jpg")
                          ])
    }
}
