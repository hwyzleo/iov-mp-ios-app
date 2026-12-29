//
//  FeedbackContractTests.swift
//  iovTests
//
//  Created by CR IOS-APP-DSN-CR-046 on 2026/12/29.
//

import XCTest
import Alamofire
@testable import iov

/// IOS-APP-DSN-CR-046 §2 / §5：FeedbackAPI 六端点请求契约、预签名直传、错误面与本地零请求拦截。
final class FeedbackContractTests: XCTestCase {

    private var service: RealFeedbackService!
    private var dependencies: AppDependencies!
    private var sessionRepository: AuthSessionRepository!

    override func setUp() {
        super.setUp()
        AuthEnvironment.shared.sessionRepository.clearSession()
        StubURLProtocol.reset()
        sessionRepository = AuthSessionRepository(credentialStore: FakeCredentialStore(),
                                                  legacyStore: FakeLegacyCredentialStore())
        let client = APIClient(networkManager: makeStubbedNetworkManager(),
                               sessionRepository: sessionRepository,
                               refreshCoordinator: AuthEnvironment.shared.refreshCoordinator,
                               baseURL: { AppConfig.baseURL })
        dependencies = AppDependencies(apiClient: client)
        service = RealFeedbackService(api: dependencies.feedbackAPI)
    }

    override func tearDown() {
        StubURLProtocol.reset()
        AuthEnvironment.shared.sessionRepository.clearSession()
        service = nil
        dependencies = nil
        sessionRepository = nil
        super.tearDown()
    }

    // MARK: - 端点定义

    func testBasePathAndEndpointPathsMethods() {
        XCTAssertEqual(FeedbackAPI.feedbackBasePath, "/api/mobile/crm/v1/feedback")

        let upload = FeedbackUploadRequestDTO(originalFilename: "a.jpg", contentType: "image/jpeg", size: 10)
        let create = FeedbackEndpoint.create(request: FeedbackCreateRequestDTO(type: .other, content: "内容"),
                                             idempotencyKey: "abcdef1234567890")

        XCTAssertEqual(FeedbackEndpoint.imageUploadGenerate(upload).path,
                       "/api/mobile/crm/v1/feedback/images/uploads")
        XCTAssertEqual(FeedbackEndpoint.imageUploadGenerate(upload).method, .post)

        XCTAssertEqual(FeedbackEndpoint.imageUploadComplete(objectId: "obj/1 2").path,
                       "/api/mobile/crm/v1/feedback/images/uploads/obj%2F1%202/complete")
        XCTAssertEqual(FeedbackEndpoint.imageUploadComplete(objectId: "obj/1 2").method, .post)

        XCTAssertEqual(FeedbackEndpoint.imageDelete(objectId: "obj/1 2").path,
                       "/api/mobile/crm/v1/feedback/images/obj%2F1%202")
        XCTAssertEqual(FeedbackEndpoint.imageDelete(objectId: "obj/1 2").method, .delete)

        XCTAssertEqual(create.path, "/api/mobile/crm/v1/feedback")
        XCTAssertEqual(create.method, .post)
        XCTAssertEqual(create.extraHeaders?["Idempotency-Key"], "abcdef1234567890")

        XCTAssertEqual(FeedbackEndpoint.list(page: 0, size: 10).path, "/api/mobile/crm/v1/feedback")
        XCTAssertEqual(FeedbackEndpoint.list(page: 0, size: 10).method, .get)

        XCTAssertEqual(FeedbackEndpoint.detail(feedbackNo: "cfb/1 2").path,
                       "/api/mobile/crm/v1/feedback/cfb%2F1%202")
        XCTAssertEqual(FeedbackEndpoint.detail(feedbackNo: "cfb/1 2").method, .get)
    }

