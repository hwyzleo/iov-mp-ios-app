//
//  FeedbackFlowIntegrationTests.swift
//  iovTests
//
//  Created by CR IOS-APP-DSN-CR-046 on 2026/12/29.
//

import XCTest
@testable import iov

/// IOS-APP-DSN-CR-046 §5：StubURLProtocol → RealFeedbackService → Intent/Model 全链路集成。
final class FeedbackFlowIntegrationTests: XCTestCase {

    private var service: RealFeedbackService!

    override func setUp() {
        super.setUp()
        AuthEnvironment.shared.sessionRepository.clearSession()
        StubURLProtocol.reset()
        service = RealFeedbackService(api: makeStubbedDependencies().feedbackAPI)
    }

    override func tearDown() {
        StubURLProtocol.reset()
        AuthEnvironment.shared.sessionRepository.clearSession()
        service = nil
        super.tearDown()
    }

    // MARK: - 提交全链路 + 结果未知幂等重试

    func testSubmitFlowUnknownResultRetryKeepsSameKeyAndDoesNotReupload() {
        var uploadGenerateCount = 0
        var putCount = 0
        var completeCount = 0
        var createCount = 0
        var idempotencyKeys: [String] = []
        var createBodies: [[String: Any]] = []

        StubURLProtocol.handler = { request in
            let path = request.url?.path ?? ""
            let method = request.httpMethod ?? ""
            if method == "POST", path == "/api/mobile/crm/v1/feedback/images/uploads" {
                uploadGenerateCount += 1
                return .json(feedbackEnvelope(data: feedbackUploadJSON(
                    objectId: "obj-1",
                    uploadUrl: "https://oss.example.com/upload/obj-1?sign=secret")))
            }
            if method == "PUT", request.url?.host == "oss.example.com" {
                putCount += 1
                return .empty(status: 200)
            }
            if method == "POST", path == "/api/mobile/crm/v1/feedback/images/uploads/obj-1/complete" {
                completeCount += 1
                return .json(feedbackEnvelope(data: feedbackUploadCompleteJSON(objectId: "obj-1")))
            }
            if method == "POST", path == "/api/mobile/crm/v1/feedback" {
                createCount += 1
                idempotencyKeys.append(request.value(forHTTPHeaderField: "Idempotency-Key") ?? "")
                createBodies.append(Self.jsonBody(request) ?? [:])
                if createCount == 1 {
                    // 5xx：结果未知，必须保留同键重试
                    return .json(feedbackEnvelope(data: feedbackCreateJSON(), code: "103013"), status: 500)
                }
                return .json(feedbackEnvelope(data: feedbackCreateJSON(feedbackNo: "cfb_retry_1")))
            }
            return .json(feedbackEnvelope(data: nil, code: "103023"), status: 404)
        }

        let model = FeedbackFormModel(idempotencyKey: "initial-key-123456")
        let intent = FeedbackFormIntent(model: model,
                                        service: service,
                                        sessionExpiryHandler: {},
                                        userIdProvider: { "user-1" })
        intent.viewOnAppear()
        intent.onSelectType(.functionIssue)
        intent.onContentChange("第一行\n第二行")
        intent.onContactChange(" 13800000000 ")
        intent.onAddImages([FeedbackImagePayload(data: communityImageData(),
                                                filename: "shot.png",
                                                contentType: "image/png")])

        waitUntil(description: "图片上传完成") {
            model.images.first?.state.isUploaded == true
        }
        XCTAssertEqual(uploadGenerateCount, 1)
        XCTAssertEqual(putCount, 1)
        XCTAssertEqual(completeCount, 1)

        intent.onSubmit()
        waitUntil(description: "首次提交失败结果未知") {
            model.resultUnknown && model.bannerError == .serviceUnavailable && !model.isSubmitting
        }
        XCTAssertNil(model.submittedFeedbackNo)
        XCTAssertEqual(model.idempotencyKey, "initial-key-123456")
        XCTAssertEqual(model.content, "第一行\n第二行", "结果未知保留表单内容")
        XCTAssertEqual(model.images.count, 1, "结果未知保留已上传截图")
        XCTAssertEqual(createCount, 1)
        XCTAssertEqual(idempotencyKeys.first, "initial-key-123456")
        XCTAssertEqual(createBodies.first?["imageIds"] as? [String], ["obj-1"])
        XCTAssertEqual(createBodies.first?["contact"] as? String, "13800000000")
        XCTAssertEqual(createBodies.first?["type"] as? String, "FUNCTION_ISSUE")
        XCTAssertNil(createBodies.first?["vehicleId"])
        XCTAssertNil(createBodies.first?["orderId"])

        intent.onSubmit()
        waitUntil(description: "同键重试成功") {
            model.submittedFeedbackNo == "cfb_retry_1"
        }
        XCTAssertEqual(createCount, 2, "结果未知重试仅再发一次创建请求")
        XCTAssertEqual(idempotencyKeys, ["initial-key-123456", "initial-key-123456"], "必须复用同一幂等键")
        XCTAssertEqual(createBodies.last?["imageIds"] as? [String], ["obj-1"])
        XCTAssertEqual(uploadGenerateCount, 1, "重试不重复申请上传")
        XCTAssertEqual(putCount, 1, "重试不重复直传")
        XCTAssertEqual(completeCount, 1, "重试不重复确认")
        XCTAssertEqual(model.contentState, .success(feedbackNo: "cfb_retry_1"))
        XCTAssertEqual(model.content, "", "成功后清空草稿")
        XCTAssertNotEqual(model.idempotencyKey, "initial-key-123456", "成功后重置幂等键")

        let putRequest = StubURLProtocol.requests.first { $0.httpMethod == "PUT" }
        XCTAssertEqual(putRequest?.url?.absoluteString, "https://oss.example.com/upload/obj-1?sign=secret")
        XCTAssertNil(putRequest?.value(forHTTPHeaderField: "Authorization"), "直传不带业务鉴权头")
        XCTAssertNil(putRequest?.value(forHTTPHeaderField: "X-Client-Id"))
        let createRequest = StubURLProtocol.requests.last { $0.url?.path == "/api/mobile/crm/v1/feedback" }
        XCTAssertNotNil(createRequest?.value(forHTTPHeaderField: "X-Client-Id"), "创建请求走公共头")
    }

