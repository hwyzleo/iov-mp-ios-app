//
//  MyPostsFlowIntegrationTests.swift
//  iovTests
//
//  Created by CR IOS-APP-DSN-CR-033 on 2026/12/11.
//

import XCTest
import Alamofire
import Combine
@testable import iov

/// CR-033：用户帖子列表端到端（真实服务 + 真实 Intent + 打桩网络）。
final class MyPostsFlowIntegrationTests: XCTestCase {

    private var model: MyPostsModel!
    private var service: RealCommunityService!
    private var intent: MyPostsIntent!
    private var sessionExpiryCount = 0
    private var routes: [MyPostsRouter.ScreenType] = []
    private var routeCancellable: AnyCancellable?

    override func setUp() {
        super.setUp()
        AuthEnvironment.shared.sessionRepository.clearSession()
        StubURLProtocol.reset()
        TspManager.networkManagerProvider = { makeStubbedNetworkManager() }

        model = MyPostsModel()
        service = RealCommunityService()
        sessionExpiryCount = 0
        intent = MyPostsIntent(model: model,
                               service: service,
                               userIdProvider: { "u/1" },
                               sessionExpiryHandler: { [unowned self] in self.sessionExpiryCount += 1 })
        routes = []
        routeCancellable = model.routerSubject.screen.sink { [weak self] screen in
            self?.routes.append(screen)
        }
    }

    override func tearDown() {
        routeCancellable?.cancel()
        routeCancellable = nil
        intent = nil
        service = nil
        model = nil
        TspManager.networkManagerProvider = { NetworkManager.shared }
        StubURLProtocol.reset()
        super.tearDown()
    }

    func testFirstPageThenPaginationUsesServerPaging() {
        StubURLProtocol.handler = { request in
            switch self.page(of: request) {
            case 0:
                return .json(communityEnvelope(data: [
                    "items": [self.postJSON("p1"), self.postJSON("p2")],
                    "total": 3,
                    "page": 0,
                    "size": 2
                ]))
            case 1:
                return .json(communityEnvelope(data: [
                    "items": [self.postJSON("p3")],
                    "total": 3,
                    "page": 1,
                    "size": 2
                ]))
            default:
                return .json(communityEnvelope(data: ["items": [], "total": 3, "page": 2, "size": 2]))
            }
        }

        intent.viewOnAppear()

        XCTAssertTrue(waitUntil { self.model.items.count == 2 }, "首屏两页应到达")
        XCTAssertEqual(model.contentState, .content)
        XCTAssertEqual(model.items.map(\.postId), ["p1", "p2"])
        XCTAssertTrue(model.hasMore, "(0 + 1) * 2 < 3")

        intent.onLoadMore()

        XCTAssertTrue(waitUntil { self.model.items.count == 3 }, "第二页应追加")
        XCTAssertEqual(model.items.map(\.postId), ["p1", "p2", "p3"])
        XCTAssertFalse(model.hasMore, "(1 + 1) * 2 < 3 不成立")
        XCTAssertEqual(StubURLProtocol.requests.count, 2)

        let first = StubURLProtocol.requests[0]
        XCTAssertEqual(URLComponents(url: first.url!, resolvingAgainstBaseURL: false)?.percentEncodedPath,
                       "/api/mobile/comm/v1/user/u%2F1/posts")
        XCTAssertEqual(StubURLProtocol.requests.map { self.page(of: $0) }, [0, 1])
    }

    func testOverlappingPagesAreDeduplicated() {
        StubURLProtocol.handler = { request in
            switch self.page(of: request) {
            case 0:
                return .json(communityEnvelope(data: [
                    "items": [self.postJSON("p1"), self.postJSON("p2")],
                    "total": 4,
                    "page": 0,
                    "size": 2
                ]))
            default:
                return .json(communityEnvelope(data: [
                    "items": [self.postJSON("p2"), self.postJSON("p3")],
                    "total": 4,
                    "page": 1,
                    "size": 2
                ]))
            }
        }

        intent.viewOnAppear()
        XCTAssertTrue(waitUntil { self.model.items.count == 2 })

        intent.onLoadMore()
        XCTAssertTrue(waitUntil { self.model.items.count == 3 })

        XCTAssertEqual(model.items.map(\.postId), ["p1", "p2", "p3"])
        XCTAssertFalse(model.hasMore)
    }

    func testEmptyUserPostsShowsEmptyContent() {
        StubURLProtocol.handler = { _ in
            .json(communityEnvelope(data: ["items": [], "total": 0, "page": 0, "size": 20]))
        }

        intent.viewOnAppear()

        XCTAssertTrue(waitUntil { self.model.contentState == .content })
        XCTAssertTrue(model.items.isEmpty)
        XCTAssertFalse(model.hasMore)
        XCTAssertEqual(StubURLProtocol.requests.count, 1)
    }

    func testUnauthorizedFlowTriggersSessionExpiry() {
        StubURLProtocol.handler = { _ in
            .json(communityEnvelope(data: nil, code: "701304"), status: 401)
        }

        intent.viewOnAppear()

        XCTAssertTrue(waitUntil { self.model.contentState == .error(.unauthorized) })
        XCTAssertEqual(sessionExpiryCount, 1)
        XCTAssertEqual(StubURLProtocol.requests.count, 1)
    }

    func testTapPostOpensCommunityPostDetail() {
        StubURLProtocol.handler = { _ in
            .json(communityEnvelope(data: [
                "items": [self.postJSON("p1")],
                "total": 1,
                "page": 0,
                "size": 20
            ]))
        }

        intent.viewOnAppear()
        XCTAssertTrue(waitUntil { self.model.items.count == 1 })

        guard let postId = model.items.first?.postId else {
            XCTFail("首屏应加载到帖子")
            return
        }
        intent.onTapPost(postId)

        guard case let .communityPost(routedPostId)? = routes.first else {
            XCTFail("应进入社区帖子详情：\(routes)")
            return
        }
        XCTAssertEqual(routedPostId, "p1")
    }

    // MARK: - Helpers

    private func waitUntil(timeout: TimeInterval = 3, _ condition: () -> Bool) -> Bool {
        let deadline = Date().addingTimeInterval(timeout)
        while Date() < deadline {
            if condition() { return true }
            RunLoop.current.run(until: Date().addingTimeInterval(0.02))
        }
        return condition()
    }

    private func page(of request: URLRequest) -> Int {
        guard let url = request.url,
              let components = URLComponents(url: url, resolvingAgainstBaseURL: false) else {
            return -1
        }
        return Int((components.queryItems ?? []).first { $0.name == "page" }?.value ?? "") ?? -1
    }

    private func postJSON(_ postId: String) -> [String: Any] {
        return [
            "postId": postId,
            "userId": "u/1",
            "authorName": "我",
            "content": "正文-\(postId)",
            "images": ["https://cdn.example.com/\(postId).png"],
            "topics": [],
            "stat": ["likeCount": 1, "commentCount": 0, "viewCount": 5],
            "createdAt": "2026-12-11T08:00:00Z"
        ]
    }
}