    func testListParametersClampPageAndSize() {
        let low = FeedbackEndpoint.list(page: -5, size: 0).parameters
        XCTAssertEqual(low["page"] as? Int, 0)
        XCTAssertEqual(low["size"] as? Int, 1)

        let high = FeedbackEndpoint.list(page: 3, size: 100).parameters
        XCTAssertEqual(high["page"] as? Int, 3)
        XCTAssertEqual(high["size"] as? Int, 50)

        let normal = FeedbackEndpoint.list(page: 2, size: 10).parameters
        XCTAssertEqual(normal["page"] as? Int, 2)
        XCTAssertEqual(normal["size"] as? Int, 10)
    }

    func testEndpointAuthAndLoggingPolicy() {
        let endpoint = FeedbackEndpoint.create(request: FeedbackCreateRequestDTO(type: .other, content: "x"),
                                                idempotencyKey: "abcdef1234567890")
        if case .standard = endpoint.authMode {
            // expected
        } else {
            XCTFail("反馈端点必须使用 .standard 认证模式")
        }
        XCTAssertFalse(endpoint.logResponseBody, "响应包含正文/联系方式/签名 URL，不得打印响应体")
        XCTAssertFalse(endpoint.logRequestDetails, "请求含正文/联系方式/幂等键，不得打印请求参数/头")
    }

    // MARK: - 图片上传申请

    func testImageUploadGenerateContract() {
        try? sessionRepository.saveSession(makeSession(accessToken: "token-1"))
        StubURLProtocol.handler = { _ in
            .json(feedbackEnvelope(data: feedbackUploadJSON(objectId: "obj-1",
                                                            uploadUrl: "https://oss.example.com/upload?sig=secret")))
        }

        let result = waitFeedbackResult { completion in
            self.service.requestImageUpload(
                FeedbackUploadRequestDTO(originalFilename: "  shot.jpg  ",
                                         contentType: "image/jpg",
                                         size: 2048),
                completion: completion)
        }
        guard case let .success(upload) = result else {
            return XCTFail("申请图片上传应成功: \(result)")
        }
        XCTAssertEqual(upload.objectId, "obj-1")
        XCTAssertEqual(upload.uploadUrl, "https://oss.example.com/upload?sig=secret")
        XCTAssertEqual(upload.httpMethod, "PUT")
        XCTAssertNotNil(upload.expiresAt)

        let request = StubURLProtocol.requests.first
        XCTAssertEqual(request?.httpMethod, "POST")
        XCTAssertEqual(request?.url?.path, "/api/mobile/crm/v1/feedback/images/uploads")
        XCTAssertEqual(request?.value(forHTTPHeaderField: "Authorization"), "Bearer token-1")
        XCTAssertNotNil(request?.value(forHTTPHeaderField: "X-Client-Id"), "经公共头统一注入")
        XCTAssertNil(request?.value(forHTTPHeaderField: "X-Account-Id"))

        let body = feedbackRequestBody(request)
        XCTAssertEqual(body?["originalFilename"] as? String, "shot.jpg", "文件名去首尾空白")
        XCTAssertEqual(body?["contentType"] as? String, "image/jpeg", "image/jpg 归一为 image/jpeg")
        XCTAssertEqual(body?["size"] as? Int64, 2048)
        XCTAssertNil(body?["vehicleId"])
        XCTAssertNil(body?["orderId"])
    }

    // MARK: - 直传

    func testImageBinaryPutUsesAbsoluteURLWithoutBusinessHeaders() {
        StubURLProtocol.handler = { _ in .empty(status: 200) }
        let data = Data([0x89, 0x50, 0x4E, 0x47])

        let result = waitFeedbackResult { completion in
            self.service.uploadImageBinary(url: "https://oss.example.com/upload/obj-1?sign=secret&q=1",
                                           data: data,
                                           contentType: "image/jpeg",
                                           completion: completion)
        }
        guard case .success(let status) = result else {
            return XCTFail("直传应成功")
        }
        XCTAssertEqual(status, 200)

        let request = StubURLProtocol.requests.first
        XCTAssertEqual(request?.httpMethod, "PUT")
        XCTAssertEqual(request?.url?.absoluteString,
                       "https://oss.example.com/upload/obj-1?sign=secret&q=1",
                       "必须原样使用预签名地址，不拼接业务 baseURL")
        XCTAssertEqual(request?.value(forHTTPHeaderField: "Content-Type"), "image/jpeg")
        XCTAssertNil(request?.value(forHTTPHeaderField: "Authorization"), "直传不带业务鉴权头")
        XCTAssertNil(request?.value(forHTTPHeaderField: "X-Client-Id"))
        XCTAssertNil(request?.value(forHTTPHeaderField: "X-Device-Id"))
        XCTAssertEqual(request?.avatarTestBody, data)
    }