    // MARK: - 上传失败重试与移除删除

    func testImageUploadFailureRetryAndRemoveDeletes() {
        var generateCount = 0
        var putCount = 0
        var completeCount = 0
        var deleteCount = 0
        var lastDeletePath = ""

        StubURLProtocol.handler = { request in
            let path = request.url?.path ?? ""
            let method = request.httpMethod ?? ""
            if method == "POST", path == "/api/mobile/crm/v1/feedback/images/uploads" {
                generateCount += 1
                let objectId = generateCount == 1 ? "obj-1" : "obj-2"
                return .json(feedbackEnvelope(data: feedbackUploadJSON(
                    objectId: objectId,
                    uploadUrl: "https://oss.example.com/upload/\(objectId)?sign=secret")))
            }
            if method == "PUT", request.url?.host == "oss.example.com" {
                putCount += 1
                return .empty(status: putCount == 1 ? 503 : 200)
            }
            if method == "POST", path.hasSuffix("/complete") {
                completeCount += 1
                let objectId = generateCount == 1 ? "obj-1" : "obj-2"
                return .json(feedbackEnvelope(data: feedbackUploadCompleteJSON(objectId: objectId)))
            }
            if method == "DELETE", path.hasPrefix("/api/mobile/crm/v1/feedback/images/") {
                deleteCount += 1
                lastDeletePath = path
                return .json(feedbackEnvelope(data: nil))
            }
            return .json(feedbackEnvelope(data: nil, code: "103023"), status: 404)
        }

        let model = FeedbackFormModel(idempotencyKey: "fixed-key-123456")
        let intent = FeedbackFormIntent(model: model,
                                        service: service,
                                        sessionExpiryHandler: {},
                                        userIdProvider: { "user-1" })
        intent.viewOnAppear()
        intent.onAddImages([FeedbackImagePayload(data: communityImageData(),
                                                filename: "shot.png",
                                                contentType: "image/png")])
        waitUntil(description: "直传失败") {
            model.images.first?.state.failure == .serviceUnavailable
        }
        XCTAssertEqual(model.images.first?.state.objectId, "obj-1")
        XCTAssertEqual(completeCount, 0, "直传失败不得调用确认")

        guard let imageId = model.images.first?.id else { return XCTFail("缺少图片") }
        intent.onRetryImage(id: imageId)
        waitUntil(description: "重试上传成功") {
            model.images.first?.state == .uploaded(objectId: "obj-2", imageId: "obj-2")
        }
        XCTAssertEqual(generateCount, 2)
        XCTAssertEqual(putCount, 2)
        XCTAssertEqual(completeCount, 1)

        intent.onRemoveImage(id: imageId)
        XCTAssertTrue(model.images.isEmpty)
        waitUntil(description: "移除后调用删除") {
            deleteCount == 1
        }
        XCTAssertEqual(lastDeletePath, "/api/mobile/crm/v1/feedback/images/obj-2")
    }

