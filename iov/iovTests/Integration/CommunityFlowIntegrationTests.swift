//
//  CommunityFlowIntegrationTests.swift
//  iovTests
//
//  Created by CR IOS-APP-DSN-CR-026 on 2026/12/08.
//

import XCTest
import Alamofire
@testable import iov

/// §34.10：真实服务实现（StubURLProtocol → RealCommunityService / RealExploreService → MVI）全链路。
final class CommunityFlowIntegrationTests: XCTestCase {

    override func setUp() {
        super.setUp()
        AuthEnvironment.shared.sessionRepository.clearSession()
        StubURLProtocol.reset()
        TspManager.networkManagerProvider = { makeStubbedNetworkManager() }
    }

    override func tearDown() {
        TspManager.networkManagerProvider = { NetworkManager.shared }
        StubURLProtocol.reset()
        super.tearDown()
    }

    func testPostDetailCommentCreateDeleteFlow() {
        StubURLProtocol.handler = { request in
            let path = request.url?.path ?? ""
            let method = request.httpMethod ?? "GET"
            if path == "/api/mobile/comm/v1/post/post-1" && method == "GET" {
                return .json(communityEnvelope(data: [
                    "post": communityPostDTO("post-1", commentCount: 1),
                    "comments": communityPage([communityCommentDTO("root-1", authorName: "甲", replyCount: 1)],
                                              total: 1,
                                              page: 0,
                                              size: 20)
                ]))
            }
            if path == "/api/mobile/comm/v1/comment/root-1/replies" && method == "GET" {
                return .json(communityEnvelope(data: communityPage([communityCommentDTO("r1", rootId: "root-1")],
                                                                   total: 1,
                                                                   page: 0,
                                                                   size: 20)))
            }
            if path == "/api/mobile/comm/v1/comment" && method == "POST" {
                return .json(communityEnvelope(data: communityCommentDTO("c-new", authorName: "乙")))
            }
            if path == "/api/mobile/comm/v1/comment/c-new" && method == "DELETE" {
                return .json(communityEnvelope(data: nil))
            }
            return .json(communityEnvelope(data: nil, code: "104000"))
        }

        let model = CommunityPostModel()
        let intent = CommunityPostIntent(model: model, postId: "post-1", service: RealCommunityService())
        intent.viewOnAppear()

        XCTAssertTrue(waitUntil { model.detail != nil })
        XCTAssertEqual(model.contentState, .content)
        XCTAssertEqual(model.detail?.comments.map(\.id), ["root-1"])

        intent.toggleReplies(rootId: "root-1")
        XCTAssertTrue(waitUntil { model.replyPages["root-1"] != nil })
        XCTAssertEqual(model.replyPages["root-1"]?.items.map(\.id), ["r1"])

        intent.submitComment(content: "新评论", parentId: nil)
        XCTAssertTrue(waitUntil { model.detail?.comments.first?.id == "c-new" })
        XCTAssertEqual(model.displayedCommentCount, 2)

        intent.deleteComment(commentId: "c-new")
        XCTAssertTrue(waitUntil { model.detail?.comments.map(\.id) == ["root-1"] })
        XCTAssertEqual(model.displayedCommentCount, 1)
    }

    func testExploreCommunityFeedAndGroupPagingFlow() {
        StubURLProtocol.handler = { request in
            let path = request.url?.path ?? ""
            if path == "/api/mobile/explore/v1/channels" {
                return .json(communityEnvelope(data: [exploreChannel("recommend", "推荐")]))
            }
            if path == "/api/mobile/explore/v1/pages/current" {
                return .json(communityEnvelope(data: explorePage(channelCode: "recommend",
                                                                 components: [
                                                                    communityFeedComponent("feed-1",
                                                                                           items: [communityPostItem("p1")],
                                                                                           hasMore: true,
                                                                                           nextCursor: "c1"),
                                                                    communityGroupComponent("group-1",
                                                                                            items: [communityGroupItem("g1")],
                                                                                            total: 30,
                                                                                            page: 0,
                                                                                            size: 10,
                                                                                            hasMore: true)
                                                                 ])))
            }
            if path == "/api/mobile/explore/v1/community-feed" {
                return .json(communityEnvelope(data: [
                    "releaseId": "release-1",
                    "componentId": "feed-1",
                    "items": [communityPostItem("p2")],
                    "hasMore": false
                ]))
            }
            if path == "/api/mobile/explore/v1/community-groups" {
                return .json(communityEnvelope(data: [
                    "releaseId": "release-1",
                    "componentId": "group-1",
                    "items": [communityGroupItem("g2")],
                    "total": 30,
                    "page": 1,
                    "size": 10,
                    "hasMore": true
                ]))
            }
            return .json(communityEnvelope(data: nil, code: "105016"))
        }

        let model = CommunityModel()
        let intent = CommunityIntent(model: model, service: RealExploreService())
        intent.viewOnAppear()

        XCTAssertTrue(waitUntil { model.page != nil })
        XCTAssertEqual(model.contentState, .content)
        guard case let .communityFeed(feed) = model.page?.components[0].content,
              case let .communityGroup(group) = model.page?.components[1].content else {
            return XCTFail("expected community components")
        }
        XCTAssertEqual(feed.items.map(\.id), ["p1"])
        XCTAssertEqual(group.items.map(\.id), ["g1"])

        intent.loadMore(componentId: "feed-1")
        intent.loadMore(componentId: "group-1")

        XCTAssertTrue(waitUntil {
            guard let page = model.page,
                  case let .communityFeed(feed) = page.components[0].content,
                  case let .communityGroup(group) = page.components[1].content else { return false }
            return feed.items.count == 2 && group.items.count == 2
        })
        guard case let .communityFeed(updatedFeed) = model.page?.components[0].content,
              case let .communityGroup(updatedGroup) = model.page?.components[1].content else {
            return XCTFail("expected updated components")
        }
        XCTAssertEqual(updatedFeed.items.map(\.id), ["p1", "p2"])
        XCTAssertFalse(updatedFeed.hasMore)
        XCTAssertEqual(updatedGroup.items.map(\.id), ["g1", "g2"])
        XCTAssertEqual(updatedGroup.page, 1)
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

    func testGroupFlowLoadsDetailAndPosts() {
        StubURLProtocol.handler = { request in
            let path = request.url?.path ?? ""
            if path == "/api/mobile/comm/v1/group/group-1" {
                return .json(communityEnvelope(data: communityGroupDTO("group-1", memberCount: 12)))
            }
            if path == "/api/mobile/comm/v1/group/group-1/posts" {
                return .json(communityEnvelope(data: communityPage([communityPostDTO("p1")],
                                                                   total: 1,
                                                                   page: 0,
                                                                   size: 20)))
            }
            return .json(communityEnvelope(data: nil, code: "104019"))
        }

        let model = CommunityGroupModel()
        let intent = CommunityGroupIntent(model: model, groupId: "group-1", service: RealCommunityService())
        intent.viewOnAppear()

        XCTAssertTrue(waitUntil { model.posts != nil })
        XCTAssertEqual(model.contentState, .content)
        XCTAssertEqual(model.group?.memberCount, 12)
        XCTAssertEqual(model.posts?.items.map(\.id), ["p1"])
        XCTAssertFalse(model.posts?.hasMore ?? true)
    }
}
