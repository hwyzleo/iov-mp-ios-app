//
//  CommunityComposeContractTests.swift
//  iovTests
//
//  Created by CR IOS-APP-DSN-CR-032 on 2026/12/11.
//

import XCTest
import Alamofire
@testable import iov

/// §40.3 / §40.9：发帖 / 编辑 / 删除 / 转发与图片上传的请求契约（路径 / 方法 / body / 错误面）。
final class CommunityComposeContractTests: XCTestCase {

    private var service: RealCommunityService!

    override func setUp() {
        super.setUp()
        AuthEnvironment.shared.sessionRepository.clearSession()
        StubURLProtocol.reset()
        TspManager.networkManagerProvider = { makeStubbedNetworkManager() }
        service = RealCommunityService()
    }

    override func tearDown() {
        TspManager.networkManagerProvider = { NetworkManager.shared }
        StubURLProtocol.reset()
        service = nil
        super.tearDown()
    }

    // MARK: - 发帖

    func testCreatePostSendsPostWithContentAndImages() {
        StubURLProtocol.handler = { _ in .json(communityEnvelope(data: communityPostDTO("post-1"))) }

        let post = waitCreatePost(content: "  正文  ", images: ["https://cdn/a.jpg"])

        XCTAssertEqual(post?.postId, "post-1")
        let request = StubURLProtocol.requests.first
        XCTAssertEqual(request?.httpMethod, "POST")
        XCTAssertEqual(request?.url?.path, "/api/mobile/comm/v1/post")
        XCTAssertEqual(requestBody(request)?["content"] as? String, "正文", "正文需去首尾空白")
        XCTAssertEqual(requestBody(request)?["images"] as? [String], ["https://cdn/a.jpg"])
        XCTAssertNotNil(request?.value(forHTTPHeaderField: "X-Client-Id"), "写操作经 tspHeaders 统一注入公共头")
    }

    func testCreatePostOmitsEmptyContentButKeepsImages() {
        StubURLProtocol.handler = { _ in .json(communityEnvelope(data: communityPostDTO("post-1"))) }

        _ = waitCreatePost(content: "   ", images: ["https://cdn/a.jpg"])

        let body = requestBody(StubURLProtocol.requests.first)
        XCTAssertNil(body?["content"], "正文为空时不得发送空串 content")
        XCTAssertEqual(body?["images"] as? [String], ["https://cdn/a.jpg"])
    }

    func testCreatePostRejectsEmptyContentAndImagesLocally() {
        StubURLProtocol.handler = { _ in .json(communityEnvelope(data: communityPostDTO("post-1"))) }

        let failure = waitCreatePostFailure(content: "   ", images: [])

        XCTAssertEqual(failure, .invalidArgument)
        XCTAssertTrue(StubURLProtocol.requests.isEmpty, "正文与图片同时为空不得发请求")
    }

    func testCreatePostRejectsTooLongContentLocally() {
        StubURLProtocol.handler = { _ in .json(communityEnvelope(data: communityPostDTO("post-1"))) }
        let tooLong = String(repeating: "字", count: CommunityComposeRules.maxContentLength + 1)

        let failure = waitCreatePostFailure(content: tooLong, images: [])

        XCTAssertEqual(failure, .invalidArgument)
        XCTAssertTrue(StubURLProtocol.requests.isEmpty, "超过 500 字不得发请求（服务端 104003 兜底）")
    }

    func testCreatePostDropsInvalidAndDuplicateImageURLs() {
        StubURLProtocol.handler = { _ in .json(communityEnvelope(data: communityPostDTO("post-1"))) }

        _ = waitCreatePost(content: "正文",
                           images: ["https://cdn/a.jpg", "ftp://cdn/b.jpg", "", "https://cdn/a.jpg", "https://cdn/c.jpg"])

        XCTAssertEqual(requestBody(StubURLProtocol.requests.first)?["images"] as? [String],
                       ["https://cdn/a.jpg", "https://cdn/c.jpg"])
    }

    // MARK: - 编辑

