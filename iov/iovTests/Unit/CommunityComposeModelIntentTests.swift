//
//  CommunityComposeModelIntentTests.swift
//  iovTests
//
//  Created by CR IOS-APP-DSN-CR-032 on 2026/12/11.
//

import XCTest
import Combine
@testable import iov

/// §40.6 / §40.8 / §40.9：发帖 / 编辑 / 转发页的 MVI 行为（预填、图片上传链路、提交门禁、失败降级）。
final class CommunityComposeModelIntentTests: XCTestCase {

    private var cancellables: Set<AnyCancellable> = []

    override func tearDown() {
        cancellables.removeAll()
        super.tearDown()
    }

    // MARK: - 首屏状态

    func testCreateModeStartsInContentStateWithoutRequests() {
        let service = FakeCommunityService()
        let (intent, model) = makeSUT(mode: .create, service: service)

        intent.viewOnAppear()

        XCTAssertEqual(model.contentState, .content)
        XCTAssertTrue(service.detailCalls.isEmpty, "发帖模式不拉原帖")
        XCTAssertFalse(model.canSubmit, "空表单不可提交")
    }

    func testEditModePrefillsContentAndImages() {
        let service = FakeCommunityService()
        let postWithImages = CommunityViewStateMapper.mapPost(CommPostDTO(postId: "post-1",
                                                                          userId: "u-1",
                                                                          content: "原正文",
                                                                          images: ["https://cdn/a.jpg"]))!
        service.detailResults = [.success(CommunityPostDetailViewState(post: postWithImages,
                                                                       comments: [],
                                                                       commentTotal: 0,
                                                                       commentPage: 0,
                                                                       commentSize: 20))]
        let (intent, model) = makeSUT(mode: .edit(postId: "post-1"), service: service)

        intent.viewOnAppear()

        XCTAssertEqual(service.detailCalls, ["post-1"])
        XCTAssertEqual(model.text, "原正文")
        XCTAssertEqual(model.images.count, 1)
        XCTAssertEqual(model.images.first?.accessURL?.absoluteString, "https://cdn/a.jpg")
        XCTAssertEqual(model.originalPost?.postId, "post-1")
        XCTAssertTrue(model.canSubmit, "预填后可直接保存")
    }

    func testRepostModeShowsOriginalAndAllowsEmptyContent() {
        let service = FakeCommunityService()
        service.detailResults = [.success(communityDetailState("post-1"))]
        let (intent, model) = makeSUT(mode: .repost(postId: "post-1"), service: service)

        intent.viewOnAppear()

        XCTAssertEqual(model.originalPost?.postId, "post-1")
        XCTAssertEqual(model.text, "", "转发不预填正文（附言与原文无关）")
        XCTAssertTrue(model.images.isEmpty)
        XCTAssertTrue(model.canSubmit, "转发附言可空")
    }

    func testEditModeLoadFailureShowsErrorState() {
        let service = FakeCommunityService()
        service.detailResults = [.failure(.notFound)]
        let (intent, model) = makeSUT(mode: .edit(postId: "post-1"), service: service)

        intent.viewOnAppear()

        XCTAssertEqual(model.contentState, .error(.notFound))
        XCTAssertFalse(model.isLoadingOriginalPost)
    }

    // MARK: - 正文规则

    func testTextTooLongBlocksSubmit() {
        let service = FakeCommunityService()
        let (intent, model) = makeSUT(mode: .create, service: service)

        intent.updateText(String(repeating: "字", count: CommunityComposeRules.maxContentLength + 1))

        XCTAssertFalse(model.canSubmit)
        intent.submit()
        XCTAssertTrue(service.createPostCalls.isEmpty, "超长正文本地拦截，不发请求")
        XCTAssertEqual(model.presentationError, .invalidArgument)
    }