    // MARK: - 列表 / 详情全链路 + 账号切换清理

    func testListDetailFlowAndAccountSwitchCleansData() {
        var accountPhase = 0
        StubURLProtocol.handler = { request in
            let path = request.url?.path ?? ""
            let method = request.httpMethod ?? ""
            if method == "GET", path == "/api/mobile/crm/v1/feedback" {
                let query = Self.queryItems(request.url)
                XCTAssertEqual(query["size"], "10")
                if query["page"] == "1" {
                    return .json(feedbackEnvelope(data: feedbackPageJSON(
                        items: [feedbackListItemJSON(feedbackNo: "cfb_2"),
                                feedbackListItemJSON(feedbackNo: "cfb_3")],
                        total: 11, page: 1, size: 10)))
                }
                if accountPhase == 1 {
                    return .json(feedbackEnvelope(data: feedbackPageJSON(
                        items: [feedbackListItemJSON(feedbackNo: "cfb_u2")],
                        total: 1, page: 0, size: 10)))
                }
                return .json(feedbackEnvelope(data: feedbackPageJSON(
                    items: [feedbackListItemJSON(feedbackNo: "cfb_1"),
                            feedbackListItemJSON(feedbackNo: "cfb_2")],
                    total: 11, page: 0, size: 10)))
            }
            if method == "GET", path == "/api/mobile/crm/v1/feedback/cfb_1" {
                if accountPhase == 1 {
                    return .json(feedbackEnvelope(data: feedbackDetailJSON(
                        feedbackNo: "cfb_u2",
                        type: "OTHER",
                        content: "新账号反馈",
                        contact: "13900000000",
                        status: "COMPLETED",
                        handleResult: "已处理")))
                }
                return .json(feedbackEnvelope(data: feedbackDetailJSON(
                    feedbackNo: "cfb_1",
                    type: "FUNCTION_ISSUE",
                    content: "第一行\n第二行 <script>alert(1)</script>",
                    contact: nil,
                    status: "PROCESSING",
                    handleResult: nil,
                    images: [
                        feedbackImageJSON(imageId: "img-b", sortNo: 2, url: "https://cdn.example.com/b.jpg"),
                        feedbackImageJSON(imageId: "img-bad", sortNo: 1, url: "javascript:alert(1)"),
                        feedbackImageJSON(imageId: "img-a", sortNo: 1, url: "https://cdn.example.com/a.jpg")
                    ])))
            }
            if method == "GET", path == "/api/mobile/crm/v1/feedback/cfb_u2" {
                return .json(feedbackEnvelope(data: feedbackDetailJSON(
                    feedbackNo: "cfb_u2",
                    type: "OTHER",
                    content: "新账号反馈",
                    contact: "13900000000",
                    status: "COMPLETED",
                    handleResult: "已处理")))
            }
            return .json(feedbackEnvelope(data: nil, code: "103023"), status: 404)
        }

        var currentUser: String? = "user-1"
        let listModel = FeedbackListModel()
        let listIntent = FeedbackListIntent(model: listModel,
                                            service: service,
                                            sessionExpiryHandler: {},
                                            userIdProvider: { currentUser })
        listIntent.viewOnAppear()
        waitUntil(description: "列表首屏加载") {
            listModel.contentState == .content
        }
        XCTAssertEqual(listModel.items.map(\.feedbackNo), ["cfb_1", "cfb_2"])
        XCTAssertTrue(listModel.hasMore)

        listIntent.onLoadMore()
        waitUntil(description: "加载更多去重") {
            listModel.items.map(\.feedbackNo) == ["cfb_1", "cfb_2", "cfb_3"]
        }
        XCTAssertFalse(listModel.hasMore)

        let listRequests = StubURLProtocol.requests.filter { $0.url?.path == "/api/mobile/crm/v1/feedback" }
        XCTAssertEqual(listRequests.map { Self.queryItems($0.url)["page"] }, ["0", "1"])

        let detailModel = FeedbackDetailModel()
        let detailIntent = FeedbackDetailIntent(model: detailModel,
                                                feedbackNo: "cfb_1",
                                                service: service,
                                                sessionExpiryHandler: {},
                                                userIdProvider: { currentUser })
        detailIntent.viewOnAppear()
        waitUntil(description: "详情加载") {
            detailModel.contentState == .content
        }
        XCTAssertEqual(detailModel.detail?.content, "第一行\n第二行 <script>alert(1)</script>")
        XCTAssertNil(FeedbackViewStateMapper.handleResultText(detailModel.detail!), "无处理结果显示空态")
        XCTAssertNil(FeedbackViewStateMapper.contactText(detailModel.detail!), "未填写联系方式显示空态")
        XCTAssertEqual(detailModel.images.map(\.imageId), ["img-a", "img-b"], "丢弃非法 URL 并按 sortNo 排序")
        XCTAssertTrue(StubURLProtocol.requests.contains { $0.url?.path == "/api/mobile/crm/v1/feedback/cfb_1" })

        // 切换账号：立即清理旧账号数据并加载新账号数据
        accountPhase = 1
        currentUser = "user-2"
        listIntent.onContextChanged()
        waitUntil(description: "切换账号后列表刷新") {
            listModel.items.map(\.feedbackNo) == ["cfb_u2"]
        }
        XCTAssertEqual(listModel.contextUserId, "user-2")
        XCTAssertFalse(listModel.items.contains { $0.feedbackNo == "cfb_2" }, "不得残留上一账号数据")

        detailIntent.onContextChanged()
        waitUntil(description: "切换账号后详情刷新") {
            detailModel.detail?.feedbackNo == "cfb_u2"
        }
        XCTAssertEqual(detailModel.detail?.content, "新账号反馈")
        XCTAssertEqual(detailModel.detail?.handleResult, "已处理")

        // 退出登录：清理内存数据
        currentUser = nil
        listIntent.onContextChanged()
        XCTAssertTrue(listModel.items.isEmpty)
        XCTAssertEqual(listModel.contentState, .empty)
        detailIntent.onContextChanged()
        XCTAssertNil(detailModel.detail)
        XCTAssertEqual(detailModel.contentState, .error(.unauthorized))
    }

