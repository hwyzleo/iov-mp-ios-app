//
//  CommunityTopicFlowIntegrationTests.swift
//  iovTests
//
//  Created by CR IOS-APP-DSN-CR-040 on 2026/12/23.
//

import XCTest
@testable import iov

/// §48.7：`StubURLProtocol → RealCommunityService → Compose MVI` 话题选择全链路。
final class CommunityTopicFlowIntegrationTests: XCTestCase {

    override func setUp() {
        super.setUp()
        AuthEnvironment.shared.sessionRepository.clearSession()
        StubURLProtocol.reset()
    }

    override func tearDown() {
        StubURLProtocol.reset()
        super.tearDown()
    }

    func testBrowseTopicsAndInsertIntoSubmittedPost() {
        StubURLProtocol.handler = { request in
            let path = request.url?.path ?? ""
            if request.httpMethod == "GET", path == "/api/mobile/comm/v1/topic" {
                let query = self.queryItems(request)
                if query["page"] == "1" {
                    return .json(communityEnvelope(data: communityTopicPageJSON([
                        communityTopicJSON("t-3", name: "自驾", postCount: 5, top: false)
                    ], total: 25, page: 1, size: 20)))
                }
                return .json(communityEnvelope(data: communityTopicPageJSON([
                    communityTopicJSON("t-1", name: "汽车", postCount: 12, top: true),
                    communityTopicJSON("t-2", name: "新能源", postCount: "3", top: false)
                ], total: 25, page: 0, size: 20)))
            }
            if request.httpMethod == "POST", path == "/api/mobile/comm/v1/post" {
                return .json(communityEnvelope(data: communityPostDTO("post-1", content: "今天#汽车#聊聊")))
            }
            return .json(communityEnvelope(data: nil, code: "104000"))
        }

        let model = CommunityComposeModel(mode: .create)
        let service = RealCommunityService(api: makeStubbedDependencies().communityAPI)
        let intent = CommunityComposeIntent(model: model, mode: .create, service: service)

        intent.onOpenTopicPicker()
        waitUntil("话题首屏加载") { model.topicsState == .content }
        XCTAssertEqual(model.topics.map { $0.topicId }, ["t-1", "t-2"])
        XCTAssertTrue(model.topicsHasMore)

        intent.onLoadMoreTopics()
        waitUntil("话题分页追加") { model.topics.count == 3 }
        XCTAssertEqual(model.topics.last?.topicId, "t-3")
        XCTAssertFalse(model.topicsHasMore)

        intent.updateText("今天聊聊")
        intent.onUpdateCursorOffset(2)
        intent.onSelectTopic(model.topics[0])
        XCTAssertEqual(model.text, "今天#汽车#聊聊")
        XCTAssertFalse(model.showsTopicPicker)

        intent.submit()
        waitUntil("发帖成功") { model.toast == .submittedPending }

        let postRequests = StubURLProtocol.requests.filter {
            $0.httpMethod == "POST" && $0.url?.path == "/api/mobile/comm/v1/post"
        }
        XCTAssertEqual(postRequests.count, 1)
        let body = requestBody(postRequests.first)
        XCTAssertEqual(body?["content"] as? String, "今天#汽车#聊聊", "正文话题随 content 一并提交")
        XCTAssertEqual(body?["images"] as? [String], [])
    }

    func testTopicsFailureIsRetryableWithoutBlockingCompose() {
        var failFirst = true
        StubURLProtocol.handler = { request in
            let path = request.url?.path ?? ""
            if request.httpMethod == "GET", path == "/api/mobile/comm/v1/topic" {
                if failFirst {
                    failFirst = false
                    return .json(communityEnvelope(data: nil, code: "104011"))
                }
                return .json(communityEnvelope(data: communityTopicPageJSON([
                    communityTopicJSON("t-1", name: "汽车", postCount: 1, top: false)
                ], total: 1, page: 0, size: 20)))
            }
            return .json(communityEnvelope(data: nil, code: "104000"))
        }

        let model = CommunityComposeModel(mode: .create)
        let intent = CommunityComposeIntent(model: model,
                                            mode: .create,
                                            service: RealCommunityService(api: makeStubbedDependencies().communityAPI))

        intent.onOpenTopicPicker()
        waitUntil("首屏失败") { model.topicsState == .error(.invalidArgument) }
        XCTAssertTrue(model.showsTopicPicker)

        intent.onRetryTopics()
        waitUntil("重试成功") { model.topicsState == .content }
        XCTAssertEqual(model.topics.map { $0.topicId }, ["t-1"])
    }

    func testEditFlowMarksExistingTopicAddedAndInsertsNewOne() {
        StubURLProtocol.handler = { request in
            let path = request.url?.path ?? ""
            if request.httpMethod == "GET", path == "/api/mobile/comm/v1/post/post-1" {
                return .json(communityEnvelope(data: [
                    "post": communityPostDTO("post-1", content: "原文#已有#"),
                    "comments": communityPage([], total: 0, page: 0, size: 20)
                ]))
            }
            if request.httpMethod == "GET", path == "/api/mobile/comm/v1/topic" {
                return .json(communityEnvelope(data: communityTopicPageJSON([
                    communityTopicJSON("t-1", name: "已有", postCount: 2, top: true),
                    communityTopicJSON("t-2", name: "新话题", postCount: 0, top: false)
                ], total: 2, page: 0, size: 20)))
            }
            if request.httpMethod == "PUT", path == "/api/mobile/comm/v1/post/post-1" {
                return .json(communityEnvelope(data: communityPostDTO("post-1", content: "#新话题#原文#已有#")))
            }
            return .json(communityEnvelope(data: nil, code: "104000"))
        }

        let model = CommunityComposeModel(mode: .edit(postId: "post-1"))
        let intent = CommunityComposeIntent(model: model,
                                            mode: .edit(postId: "post-1"),
                                            service: RealCommunityService(api: makeStubbedDependencies().communityAPI))

        intent.viewOnAppear()
        waitUntil("预填完成") { model.text == "原文#已有#" }

        intent.onOpenTopicPicker()
        waitUntil("话题加载") { model.topicsState == .content }
        XCTAssertTrue(model.isTopicAdded("已有"), "编辑预填正文中的 #已有# 标记为已添加")
        XCTAssertFalse(model.isTopicAdded("新话题"))

        intent.onUpdateCursorOffset(0)
        intent.onSelectTopic(model.topics[1])
        XCTAssertEqual(model.text, "#新话题#原文#已有#")

        intent.submit()
        waitUntil("编辑成功") { model.toast == .updatedPending }

        let putRequest = StubURLProtocol.requests.first {
            $0.httpMethod == "PUT" && $0.url?.path == "/api/mobile/comm/v1/post/post-1"
        }
        XCTAssertEqual(requestBody(putRequest)?["content"] as? String, "#新话题#原文#已有#")
    }

    // MARK: - Helpers

    private func queryItems(_ request: URLRequest) -> [String: String] {
        guard let url = request.url,
              let components = URLComponents(url: url, resolvingAgainstBaseURL: false),
              let items = components.queryItems else { return [:] }
        var result: [String: String] = [:]
        for item in items {
            result[item.name] = item.value ?? ""
        }
        return result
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
        wait(for: [exp], timeout: timeout + 1)
    }
}