    func testEmptyFormBlocksSubmit() {
        let service = FakeCommunityService()
        let (intent, model) = makeSUT(mode: .create, service: service)

        intent.updateText("   ")
        intent.submit()

        XCTAssertTrue(service.createPostCalls.isEmpty)
        XCTAssertEqual(model.presentationError, .invalidArgument)
    }

    // MARK: - 图片上传链路

    func testAddingImageRunsFullUploadChain() {
        let service = FakeCommunityService()
        service.imageUploadTaskResults = [.success(communityImageUploadTask())]
        service.imageCompleteResults = [.success(communityImageUploadResult())]
        let (intent, model) = makeSUT(mode: .create, service: service)

        intent.addImages([CommunityComposeImagePayload(data: communityImageData(),
                                                       filename: "image-1.png",
                                                       contentType: "image/png")])

        XCTAssertEqual(service.imageUploadRequestCalls.count, 1)
        XCTAssertEqual(service.imageUploadRequestCalls.first?.contentType, "image/png")
        XCTAssertEqual(service.imageUploadBinaryCalls, ["obj-1"], "申请成功后必须直传")
        XCTAssertEqual(service.imageCompleteCalls, ["obj-1"], "直传成功后必须完成确认")
        XCTAssertEqual(model.images.count, 1)
        XCTAssertEqual(model.images.first?.accessURL?.absoluteString, "https://cdn.example.com/comm/images/obj-1.jpg")
        XCTAssertTrue(model.canSubmit, "只有图片没有正文也可提交")
    }

    func testUploadFailureKeepsImageForRetryAndDoesNotBlockSubmit() {
        let service = FakeCommunityService()
        service.imageUploadTaskResults = [.failure(.network)]
        let (intent, model) = makeSUT(mode: .create, service: service)

        intent.addImages([CommunityComposeImagePayload(data: communityImageData(),
                                                       filename: "image-1.png",
                                                       contentType: "image/png")])

        XCTAssertEqual(model.images.count, 1)
        XCTAssertEqual(model.images.first?.state, .failed(.network))
        XCTAssertFalse(model.canSubmit, "只有一张失败图片且正文为空 → 不可提交")

        intent.updateText("正文")
        XCTAssertTrue(model.canSubmit, "失败图片不参与提交，也不阻塞整单")
    }

    func testRetryImageRestartsChain() {
        let service = FakeCommunityService()
        service.imageUploadTaskResults = [.failure(.network)]
        let (intent, model) = makeSUT(mode: .create, service: service)
        intent.addImages([CommunityComposeImagePayload(data: communityImageData(),
                                                       filename: "image-1.png",
                                                       contentType: "image/png")])
        guard let imageId = model.images.first?.id else { return XCTFail("缺少图片") }

        service.imageUploadTaskResults = [.success(communityImageUploadTask())]
        service.imageCompleteResults = [.success(communityImageUploadResult())]
        intent.retryImage(id: imageId)

        XCTAssertEqual(service.imageUploadRequestCalls.count, 2, "重试需重新走申请链路")
        XCTAssertEqual(model.images.first?.state,
                       .uploaded(accessURL: URL(string: "https://cdn.example.com/comm/images/obj-1.jpg")!))
    }

    func testRemoveImageDropsItFromSubmission() {
        let service = FakeCommunityService()
        service.imageUploadTaskResults = [.success(communityImageUploadTask())]
        service.imageCompleteResults = [.success(communityImageUploadResult())]
        service.createPostResults = [.success(communityPostState("post-1"))]
        let (intent, model) = makeSUT(mode: .create, service: service)
        intent.addImages([CommunityComposeImagePayload(data: communityImageData(),
                                                       filename: "image-1.png",
                                                       contentType: "image/png")])
        guard let imageId = model.images.first?.id else { return XCTFail("缺少图片") }

        intent.removeImage(id: imageId)
        intent.updateText("正文")
        intent.submit()

        XCTAssertTrue(model.images.isEmpty)
        XCTAssertEqual(service.createPostCalls.first?.images, [])
    }