    // MARK: - 会话失效

    func testSubmitUnauthorizedTriggersSessionExpiry() {
        StubURLProtocol.handler = { _ in
            .json(feedbackEnvelope(data: nil, code: "103003"), status: 401)
        }
        var expired = 0
        let model = FeedbackFormModel(idempotencyKey: "fixed-key-123456")
        let intent = FeedbackFormIntent(model: model,
                                        service: service,
                                        sessionExpiryHandler: { expired += 1 },
                                        userIdProvider: { "user-1" })
        intent.viewOnAppear()
        intent.onSelectType(.other)
        intent.onContentChange("保留内容")
        intent.onSubmit()
        waitUntil(description: "401 触发会话失效") {
            expired == 1 && model.bannerError == .unauthorized
        }
        XCTAssertNil(model.submittedFeedbackNo, "会话失效不得伪造成功")
        XCTAssertEqual(model.content, "保留内容")
        XCTAssertEqual(model.idempotencyKey, "fixed-key-123456")
    }

    // MARK: - Helpers

    private static func queryItems(_ url: URL?) -> [String: String] {
        guard let url = url,
              let components = URLComponents(url: url, resolvingAgainstBaseURL: false) else { return [:] }
        var result: [String: String] = [:]
        for item in components.queryItems ?? [] {
            result[item.name] = item.value ?? ""
        }
        return result
    }

    private static func jsonBody(_ request: URLRequest) -> [String: Any]? {
        if let body = request.httpBody {
            return try? JSONSerialization.jsonObject(with: body) as? [String: Any]
        }
        guard let stream = request.httpBodyStream else { return nil }
        stream.open()
        defer { stream.close() }
        var data = Data()
        let bufferSize = 1024
        let buffer = UnsafeMutablePointer<UInt8>.allocate(capacity: bufferSize)
        defer { buffer.deallocate() }
        while stream.hasBytesAvailable {
            let read = stream.read(buffer, maxLength: bufferSize)
            if read <= 0 { break }
            data.append(buffer, count: read)
        }
        return try? JSONSerialization.jsonObject(with: data) as? [String: Any]
    }
}
