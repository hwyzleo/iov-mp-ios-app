//
//  CommunityComposeFlowIntegrationTests.swift
//  iovTests
//
//  Created by CR IOS-APP-DSN-CR-032 on 2026/12/11.
//

import XCTest
@testable import iov

/// §40.9：`StubURLProtocol → RealCommunityService → 发帖 / 编辑 / 转发 MVI` 全链路（含图片三步上传）。
///
/// 本文件走真实网络栈（Alamofire + 替身协议），回调落在主线程异步，因此断言前统一用
/// `waitUntil` 等到模型状态收敛，禁止同步断言（否则会读到大片中间态）。
final class CommunityComposeFlowIntegrationTests: XCTestCase {

    override func setUp() {
        super.setUp()
        AuthEnvironment.shared.sessionRepository.clearSession()
        StubURLProtocol.reset()
    }

    override func tearDown() {
        StubURLProtocol.reset()
        super.tearDown()
    }

    func testCreatePostWithImageRunsUploadChainThenCreate() {
        StubURLProtocol.handler = { request in
            let path = request.url?.path ?? ""
            if path == "/api/mobile/comm/v1/image/uploads" {
                return .json(communityEnvelope(data: [
                    "objectId": "obj-1",
                    "objectKey": "comm/images/obj-1.jpg",
                    "uploadUrl": "https://cos.example.com/upload/obj-1?sig=abc",
                    "httpMethod": "PUT",
                    "contentType": "image/jpeg",
                    "expiresAt": 4_102_444_800_000
                ]))
            }
            if request.httpMethod == "PUT", request.url?.host == "cos.example.com" {
                return .empty(status: 200)
            }
            if path == "/api/mobile/comm/v1/image/uploads/obj-1/complete" {
                return .json(communityEnvelope(data: [
                    "objectId": "obj-1",
                    "objectKey": "comm/images/obj-1.jpg",
                    "accessUrl": "https://cdn.example.com/obj-1.jpg",
                    "contentType": "image/jpeg",
                    "size": 2048,
                    "status": "READY"
                ]))
            }
            if path == "/api/mobile/comm/v1/post" {
                return .json(communityEnvelope(data: communityPostDTO("post-9")))
            }
            return .json(communityEnvelope(data: nil, code: "104000"))
        }

        let model = CommunityComposeModel(mode: .create)
        let intent = CommunityComposeIntent(model: model, mode: .create, service: RealCommunityService(api: makeStubbedDependencies().communityAPI))

        intent.addImages([CommunityComposeImagePayload(data: communityImageData(),
                                                       filename: "image-1.png",
                                                       contentType: "image/png")])

        waitUntil("图片上传完成") {
            model.images.first?.accessURL?.absoluteString == "https://cdn.example.com/obj-1.jpg"
        }
        XCTAssertEqual(model.images.first?.accessURL?.absoluteString, "https://cdn.example.com/obj-1.jpg")

        intent.updateText("带图正文")
        intent.submit()

        waitUntil("发帖成功") { model.toast == .submittedPending }
        XCTAssertEqual(model.toast, .submittedPending)

        let paths = composeRequests().map { "\($0.httpMethod ?? "-") \($0.url?.path ?? "-")" }
        XCTAssertEqual(paths.count, 4)
        XCTAssertEqual(paths[0], "POST /api/mobile/comm/v1/image/uploads")
        XCTAssertTrue(paths[1].hasPrefix("PUT "), "第二步必须是预签名直传")
        XCTAssertEqual(paths[2], "POST /api/mobile/comm/v1/image/uploads/obj-1/complete")
        XCTAssertEqual(paths[3], "POST /api/mobile/comm/v1/post")

        // 直传请求使用绝对地址原值、不带业务凭证头
        let putRequest = composeRequests().first { $0.httpMethod == "PUT" }
        XCTAssertEqual(putRequest?.url?.absoluteString, "https://cos.example.com/upload/obj-1?sig=abc")
        XCTAssertNil(putRequest?.value(forHTTPHeaderField: "Authorization"))
        XCTAssertNil(putRequest?.value(forHTTPHeaderField: "X-Client-Id"))
    }

    func testEditFlowLoadsDetailThenUpdates() {
        StubURLProtocol.handler = { request in
            let path = request.url?.path ?? ""
            if request.httpMethod == "GET", path == "/api/mobile/comm/v1/post/post-1" {
                return .json(communityEnvelope(data: [
                    "post": communityPostDTO("post-1",
                                             content: "原正文",
                                             images: ["https://cdn/a.jpg"]),
                    "comments": communityPage([], total: 0, page: 0, size: 20)
                ]))
            }
            if request.httpMethod == "PUT", path == "/api/mobile/comm/v1/post/post-1" {
                return .json(communityEnvelope(data: communityPostDTO("post-1", content: "更新正文")))
            }
            return .json(communityEnvelope(data: nil, code: "104000"))
        }

        let model = CommunityComposeModel(mode: .edit(postId: "post-1"))
        let intent = CommunityComposeIntent(model: model, mode: .edit(postId: "post-1"), service: RealCommunityService(api: makeStubbedDependencies().communityAPI))

        intent.viewOnAppear()
        waitUntil("预填完成") { model.text == "原正文" }
        XCTAssertEqual(model.images.first?.accessURL?.absoluteString, "https://cdn/a.jpg")

        intent.updateText("更新正文")
        intent.submit()
        waitUntil("更新成功") { model.toast == .updatedPending }

        XCTAssertEqual(model.toast, .updatedPending)
        XCTAssertEqual(composeRequests().map { $0.httpMethod }, ["GET", "PUT"])
    }