    func testUnsupportedImageTypeIsRejectedAndReported() {
        let service = FakeCommunityService()
        let (intent, model) = makeSUT(mode: .create, service: service)

        intent.addImages([CommunityComposeImagePayload(data: Data([0x01]),
                                                       filename: "image-1.gif",
                                                       contentType: "image/gif")])

        XCTAssertTrue(model.images.isEmpty)
        XCTAssertEqual(model.imageRejection, .unsupportedType)
        XCTAssertTrue(service.imageUploadRequestCalls.isEmpty, "被拒图片不发请求")
    }

    func testImageCountLimitIsTwenty() {
        let service = FakeCommunityService()
        service.imageUploadTaskResults = Array(repeating: .success(communityImageUploadTask()), count: 25)
        service.imageCompleteResults = Array(repeating: .success(communityImageUploadResult()), count: 25)
        let (intent, model) = makeSUT(mode: .create, service: service)

        let payloads = (0..<25).map { index in
            CommunityComposeImagePayload(data: communityImageData(), filename: "image-\(index).png", contentType: "image/png")
        }
        intent.addImages(payloads)

        XCTAssertEqual(model.images.count, CommunityComposeRules.maxImageCount)
        XCTAssertEqual(model.imageRejection, .tooMany)
    }

    func testRepostModeIgnoresImages() {
        let service = FakeCommunityService()
        service.detailResults = [.success(communityDetailState("post-1"))]
        let (intent, model) = makeSUT(mode: .repost(postId: "post-1"), service: service)
        intent.viewOnAppear()

        intent.addImages([CommunityComposeImagePayload(data: communityImageData(),
                                                       filename: "image-1.png",
                                                       contentType: "image/png")])

        XCTAssertTrue(model.images.isEmpty, "转发不接收图片")
        XCTAssertTrue(service.imageUploadRequestCalls.isEmpty)
    }

    // MARK: - 提交

    func testCreateSubmitSendsTrimmedContentAndAccessURLs() {
        let service = FakeCommunityService()
        service.imageUploadTaskResults = [.success(communityImageUploadTask())]
        service.imageCompleteResults = [.success(communityImageUploadResult())]
        service.createPostResults = [.success(communityPostState("post-1"))]
        let (intent, model) = makeSUT(mode: .create, service: service)
        intent.addImages([CommunityComposeImagePayload(data: communityImageData(),
                                                       filename: "image-1.png",
                                                       contentType: "image/png")])

        intent.updateText("  正文内容  ")
        intent.submit()

        XCTAssertEqual(service.createPostCalls.count, 1)
        XCTAssertEqual(service.createPostCalls.first?.content, "正文内容")
        XCTAssertEqual(service.createPostCalls.first?.images,
                       ["https://cdn.example.com/comm/images/obj-1.jpg"])
        XCTAssertEqual(model.toast, .submittedPending)
        XCTAssertFalse(model.isSubmitting)
    }

    func testSubmitIsNotDuplicatedWhileInFlight() {
        let service = FakeCommunityService()
        service.createPostResults = [.success(communityPostState("post-1"))]
        let (intent, model) = makeSUT(mode: .create, service: service)
        intent.updateText("正文")

        intent.submit()
        // 提交成功后已结束提交态；再用「提交中」状态直接校验门禁
        XCTAssertEqual(service.createPostCalls.count, 1)
        model.beginSubmit()
        XCTAssertFalse(model.canSubmit)
        intent.submit()
        XCTAssertEqual(service.createPostCalls.count, 1, "提交中不得重复提交")
        model.endSubmit()
    }

    func testSubmitWaitsForInFlightUploads() {
        let service = FakeCommunityService()
        let (intent, model) = makeSUT(mode: .create, service: service)
        model.updateText("正文")
        model.appendImages([communityComposeImage(id: "i1", state: .uploading, data: communityImageData())])

        XCTAssertFalse(model.canSubmit)
        intent.submit()

        XCTAssertTrue(service.createPostCalls.isEmpty, "图片仍在上传时不得提交（避免丢图）")
        XCTAssertEqual(model.presentationError, .invalidArgument)
    }