    func testUpdatePostUsesPutWithEncodedPostId() {
        StubURLProtocol.handler = { _ in .json(communityEnvelope(data: communityPostDTO("p/1 2"))) }

        let post = waitUpdatePost(postId: "p/1 2", content: "更新", images: [])

        XCTAssertEqual(post?.postId, "p/1 2")
        let request = StubURLProtocol.requests.first
        XCTAssertEqual(request?.httpMethod, "PUT", "编辑必须走 PUT（新增的 requestPutWithMetadata）")
        XCTAssertTrue(request?.url?.absoluteString.contains("/post/p%2F1%202") ?? false,
                      "postId 必须按路径段严格百分号编码（URL.path 会解码，故断言绝对地址）")
        XCTAssertEqual(requestBody(request)?["content"] as? String, "更新")
        XCTAssertNotNil(request?.value(forHTTPHeaderField: "X-Client-Id"), "写操作经 tspHeaders 统一注入公共头")
    }

    // MARK: - 删除

    func testDeletePostUsesDeleteWithoutBody() {
        StubURLProtocol.handler = { _ in .json(communityEnvelope(data: nil)) }

        XCTAssertTrue(waitDeletePost(postId: "post-1"))

        let request = StubURLProtocol.requests.first
        XCTAssertEqual(request?.httpMethod, "DELETE")
        XCTAssertEqual(request?.url?.path, "/api/mobile/comm/v1/post/post-1")
    }

    // MARK: - 转发

    func testRepostSendsOnlyContent() {
        StubURLProtocol.handler = { _ in .json(communityEnvelope(data: communityPostDTO("post-2"))) }

        let post = waitRepost(postId: "post-1", content: "  附言  ")

        XCTAssertEqual(post?.postId, "post-2")
        let request = StubURLProtocol.requests.first
        XCTAssertEqual(request?.httpMethod, "POST")
        XCTAssertEqual(request?.url?.path, "/api/mobile/comm/v1/post/post-1/repost")
        let body = requestBody(request)
        XCTAssertEqual(body?["content"] as? String, "附言")
        XCTAssertNil(body?["images"], "转发不传图片")
    }

    func testRepostAllowsEmptyContent() {
        StubURLProtocol.handler = { _ in .json(communityEnvelope(data: communityPostDTO("post-2"))) }

        XCTAssertNotNil(waitRepost(postId: "post-1", content: "   "))
        XCTAssertNil(requestBody(StubURLProtocol.requests.first)?["content"])
    }

    // MARK: - 图片上传申请

    func testImageUploadGenerateSendsThreeFields() {
        StubURLProtocol.handler = { _ in .json(communityEnvelope(data: self.uploadTaskJSON())) }

        let task = waitRequestImageUpload(filename: "image-1.jpg", contentType: "image/jpeg", size: 2048)

        XCTAssertEqual(task?.objectId, "obj-1")
        XCTAssertEqual(task?.uploadURL.absoluteString, "https://cos.example.com/obj-1?sig=abc")
        XCTAssertEqual(task?.httpMethod, "PUT")
        XCTAssertEqual(task?.contentType, "image/jpeg")
        XCTAssertNotNil(task?.expiresAt)

        let request = StubURLProtocol.requests.first
        XCTAssertEqual(request?.httpMethod, "POST")
        XCTAssertEqual(request?.url?.path, "/api/mobile/comm/v1/image/uploads")
        let body = requestBody(request)
        XCTAssertEqual(body?["originalFilename"] as? String, "image-1.jpg")
        XCTAssertEqual(body?["contentType"] as? String, "image/jpeg")
        XCTAssertEqual(body?["size"] as? Int64, 2048)
    }

