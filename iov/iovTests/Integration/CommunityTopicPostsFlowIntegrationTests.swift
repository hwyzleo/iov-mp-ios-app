//
//  CommunityTopicPostsFlowIntegrationTests.swift
//  iovTests
//
//  Created by CR IOS-APP-DSN-CR-041 on 2026/12/24.
//

import XCTest
@testable import iov

/// §49.7：`StubURLProtocol → RealCommunityService → CommunityTopic MVI` 话题帖子列表全链路。
final class CommunityTopicPostsFlowIntegrationTests: XCTestCase {

    override func setUp() {
        super.setUp()
        AuthEnvironment.shared.sessionRepository.clearSession()
        StubURLProtocol.reset()
        AppRouter.shared.popToRoot()
    }

    override func tearDown() {
        StubURLProtocol.reset()
        AppRouter.shared.popToRoot()
        super.tearDown()
    }

    func testBrowseTopicPostsPagesAndOpenPostDetail() {
        StubURLProtocol.handler = { request in
            let path = request.url?.path ?? ""
            if request.httpMethod == "GET", path == "/api/mobile/comm/v1/topic/t-1/posts" {
                let query = self.queryItems(request)
                if query["page"] == "1" {
                    return .json(communityEnvelope(data: communityPage([
                        communityPostDTO("p-2"),
                        communityPostDTO("p-3")
                    ], total: 21, page: 1, size: 20)))
                }
                return .json(communityEnvelope(data: communityPage([
                    communityPostWithTopicRefs("p-1", topics: ["汽车"],
                                               topicRefs: [["topicId": "t-1", "name": "汽车"]]),
                    communityPostDTO("p-2")
                ], total: 21, page: 0, size: 20)))
            }
            return .json(communityEnvelope(data: nil, code: "104000"))
        }

        let model = CommunityTopicModel()
        let service = RealCommunityService(api: makeStubbedDependencies().communityAPI)
        let intent = CommunityTopicIntent(model: model, topicId: "t-1", service: service)

        intent.viewOnAppear()
        waitUntil("首屏话题帖子") { model.contentState == .content }
        XCTAssertEqual(model.posts?.items.map(\.id), ["p-1", "p-2"])
        XCTAssertEqual(model.posts?.items.first?.topicRefs.map(\.topicId), ["t-1"])
        XCTAssertTrue(model.posts?.hasMore ?? false)

        intent.loadMorePosts()
        waitUntil("加载更多") { model.posts?.items.count == 3 }
        XCTAssertEqual(model.posts?.items.map(\.id), ["p-1", "p-2", "p-3"], "跨页按 postId 去重")
        XCTAssertFalse(model.posts?.hasMore ?? true)

        intent.onTapPost(postId: "p-1")
        XCTAssertEqual(AppRouter.shared.routeStack, [.community(.communityPost(postId: "p-1"))])

        let topicRequests = StubURLProtocol.requests.filter {
            $0.url?.path == "/api/mobile/comm/v1/topic/t-1/posts"
        }
        XCTAssertEqual(topicRequests.count, 2)
        XCTAssertEqual(self.queryItems(topicRequests[0])["page"], "0")
        XCTAssertEqual(self.queryItems(topicRequests[1])["page"], "1")
        XCTAssertEqual(self.queryItems(topicRequests[0])["size"], "20")
    }

    func testFirstScreenFailureIsRetryable() {
        var failFirst = true
        StubURLProtocol.handler = { request in
            let path = request.url?.path ?? ""
            if request.httpMethod == "GET", path == "/api/mobile/comm/v1/topic/t-1/posts" {
                if failFirst {
                    failFirst = false
                    return .json(communityEnvelope(data: nil, code: "104011"))
                }
                return .json(communityEnvelope(data: communityPage([
                    communityPostDTO("p-1")
                ], total: 1, page: 0, size: 20)))
            }
            return .json(communityEnvelope(data: nil, code: "104000"))
        }

        let model = CommunityTopicModel()
        let intent = CommunityTopicIntent(model: model,
                                          topicId: "t-1",
                                          service: RealCommunityService(api: makeStubbedDependencies().communityAPI))

        intent.viewOnAppear()
        waitUntil("首屏失败") { model.contentState == .error(.invalidArgument) }

        intent.retry()
        waitUntil("重试成功") { model.contentState == .content }
        XCTAssertEqual(model.posts?.items.map(\.id), ["p-1"])
    }

    func testEmptyTopicPostsShowsEmptyContent() {
        StubURLProtocol.handler = { request in
            let path = request.url?.path ?? ""
            if request.httpMethod == "GET", path == "/api/mobile/comm/v1/topic/t-empty/posts" {
                return .json(communityEnvelope(data: communityPage([], total: 0, page: 0, size: 20)))
            }
            return .json(communityEnvelope(data: nil, code: "104000"))
        }

        let model = CommunityTopicModel()
        let intent = CommunityTopicIntent(model: model,
                                          topicId: "t-empty",
                                          service: RealCommunityService(api: makeStubbedDependencies().communityAPI))

        intent.viewOnAppear()
        waitUntil("空列表") { model.contentState == .content }
        XCTAssertEqual(model.posts?.items.count, 0)
        XCTAssertFalse(model.posts?.hasMore ?? true)
    }

    func testTopicIdWithSlashIsEncodedInRequestPath() {
        StubURLProtocol.handler = { _ in
            .json(communityEnvelope(data: communityPage([
                communityPostDTO("p-1")
            ], total: 1, page: 0, size: 20)))
        }

        let model = CommunityTopicModel()
        let intent = CommunityTopicIntent(model: model,
                                          topicId: "t/1 2",
                                          service: RealCommunityService(api: makeStubbedDependencies().communityAPI))

        intent.viewOnAppear()
        waitUntil("编码路径请求成功") { model.contentState == .content }

        let request = StubURLProtocol.requests.first
        XCTAssertEqual(URLComponents(url: request!.url!, resolvingAgainstBaseURL: false)?.percentEncodedPath,
                       "/api/mobile/comm/v1/topic/t%2F1%202/posts")
    }

    // MARK: - Helpers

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

    private func queryItems(_ request: URLRequest?) -> [String: String] {
        guard let url = request?.url,
              let components = URLComponents(url: url, resolvingAgainstBaseURL: false),
              let items = components.queryItems else { return [:] }
        var result: [String: String] = [:]
        for item in items {
            result[item.name] = item.value ?? ""
        }
        return result
    }
}