    func testImageBinaryPutMapsHTTPStatusCodes() {
        StubURLProtocol.handler = { _ in .empty(status: 403) }
        XCTAssertEqual(uploadBinaryFailure(), .imageUnavailable)

        StubURLProtocol.reset()
        StubURLProtocol.handler = { _ in .empty(status: 404) }
        XCTAssertEqual(uploadBinaryFailure(), .imageUnavailable)

        StubURLProtocol.reset()
        StubURLProtocol.handler = { _ in .empty(status: 503) }
        XCTAssertEqual(uploadBinaryFailure(), .serviceUnavailable)

        StubURLProtocol.reset()
        StubURLProtocol.handler = { _ in .empty(status: 408) }
        XCTAssertEqual(uploadBinaryFailure(), .serviceUnavailable)

        StubURLProtocol.reset()
        StubURLProtocol.handler = { _ in .empty(status: 400) }
        XCTAssertEqual(uploadBinaryFailure(), .invalidResponse)
    }

    // MARK: - 确认 / 删除

    func testCompleteUploadEncodesPathAndRequiresUploadedStatus() {
        StubURLProtocol.handler = { _ in
            .json(feedbackEnvelope(data: feedbackUploadCompleteJSON(objectId: "obj/1 2")))
        }
        let success = waitFeedbackResult { completion in
            self.service.completeImageUpload(objectId: "obj/1 2", completion: completion)
        }
        guard case let .success(complete) = success else {
            return XCTFail("确认上传应成功")
        }
        XCTAssertTrue(complete.isUploaded)
        let request = StubURLProtocol.requests.first
        XCTAssertEqual(request?.httpMethod, "POST")
        XCTAssertTrue((request?.url?.absoluteString ?? "")
            .contains("/api/mobile/crm/v1/feedback/images/uploads/obj%2F1%202/complete"))

        StubURLProtocol.reset()
        StubURLProtocol.handler = { _ in
            .json(feedbackEnvelope(data: feedbackUploadCompleteJSON(status: "PENDING")))
        }
        let pending = waitFeedbackResult { completion in
            self.service.completeImageUpload(objectId: "obj-1", completion: completion)
        }
        XCTAssertEqual(pending.feedbackFailure, .imageUnavailable, "非 UPLOADED 不得视为上传成功")
    }

    func testCompleteUploadRejectsMissingOrMismatchedObjectId() {
        StubURLProtocol.handler = { _ in
            .json(feedbackEnvelope(data: feedbackUploadCompleteJSON(objectId: "obj-other")))
        }
        let mismatched = waitFeedbackResult { completion in
            self.service.completeImageUpload(objectId: "obj-1", completion: completion)
        }
        XCTAssertEqual(mismatched.feedbackFailure, .invalidResponse)

        StubURLProtocol.reset()
        StubURLProtocol.handler = { _ in .json(feedbackEnvelope(data: nil)) }
        let missing = waitFeedbackResult { completion in
            self.service.completeImageUpload(objectId: "obj-1", completion: completion)
        }
        XCTAssertEqual(missing.feedbackFailure, .invalidResponse)
    }