    func testImageUploadGenerateRejectsLocalInvalidArguments() {
        StubURLProtocol.handler = { _ in .json(communityEnvelope(data: self.uploadTaskJSON())) }

        XCTAssertEqual(waitRequestImageUploadFailure(filename: "  ",
                                                     contentType: "image/jpeg",
                                                     size: 10),
                       .invalidArgument)
        XCTAssertEqual(waitRequestImageUploadFailure(filename: "a.gif",
                                                     contentType: "image/gif",
                                                     size: 10),
                       .invalidArgument)
        XCTAssertEqual(waitRequestImageUploadFailure(filename: "a.jpg",
                                                     contentType: "image/jpeg",
                                                     size: CommunityComposeRules.maxImageBytes + 1),
                       .invalidArgument)
        XCTAssertTrue(StubURLProtocol.requests.isEmpty)
    }

    func testImageUploadGenerateRejectsInvalidTicket() {
        // httpMethod 非 PUT
        StubURLProtocol.handler = { _ in .json(communityEnvelope(data: self.uploadTaskJSON(httpMethod: "POST"))) }
        XCTAssertEqual(waitRequestImageUploadFailure(filename: "a.jpg", contentType: "image/jpeg", size: 10),
                       .invalidResponse)

        // 预签名地址过期
        StubURLProtocol.reset()
        TspManager.networkManagerProvider = { makeStubbedNetworkManager() }
        StubURLProtocol.handler = { _ in
            .json(communityEnvelope(data: self.uploadTaskJSON(expiresAt: 1_000)))
        }
        XCTAssertEqual(waitRequestImageUploadFailure(filename: "a.jpg", contentType: "image/jpeg", size: 10),
                       .invalidResponse)

        // uploadUrl 非 http(s)
        StubURLProtocol.reset()
        TspManager.networkManagerProvider = { makeStubbedNetworkManager() }
        StubURLProtocol.handler = { _ in
            .json(communityEnvelope(data: self.uploadTaskJSON(uploadURL: "file:///tmp/a.jpg")))
        }
        XCTAssertEqual(waitRequestImageUploadFailure(filename: "a.jpg", contentType: "image/jpeg", size: 10),
                       .invalidResponse)
    }

    // MARK: - 直传

    func testImageBinaryPutUsesAbsoluteURLWithoutAuthorization() {
        StubURLProtocol.handler = { _ in .empty(status: 200) }
        let payload = Data(repeating: 0x11, count: 32)

        XCTAssertTrue(waitUploadBinary(payload: payload))

        let request = StubURLProtocol.requests.first
        XCTAssertEqual(request?.httpMethod, "PUT")
        XCTAssertEqual(request?.url?.absoluteString, "https://cos.example.com/upload/obj-1?sig=abc",
                       "必须使用绝对预签名地址原值，不拼接 tspUrl、不改写 query")
        XCTAssertEqual(request?.value(forHTTPHeaderField: "Content-Type"), "image/jpeg")
        XCTAssertNil(request?.value(forHTTPHeaderField: "Authorization"), "直传不得携带业务凭证头")
        XCTAssertNil(request?.value(forHTTPHeaderField: "X-Client-Id"))
        XCTAssertNil(request?.value(forHTTPHeaderField: "X-Device-Id"))
    }

    func testImageBinaryPutMapsStatusCodes() {
        XCTAssertEqual(waitUploadBinaryFailure(status: 403), .invalidResponse, "COS 拒绝不是会话失效")
        XCTAssertEqual(waitUploadBinaryFailure(status: 500), .serviceUnavailable)
        XCTAssertEqual(waitUploadBinaryFailure(status: 429), .rateLimited)
    }

    // MARK: - 完成确认

    func testImageUploadCompleteReturnsAccessURL() {
        StubURLProtocol.handler = { _ in
            .json(communityEnvelope(data: [
                "objectId": "obj-1",
                "objectKey": "comm/images/obj-1.jpg",
                "accessUrl": "https://cdn.example.com/obj-1.jpg",
                "contentType": "image/jpeg",
                "size": 2048,
                "status": "READY"
            ]))
        }

        let result = waitCompleteImageUpload(objectId: "obj-1")

        XCTAssertEqual(result?.accessURL.absoluteString, "https://cdn.example.com/obj-1.jpg")
        XCTAssertEqual(result?.size, 2048)
        let request = StubURLProtocol.requests.first
        XCTAssertEqual(request?.httpMethod, "POST")
        XCTAssertEqual(request?.url?.path, "/api/mobile/comm/v1/image/uploads/obj-1/complete")
    }

