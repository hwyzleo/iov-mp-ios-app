//
//  ActivityFlowIntegrationTests.swift
//  iovTests
//
//  Created by CR IOS-APP-DSN-CR-027 on 2026/12/09.
//

import XCTest
import Alamofire
@testable import iov

/// §35.7：真实服务实现（StubURLProtocol → RealExploreService / RealCommunityService → MVI）全链路。
final class ActivityFlowIntegrationTests: XCTestCase {

    override func setUp() {
        super.setUp()
        AuthEnvironment.shared.sessionRepository.clearSession()
        StubURLProtocol.reset()
    }

    override func tearDown() {
        StubURLProtocol.reset()
        super.tearDown()
    }

    func testActivityDetailCommentLikeFlow() {
        var liked = false
        StubURLProtocol.handler = { request in
            let path = request.url?.path ?? ""
            let method = request.httpMethod ?? "GET"

            if path == "/api/mobile/activity/v1/activities/act-1" && method == "GET" {
                return .json(communityEnvelope(data: activityDetailJSON()))
            }
            if path == "/api/mobile/comm/v1/interaction/stat" && method == "GET" {
                return .json(communityEnvelope(data: [
                    "bizType": "ACTIVITY",
                    "bizId": "act-1",
                    "likeCount": liked ? 6 : 5,
                    "commentCount": 4,
                    "liked": liked,
                    "likeable": true
                ]))
            }
            if path == "/api/mobile/comm/v1/comment/list" && method == "GET" {
                return .json(communityEnvelope(data: communityPage([activityCommentDTO("root-1", replyCount: 1)],
                                                                   total: 1,
                                                                   page: 0,
                                                                   size: 20)))
            }
            if path == "/api/mobile/comm/v1/comment/root-1/replies" && method == "GET" {
                return .json(communityEnvelope(data: communityPage([activityCommentDTO("r-1")],
                                                                   total: 1,
                                                                   page: 0,
                                                                   size: 20)))
            }
            if path == "/api/mobile/comm/v1/comment" && method == "POST" {
                return .json(communityEnvelope(data: activityCommentDTO("c-new",
                                                                       userId: "u-1",
                                                                       status: "PENDING")))
            }
            if path == "/api/mobile/comm/v1/comment/c-new" && method == "DELETE" {
                return .json(communityEnvelope(data: nil))
            }
            if path == "/api/mobile/comm/v1/like" && method == "POST" {
                liked = true
                return .json(communityEnvelope(data: ["liked": true, "likeCount": 6]))
            }
            return .json(communityEnvelope(data: nil, code: "104011"))
        }

        let model = CommunityActivityModel()
        let intent = CommunityActivityIntent(model: model,
                                             activityId: "act-1",
                                             exploreService: RealExploreService(api: makeStubbedDependencies().exploreAPI),
                                             communityService: RealCommunityService(api: makeStubbedDependencies().communityAPI))
        intent.viewOnAppear()

        XCTAssertTrue(waitUntil { model.detail != nil && !model.comments.isEmpty })
        XCTAssertEqual(model.contentState, .content)
        XCTAssertEqual(model.detail?.phase, .ongoing)
        XCTAssertEqual(model.displayedLikeCount, 5)
        XCTAssertEqual(model.displayedCommentCount, 4)
        XCTAssertEqual(model.comments.map(\.id), ["root-1"])

        intent.toggleReplies(rootId: "root-1")
        XCTAssertTrue(waitUntil { model.replyPages["root-1"] != nil })
        XCTAssertEqual(model.replyPages["root-1"]?.items.map(\.id), ["r-1"])

        intent.submitComment(content: "新评论", parentId: nil)
        XCTAssertTrue(waitUntil { model.comments.first?.id == "c-new" })
        XCTAssertEqual(model.comments.first?.status, "PENDING")
        XCTAssertTrue(model.comments.first?.showsPendingBadge(currentUserId: "u-1") ?? false)
        XCTAssertFalse(model.comments.first?.showsPendingBadge(currentUserId: "u-2") ?? true)
        XCTAssertEqual(model.displayedCommentCount, 4, "待审评论不计入可见评论数")

        intent.deleteComment(commentId: "c-new")
        XCTAssertTrue(waitUntil { model.comments.map(\.id) == ["root-1"] })

        intent.toggleLike()
        XCTAssertTrue(waitUntil { model.displayedLiked })
        XCTAssertEqual(model.displayedLikeCount, 6)
    }

    func testActivityUnavailableShowsRetryableError() {
        StubURLProtocol.handler = { _ in
            .json(communityEnvelope(data: nil, code: "105019"), status: 404)
        }

        let model = CommunityActivityModel()
        let intent = CommunityActivityIntent(model: model,
                                             activityId: "act-404",
                                             exploreService: RealExploreService(api: makeStubbedDependencies().exploreAPI),
                                             communityService: RealCommunityService(api: makeStubbedDependencies().communityAPI))
        intent.viewOnAppear()

        XCTAssertTrue(waitUntil {
            if case .error = model.contentState { return true }
            return false
        })
        XCTAssertEqual(model.contentState, .error(.notFound))
        XCTAssertNil(model.detail)
    }

    // MARK: - 等待工具

    /// 轮询等待异步链路完成（网络层回调在 URLSession 队列，需让出主线程 RunLoop）
    private func waitUntil(timeout: TimeInterval = 3, _ condition: () -> Bool) -> Bool {
        let deadline = Date().addingTimeInterval(timeout)
        while Date() < deadline {
            if condition() { return true }
            RunLoop.current.run(until: Date().addingTimeInterval(0.02))
        }
        return condition()
    }
}