    func testDeleteImageEncodesPathAndAcceptsEmptyData() {
        StubURLProtocol.handler = { _ in .json(feedbackEnvelope(data: nil)) }
        let result = waitFeedbackResult { completion in
            self.service.deleteImage(objectId: "obj/1 2", completion: completion)
        }
        guard case .success = result else {
            return XCTFail("删除应成功")
        }
        let request = StubURLProtocol.requests.first
        XCTAssertEqual(request?.httpMethod, "DELETE")
        XCTAssertTrue((request?.url?.absoluteString ?? "")
            .contains("/api/mobile/crm/v1/feedback/images/obj%2F1%202"))
    }

    // MARK: - 创建 / 列表 / 详情

    func testCreateFeedbackContract() {
        StubURLProtocol.handler = { _ in
            .json(feedbackEnvelope(data: feedbackCreateJSON(feedbackNo: "cfb_001")))
        }
        let request = FeedbackCreateRequestDTO(type: .functionIssue,
                                                content: "  第一行\n第二行  ",
                                                contact: " 13800000000 ",
                                                imageIds: ["obj-1", "obj-1", " obj-2 "])
        let key = "idem_Key-12345678"

        let result = waitFeedbackResult { completion in
            self.service.submitFeedback(request, idempotencyKey: key, completion: completion)
        }
        guard case let .success(created) = result else {
            return XCTFail("创建反馈应成功: \(result)")
        }
        XCTAssertEqual(created.feedbackNo, "cfb_001")
        XCTAssertEqual(created.status, .submitted)

        let http = StubURLProtocol.requests.first
        XCTAssertEqual(http?.httpMethod, "POST")
        XCTAssertEqual(http?.url?.path, "/api/mobile/crm/v1/feedback")
        XCTAssertEqual(http?.value(forHTTPHeaderField: "Idempotency-Key"), key)
        let body = feedbackRequestBody(http)
        XCTAssertEqual(body?["type"] as? String, "FUNCTION_ISSUE")
        XCTAssertEqual(body?["content"] as? String, "第一行\n第二行")
        XCTAssertEqual(body?["contact"] as? String, "13800000000")
        XCTAssertEqual(body?["imageIds"] as? [String], ["obj-1", "obj-2"])
        XCTAssertNil(body?["vehicleId"])
        XCTAssertNil(body?["orderId"])
    }

    func testListFeedbackEncodesQueryAndClampsArguments() {
        StubURLProtocol.handler = { _ in
            .json(feedbackEnvelope(data: feedbackPageJSON(items: [feedbackListItemJSON(feedbackNo: "cfb_1")],
                                                          total: 11, page: 0, size: 50)))
        }
        let result = waitFeedbackResult { completion in
            self.service.loadList(page: -3, size: 100, completion: completion)
        }
        guard case let .success(page) = result else {
            return XCTFail("列表应成功")
        }
        XCTAssertEqual(page.items.map(\.feedbackNo), ["cfb_1"])
        XCTAssertEqual(page.total, 11)

        let request = StubURLProtocol.requests.first
        XCTAssertEqual(request?.httpMethod, "GET")
        XCTAssertEqual(request?.url?.path, "/api/mobile/crm/v1/feedback")
        let query = feedbackQueryItems(request?.url)
        XCTAssertEqual(query["page"], "0")
        XCTAssertEqual(query["size"], "50")
    }

    func testDetailFeedbackEncodesPath() {
        StubURLProtocol.handler = { _ in
            .json(feedbackEnvelope(data: feedbackDetailJSON(feedbackNo: "cfb/1 2", handleResult: nil)))
        }
        let result = waitFeedbackResult { completion in
            self.service.loadDetail(feedbackNo: " cfb/1 2 ", completion: completion)
        }
        guard case let .success(detail) = result else {
            return XCTFail("详情应成功")
        }
        XCTAssertEqual(detail.feedbackNo, "cfb/1 2")
        let request = StubURLProtocol.requests.first
        XCTAssertEqual(request?.httpMethod, "GET")
        XCTAssertTrue((request?.url?.absoluteString ?? "")
            .contains("/api/mobile/crm/v1/feedback/cfb%2F1%202"))
    }