    func testImageUploadCompleteRejectsMissingAccessURL() {
        StubURLProtocol.handler = { _ in .json(communityEnvelope(data: ["objectId": "obj-1"])) }

        XCTAssertEqual(waitCompleteImageUploadFailure(objectId: "obj-1"), .invalidResponse)
    }

    // MARK: - 业务码与包络

    func testBusinessCodesMapToCommunityFailure() {
        StubURLProtocol.handler = { _ in .json(communityEnvelope(data: nil, code: "104004")) }
        XCTAssertEqual(waitCreatePostFailure(content: "正文", images: []), .invalidArgument, "104004 内容不能为空")

        StubURLProtocol.reset()
        TspManager.networkManagerProvider = { makeStubbedNetworkManager() }
        StubURLProtocol.handler = { _ in .json(communityEnvelope(data: nil, code: "104000")) }
        XCTAssertEqual(waitDeletePostFailure(postId: "post-1"), .notFound, "104000 帖子不存在或不可见")

        StubURLProtocol.reset()
        TspManager.networkManagerProvider = { makeStubbedNetworkManager() }
        StubURLProtocol.handler = { _ in .json(communityEnvelope(data: nil, code: "104002")) }
        XCTAssertEqual(waitDeletePostFailure(postId: "post-1"), .forbidden, "104002 非作者无权限")

        StubURLProtocol.reset()
        TspManager.networkManagerProvider = { makeStubbedNetworkManager() }
        StubURLProtocol.handler = { _ in .json(communityEnvelope(data: nil, code: "104003")) }
        XCTAssertEqual(waitCreatePostFailure(content: "正文", images: []), .invalidArgument, "104003 内容超长")
    }

    func testHTTP401MapsToUnauthorized() {
        StubURLProtocol.handler = { _ in .json(communityEnvelope(data: nil, code: "104012"), status: 401) }

        XCTAssertEqual(waitCreatePostFailure(content: "正文", images: []), .unauthorized)
    }

    func testSuccessWithoutDataIsInvalidResponse() {
        StubURLProtocol.handler = { _ in .json(communityEnvelope(data: nil)) }

        XCTAssertEqual(waitCreatePostFailure(content: "正文", images: []), .invalidResponse)
    }

    // MARK: - Helpers

    private func uploadTaskJSON(objectId: String = "obj-1",
                                uploadURL: String = "https://cos.example.com/obj-1?sig=abc",
                                httpMethod: String = "PUT",
                                contentType: String = "image/jpeg",
                                expiresAt: Int64 = 4_102_444_800_000) -> [String: Any] {
        return [
            "objectId": objectId,
            "objectKey": "comm/images/obj-1.jpg",
            "uploadUrl": uploadURL,
            "httpMethod": httpMethod,
            "contentType": contentType,
            "expiresAt": expiresAt
        ]
    }