    func testRepostFlowLoadsDetailThenReposts() {
        StubURLProtocol.handler = { request in
            let path = request.url?.path ?? ""
            if request.httpMethod == "GET", path == "/api/mobile/comm/v1/post/post-1" {
                return .json(communityEnvelope(data: [
                    "post": communityPostDTO("post-1"),
                    "comments": communityPage([], total: 0, page: 0, size: 20)
                ]))
            }
            if request.httpMethod == "POST", path == "/api/mobile/comm/v1/post/post-1/repost" {
                return .json(communityEnvelope(data: communityPostDTO("post-2")))
            }
            return .json(communityEnvelope(data: nil, code: "104000"))
        }

        let model = CommunityComposeModel(mode: .repost(postId: "post-1"))
        let intent = CommunityComposeIntent(model: model, mode: .repost(postId: "post-1"), service: RealCommunityService(api: makeStubbedDependencies().communityAPI))

        intent.viewOnAppear()
        waitUntil("原帖加载") { model.originalPost != nil }
        XCTAssertEqual(model.originalPost?.postId, "post-1")

        intent.submit()
        waitUntil("转发成功") { model.toast == .submittedPending }

        let paths = composeRequests().map { "\($0.httpMethod ?? "-") \($0.url?.path ?? "-")" }
        XCTAssertEqual(paths, ["GET /api/mobile/comm/v1/post/post-1",
                               "POST /api/mobile/comm/v1/post/post-1/repost"])
    }

    func testDeletePostFlowFromDetail() {
        StubURLProtocol.handler = { request in
            let path = request.url?.path ?? ""
            if request.httpMethod == "GET", path == "/api/mobile/comm/v1/post/post-1" {
                return .json(communityEnvelope(data: [
                    "post": communityPostDTO("post-1"),
                    "comments": communityPage([], total: 0, page: 0, size: 20)
                ]))
            }
            if request.httpMethod == "DELETE", path == "/api/mobile/comm/v1/post/post-1" {
                return .json(communityEnvelope(data: nil))
            }
            return .json(communityEnvelope(data: nil, code: "104000"))
        }

        let model = CommunityPostModel()
        let intent = CommunityPostIntent(model: model, postId: "post-1", service: RealCommunityService(api: makeStubbedDependencies().communityAPI))
        intent.viewOnAppear()
        waitUntil("详情加载") { model.detail != nil }

        intent.deletePost()
        waitUntil("删除完成") { model.didDeletePost }

        XCTAssertTrue(model.didDeletePost)
        XCTAssertEqual(composeRequests().map { "\($0.httpMethod ?? "-") \($0.url?.path ?? "-")" },
                       ["GET /api/mobile/comm/v1/post/post-1", "DELETE /api/mobile/comm/v1/post/post-1"])
    }

    func testUploadFailureSurfacesAsImageFailure() {
        StubURLProtocol.handler = { _ in
            .json(communityEnvelope(data: nil, code: "104017"))
        }

        let model = CommunityComposeModel(mode: .create)
        let intent = CommunityComposeIntent(model: model, mode: .create, service: RealCommunityService(api: makeStubbedDependencies().communityAPI))

        intent.addImages([CommunityComposeImagePayload(data: communityImageData(),
                                                       filename: "image-1.png",
                                                       contentType: "image/png")])

        waitUntil("上传失败落态") {
            if case .failed = model.images.first?.state { return true }
            return false
        }

        XCTAssertEqual(model.images.first?.state, .failed(.serviceUnavailable))
        let recorded = composeRequests().map { "\($0.httpMethod ?? "-") \($0.url?.absoluteString ?? "-")" }
        XCTAssertEqual(recorded.count, 1, "申请失败不得继续直传，实际：\(recorded)")
    }

    // MARK: - Helpers

    /// 只取本 CR 相关的请求：宿主 App 自身页面（如探索页 pages/current）可能并发发出请求，
    /// 断言必须按路径过滤，否则会被宿主流量污染。
    private func composeRequests() -> [URLRequest] {
        return StubURLProtocol.requests.filter { request in
            let path = request.url?.path ?? ""
            if request.url?.host == "cos.example.com" { return true }
            return path.hasPrefix("/api/mobile/comm/v1")
        }
    }

    /// 轮询等待模型状态收敛（真实网络栈回调异步，最长 `timeout` 秒）
    private func waitUntil(_ description: String,
                           timeout: TimeInterval = 5,
                           condition: @escaping () -> Bool) {
        let exp = expectation(description: description)
        let deadline = Date().addingTimeInterval(timeout)

        func poll() {
            if condition() || Date() > deadline {
                exp.fulfill()
                return
            }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.02, execute: poll)
        }
        poll()
        wait(for: [exp], timeout: timeout + 2)
    }
}