    // MARK: - 本地拦截零请求

    func testInvalidArgumentsAreRejectedLocallyWithZeroRequests() {
        StubURLProtocol.handler = { _ in .json(feedbackEnvelope(data: nil)) }

        XCTAssertEqual(requestUploadFailure(FeedbackUploadRequestDTO(originalFilename: "  ",
                                                                      contentType: "image/jpeg", size: 10)),
                       .invalidArgument(.imageInvalid))
        XCTAssertEqual(requestUploadFailure(FeedbackUploadRequestDTO(originalFilename: String(repeating: "a", count: 256),
                                                                      contentType: "image/jpeg", size: 10)),
                       .invalidArgument(.imageInvalid))
        XCTAssertEqual(requestUploadFailure(FeedbackUploadRequestDTO(originalFilename: "a.jpg",
                                                                      contentType: "image/gif", size: 10)),
                       .invalidArgument(.imageInvalid))
        XCTAssertEqual(requestUploadFailure(FeedbackUploadRequestDTO(originalFilename: "a.jpg",
                                                                      contentType: "image/jpeg", size: 0)),
                       .invalidArgument(.imageInvalid))
        XCTAssertEqual(requestUploadFailure(FeedbackUploadRequestDTO(originalFilename: "a.jpg",
                                                                      contentType: "image/jpeg",
                                                                      size: FeedbackPolicy.maxImageBytes + 1)),
                       .invalidArgument(.imageInvalid))

        XCTAssertEqual(uploadBinaryFailure(url: "file:///tmp/a.jpg", contentType: "image/jpeg", data: Data([1])),
                       .invalidArgument(.imageInvalid))
        XCTAssertEqual(uploadBinaryFailure(url: "https://oss.example.com/a", contentType: "image/gif", data: Data([1])),
                       .invalidArgument(.imageInvalid))
        XCTAssertEqual(uploadBinaryFailure(url: "https://oss.example.com/a", contentType: "image/jpeg", data: Data()),
                       .invalidArgument(.imageInvalid))

        let completeEmpty = waitFeedbackResult { completion in
            self.service.completeImageUpload(objectId: "  ", completion: completion)
        }
        XCTAssertEqual(completeEmpty.feedbackFailure, .invalidArgument(.imageInvalid))

        let deleteEmpty = waitFeedbackResult { completion in
            self.service.deleteImage(objectId: "  ", completion: completion)
        }
        XCTAssertEqual(deleteEmpty.feedbackFailure, .invalidArgument(.imageInvalid))

        let validRequest = FeedbackCreateRequestDTO(type: .functionIssue, content: "内容")
        XCTAssertEqual(submitFailure(validRequest, key: "short"), .invalidArgument(.generic))
        XCTAssertEqual(submitFailure(FeedbackCreateRequestDTO(type: .unknown("X"), content: "内容"),
                                     key: "abcdef1234567890"), .invalidArgument(.typeInvalid))
        XCTAssertEqual(submitFailure(FeedbackCreateRequestDTO(type: .other, content: "   "),
                                     key: "abcdef1234567890"), .invalidArgument(.contentInvalid))
        XCTAssertEqual(submitFailure(FeedbackCreateRequestDTO(type: .other,
                                                              content: String(repeating: "字", count: 1001)),
                                     key: "abcdef1234567890"), .invalidArgument(.contentInvalid))
        XCTAssertEqual(submitFailure(FeedbackCreateRequestDTO(type: .other,
                                                              content: "内容",
                                                              contact: String(repeating: "1", count: 101)),
                                     key: "abcdef1234567890"), .invalidArgument(.contactInvalid))
        XCTAssertEqual(submitFailure(FeedbackCreateRequestDTO(type: .other,
                                                              content: "内容",
                                                              imageIds: ["1", "2", "3", "4", "5"]),
                                     key: "abcdef1234567890"), .invalidArgument(.imageInvalid))

        let emptyDetail = waitFeedbackResult { completion in
            self.service.loadDetail(feedbackNo: "  ", completion: completion)
        }
        XCTAssertEqual(emptyDetail.feedbackFailure, .invalidArgument(.generic))

        XCTAssertTrue(StubURLProtocol.requests.isEmpty, "本地参数非法必须零请求")
    }