    func testEditSubmitUsesUpdateEndpointAndKeepsPrefilledImages() {
        let service = FakeCommunityService()
        service.detailResults = [.success(CommunityPostDetailViewState(
            post: CommunityViewStateMapper.mapPost(CommPostDTO(postId: "post-1",
                                                               userId: "u-1",
                                                               content: "原正文",
                                                               images: ["https://cdn/a.jpg"]))!,
            comments: [],
            commentTotal: 0,
            commentPage: 0,
            commentSize: 20))]
        service.updatePostResults = [.success(communityPostState("post-1"))]
        let (intent, model) = makeSUT(mode: .edit(postId: "post-1"), service: service)
        intent.viewOnAppear()

        intent.updateText("更新正文")
        intent.submit()

        XCTAssertEqual(service.updatePostCalls.count, 1)
        XCTAssertEqual(service.updatePostCalls.first?.postId, "post-1")
        XCTAssertEqual(service.updatePostCalls.first?.content, "更新正文")
        XCTAssertEqual(service.updatePostCalls.first?.images, ["https://cdn/a.jpg"],
                       "编辑保留未删除的原图（已是服务端 accessUrl）")
        XCTAssertEqual(model.toast, .updatedPending)
    }

    func testRepostSubmitSendsNilContentForEmptySupplementaryText() {
        let service = FakeCommunityService()
        service.detailResults = [.success(communityDetailState("post-1"))]
        service.repostResults = [.success(communityPostState("post-2"))]
        let (intent, model) = makeSUT(mode: .repost(postId: "post-1"), service: service)
        intent.viewOnAppear()

        intent.submit()

        XCTAssertEqual(service.repostCalls.count, 1)
        XCTAssertEqual(service.repostCalls.first?.postId, "post-1")
        XCTAssertNil(service.repostCalls.first?.content, "空附言不传 content")
        XCTAssertEqual(model.toast, .submittedPending)
    }

    func testSubmitFailureKeepsDraftAndShowsError() {
        let service = FakeCommunityService()
        service.createPostResults = [.failure(.serviceUnavailable)]
        let (intent, model) = makeSUT(mode: .create, service: service)
        intent.updateText("正文")

        intent.submit()

        XCTAssertEqual(model.presentationError, .serviceUnavailable)
        XCTAssertFalse(model.isSubmitting)
        XCTAssertNil(model.toast)
        XCTAssertEqual(model.text, "正文", "失败保留草稿")
    }

    func testSuccessToastDismissClosesScreen() {
        let service = FakeCommunityService()
        service.createPostResults = [.success(communityPostState("post-1"))]
        let (intent, model) = makeSUT(mode: .create, service: service)
        intent.updateText("正文")
        intent.submit()

        let expectation = expectation(description: "close")
        model.routerSubject.close
            .sink { expectation.fulfill() }
            .store(in: &cancellables)

        intent.onSuccessToastDismissed()

        wait(for: [expectation], timeout: 2)
        XCTAssertNil(model.toast)
    }

    func testCloseRoutesWithoutSubmitting() {
        let service = FakeCommunityService()
        let (intent, model) = makeSUT(mode: .create, service: service)
        intent.updateText("正文")

        let expectation = expectation(description: "close")
        model.routerSubject.close
            .sink { expectation.fulfill() }
            .store(in: &cancellables)

        intent.close()

        wait(for: [expectation], timeout: 2)
        XCTAssertTrue(service.createPostCalls.isEmpty)
    }

    // MARK: - Helpers

    private func makeSUT(mode: CommunityComposeMode,
                         service: FakeCommunityService) -> (CommunityComposeIntent, CommunityComposeModel) {
        let model = CommunityComposeModel(mode: mode)
        let intent = CommunityComposeIntent(model: model, mode: mode, service: service)
        return (intent, model)
    }
}