    private func requestBody(_ request: URLRequest?) -> [String: Any]? {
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

    private func waitCreatePost(content: String, images: [String]) -> ExplorePostItemViewState? {
        let expectation = expectation(description: "create post")
        var output: ExplorePostItemViewState?
        service.createPost(content: content, images: images) { result in
            if case let .success(value) = result { output = value }
            expectation.fulfill()
        }
        wait(for: [expectation], timeout: 3)
        return output
    }

    private func waitCreatePostFailure(content: String, images: [String]) -> CommunityFailure? {
        let expectation = expectation(description: "create post failure")
        var output: CommunityFailure?
        service.createPost(content: content, images: images) { result in
            if case let .failure(failure) = result { output = failure }
            expectation.fulfill()
        }
        wait(for: [expectation], timeout: 3)
        return output
    }

    private func waitUpdatePost(postId: String, content: String?, images: [String]) -> ExplorePostItemViewState? {
        let expectation = expectation(description: "update post")
        var output: ExplorePostItemViewState?
        service.updatePost(postId: postId, content: content, images: images) { result in
            if case let .success(value) = result { output = value }
            expectation.fulfill()
        }
        wait(for: [expectation], timeout: 3)
        return output
    }

    private func waitDeletePost(postId: String) -> Bool {
        let expectation = expectation(description: "delete post")
        var success = false
        service.deletePost(postId: postId) { result in
            if case .success = result { success = true }
            expectation.fulfill()
        }
        wait(for: [expectation], timeout: 3)
        return success
    }

    private func waitDeletePostFailure(postId: String) -> CommunityFailure? {
        let expectation = expectation(description: "delete post failure")
        var output: CommunityFailure?
        service.deletePost(postId: postId) { result in
            if case let .failure(failure) = result { output = failure }
            expectation.fulfill()
        }
        wait(for: [expectation], timeout: 3)
        return output
    }

    private func waitRepost(postId: String, content: String?) -> ExplorePostItemViewState? {
        let expectation = expectation(description: "repost")
        var output: ExplorePostItemViewState?
        service.repostPost(postId: postId, content: content) { result in
            if case let .success(value) = result { output = value }
            expectation.fulfill()
        }
        wait(for: [expectation], timeout: 3)
        return output
    }

    private func waitRequestImageUpload(filename: String,
                                        contentType: String,
                                        size: Int64) -> CommunityImageUploadTaskViewState? {
        let expectation = expectation(description: "image upload request")
        var output: CommunityImageUploadTaskViewState?
        service.requestImageUpload(filename: filename, contentType: contentType, size: size) { result in
            if case let .success(value) = result { output = value }
            expectation.fulfill()
        }
        wait(for: [expectation], timeout: 3)
        return output
    }

    private func waitRequestImageUploadFailure(filename: String,
                                               contentType: String,
                                               size: Int64) -> CommunityFailure? {
        let expectation = expectation(description: "image upload request failure")
        var output: CommunityFailure?
        service.requestImageUpload(filename: filename, contentType: contentType, size: size) { result in
            if case let .failure(failure) = result { output = failure }
            expectation.fulfill()
        }
        wait(for: [expectation], timeout: 3)
        return output
    }

    private func waitUploadBinary(payload: Data) -> Bool {
        let expectation = expectation(description: "image binary put")
        var success = false
        service.uploadImageBinary(task: communityImageUploadTask(), data: payload) { result in
            if case .success = result { success = true }
            expectation.fulfill()
        }
        wait(for: [expectation], timeout: 3)
        return success
    }

    private func waitUploadBinaryFailure(status: Int) -> CommunityFailure? {
        StubURLProtocol.reset()
        TspManager.networkManagerProvider = { makeStubbedNetworkManager() }
        StubURLProtocol.handler = { _ in .empty(status: status) }
        let expectation = expectation(description: "image binary put failure")
        var output: CommunityFailure?
        service.uploadImageBinary(task: communityImageUploadTask(),
                                  data: Data(repeating: 0x11, count: 8)) { result in
            if case let .failure(failure) = result { output = failure }
            expectation.fulfill()
        }
        wait(for: [expectation], timeout: 3)
        return output
    }

    private func waitCompleteImageUpload(objectId: String) -> CommunityImageUploadResultViewState? {
        let expectation = expectation(description: "complete image upload")
        var output: CommunityImageUploadResultViewState?
        service.completeImageUpload(objectId: objectId) { result in
            if case let .success(value) = result { output = value }
            expectation.fulfill()
        }
        wait(for: [expectation], timeout: 3)
        return output
    }

    private func waitCompleteImageUploadFailure(objectId: String) -> CommunityFailure? {
        let expectation = expectation(description: "complete image upload failure")
        var output: CommunityFailure?
        service.completeImageUpload(objectId: objectId) { result in
            if case let .failure(failure) = result { output = failure }
            expectation.fulfill()
        }
        wait(for: [expectation], timeout: 3)
        return output
    }
}