    // MARK: - 服务端错误映射

    func testServerFailureMappingThroughService() {
        let cases: [(String, Int?, String?, FeedbackFailure)] = [
            ("103000", 200, "000000", .invalidArgument(.generic)),
            ("103003", 200, "000000", .unauthorized),
            ("701304", 200, "000000", .unauthorized),
            ("103013", 200, "000000", .serviceUnavailable),
            ("103023", 404, "103023", .notFound),
            ("103024", 200, "000000", .invalidArgument(.typeInvalid)),
            ("103025", 200, "000000", .invalidArgument(.contentInvalid)),
            ("103026", 200, "000000", .invalidArgument(.contactInvalid)),
            ("103027", 200, "000000", .invalidArgument(.imageInvalid)),
            ("103028", 200, "000000", .imageUnavailable),
            ("103029", 200, "000000", .stateConflict),
            ("103030", 200, "000000", .resultRequired),
            ("999999", 200, "000000", .unknown),
            ("000000", 500, "000000", .serviceUnavailable),
            ("000000", 200, "000000", .invalidResponse)
        ]

        for item in cases {
            StubURLProtocol.reset()
            let status = item.1 ?? 200
            let code = item.0
            let data: Any? = item.3 == .invalidResponse ? nil : feedbackCreateJSON()
            StubURLProtocol.handler = { _ in
                .json(feedbackEnvelope(data: data, code: code), status: status)
            }
            let result = submitResult(FeedbackCreateRequestDTO(type: .other, content: "内容"),
                                      key: "abcdef1234567890")
            XCTAssertEqual(result.feedbackFailure, item.3, "\(code) / status \(status) 映射不符")
        }

        StubURLProtocol.reset()
        StubURLProtocol.handler = { _ in
            .json(feedbackEnvelope(data: feedbackCreateJSON(), code: "000000"), status: 401)
        }
        XCTAssertEqual(submitResult(FeedbackCreateRequestDTO(type: .other, content: "内容"),
                                    key: "abcdef1234567890").feedbackFailure,
                       .unauthorized)
    }

    // MARK: - Helpers

    private func requestUploadFailure(_ request: FeedbackUploadRequestDTO) -> FeedbackFailure? {
        waitFeedbackResult { completion in
            self.service.requestImageUpload(request, completion: completion)
        }.feedbackFailure
    }

    private func uploadBinaryFailure(url: String = "https://oss.example.com/upload?sig=secret",
                                     contentType: String = "image/jpeg",
                                     data: Data = Data([0x89, 0x50, 0x4E, 0x47])) -> FeedbackFailure? {
        waitFeedbackResult { completion in
            self.service.uploadImageBinary(url: url, data: data, contentType: contentType, completion: completion)
        }.feedbackFailure
    }

    private func submitResult(_ request: FeedbackCreateRequestDTO,
                              key: String) -> Result<FeedbackCreateResultDTO, FeedbackFailure> {
        waitFeedbackResult { completion in
            self.service.submitFeedback(request, idempotencyKey: key, completion: completion)
        }
    }

    private func submitFailure(_ request: FeedbackCreateRequestDTO, key: String) -> FeedbackFailure? {
        submitResult(request, key: key).feedbackFailure
    }

    private func feedbackRequestBody(_ request: URLRequest?) -> [String: Any]? {
        guard let request = request else { return nil }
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

    private func feedbackQueryItems(_ url: URL?) -> [String: String] {
        guard let url = url,
              let components = URLComponents(url: url, resolvingAgainstBaseURL: false) else { return [:] }
        var result: [String: String] = [:]
        for item in components.queryItems ?? [] {
            result[item.name] = item.value ?? ""
        }
        return result
    }
}
