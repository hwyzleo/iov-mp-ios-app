//
//  CommunityFollowFlowIntegrationTests.swift
//  iovTests
//
//  Created by CR IOS-APP-DSN-CR-034 on 2026/12/12.
//

import XCTest
import Alamofire
import Combine
@testable import iov

/// §42.8：关注链路端到端（真实服务 + 真实 Intent + 打桩网络）。
final class CommunityFollowFlowIntegrationTests: XCTestCase {

    private var service: RealCommunityService!
    private var cancellables: [AnyCancellable] = []

    override func setUp() {
        super.setUp()
        AuthEnvironment.shared.sessionRepository.clearSession()
        StubURLProtocol.reset()
        service = RealCommunityService(api: makeStubbedDependencies().communityAPI)
    }

    override func tearDown() {
        cancellables.forEach { $0.cancel() }
        cancellables = []
        service = nil
        StubURLProtocol.reset()
        super.tearDown()
    }

    // MARK: - 他人主页

    func testProfilePageLoadsHeaderPostsThenFollowAndUnfollow() {
        var followed = false
        StubURLProtocol.handler = { request in
            let path = request.url?.path ?? ""
            if path.hasSuffix("/profile") {
                var payload = commProfileJSON(userId: "u-1",
                                              postCount: 2,
                                              followerCount: followed ? 5 : 4,
                                              followeeCount: 6,
                                              isSelf: false,
                                              followed: followed)
                payload["nickname"] = "车友"
                payload["avatarUrl"] = "https://cdn.example.com/a.png"
                return .json(communityEnvelope(data: payload))
            }
            if path.hasSuffix("/posts") {
                return .json(communityEnvelope(data: [
                    "items": [self.postJSON("p1")],
                    "total": 1,
                    "page": 0,
                    "size": 20
                ]))
            }
            if path.hasSuffix("/follow"), request.httpMethod == "POST" {
                followed = true
                return .json(communityEnvelope(data: commFollowJSON(followed: true, followerCount: 5)))
            }
            if path.hasSuffix("/follow"), request.httpMethod == "DELETE" {
                followed = false
                return .json(communityEnvelope(data: commFollowJSON(followed: false, followerCount: 4)))
            }
            return .json(communityEnvelope(data: nil, code: "104017"))
        }

        let model = CommunityUserProfileModel()
        let intent = CommunityUserProfileIntent(model: model, userId: "u-1", service: service)
        intent.viewOnAppear()

        XCTAssertTrue(waitUntil { model.contentState == .content })
        XCTAssertEqual(model.profile?.nickname, "车友")
        XCTAssertEqual(model.profile?.followerCount, 4)
        XCTAssertEqual(model.profile?.followed, false)
        XCTAssertEqual(model.posts.map(\.postId), ["p1"])

        intent.follow()
        XCTAssertTrue(waitUntil { model.profile?.followed == true })
        XCTAssertEqual(model.profile?.followerCount, 5)

        intent.unfollow()
        XCTAssertTrue(waitUntil { model.profile?.followed == false })
        XCTAssertEqual(model.profile?.followerCount, 4)

        let requests = StubURLProtocol.requests
        XCTAssertEqual(requests.count, 4, "profile + posts + follow + unfollow")
        // 首屏 profile / posts 并发发起，顺序不属于契约（IOS-APP-DSN-CR-036 async 化后按集合校验）
        let firstScreenPaths = Set(requests.prefix(2).compactMap { $0.url?.path })
        XCTAssertEqual(firstScreenPaths, ["/api/mobile/comm/v1/user/u-1/profile",
                                          "/api/mobile/comm/v1/user/u-1/posts"])
        XCTAssertEqual(requests[2].httpMethod, "POST")
        XCTAssertEqual(requests[2].url?.path, "/api/mobile/comm/v1/follow")
        XCTAssertEqual(requests[3].httpMethod, "DELETE")
        XCTAssertTrue((requests[3].url?.absoluteString ?? "").contains("targetUserId=u-1"))
    }

    func testInvisibleProfileEndToEnd() {
        StubURLProtocol.handler = { _ in .json(communityEnvelope(data: nil, code: "104002")) }

        let model = CommunityUserProfileModel()
        let intent = CommunityUserProfileIntent(model: model, userId: "u-1", service: service)
        intent.viewOnAppear()

        XCTAssertTrue(waitUntil { model.contentState == .invisible })
        XCTAssertNil(model.profile)
        XCTAssertTrue(model.posts.isEmpty)
    }

    // MARK: - 我的粉丝

    func testFollowersListFollowBackAndUnfollow() {
        var followed = false
        StubURLProtocol.handler = { request in
            let path = request.url?.path ?? ""
            if path.hasSuffix("/followers") {
                return .json(communityEnvelope(data: [
                    "items": [commUserRefJSON(userId: "u-2", nickname: "粉丝", followed: followed)],
                    "total": 1,
                    "page": 0,
                    "size": 20
                ]))
            }
            if path.hasSuffix("/follow"), request.httpMethod == "POST" {
                followed = true
                return .json(communityEnvelope(data: commFollowJSON(followed: true, followerCount: 7)))
            }
            if path.hasSuffix("/follow"), request.httpMethod == "DELETE" {
                followed = false
                return .json(communityEnvelope(data: commFollowJSON(followed: false, followerCount: 6)))
            }
            return .json(communityEnvelope(data: nil, code: "104017"))
        }

        let model = MyFollowersModel()
        let intent = MyFollowersIntent(model: model,
                                       service: service,
                                       userIdProvider: { "me" })
        intent.viewOnAppear()

        XCTAssertTrue(waitUntil { model.contentState == .content })
        XCTAssertEqual(model.items.map(\.userId), ["u-2"])
        XCTAssertEqual(model.items.map(\.followed), [false])

        intent.onTapFollow("u-2")
        XCTAssertTrue(waitUntil { model.items.first?.followed == true }, "回关后按钮转「已关注」")

        intent.onTapUnfollow("u-2")
        XCTAssertTrue(waitUntil { model.items.first?.followed == false }, "取关后回退为「回关」")
        XCTAssertEqual(model.items.count, 1, "粉丝关系未变，行保留")

        let requests = StubURLProtocol.requests
        XCTAssertEqual(requests.first?.url?.path, "/api/mobile/comm/v1/user/me/followers")
        XCTAssertEqual(requests.map(\.httpMethod), ["GET", "POST", "DELETE"])
    }

    // MARK: - 我的关注

    func testFollowingListUnfollowRemovesRowEndToEnd() {
        StubURLProtocol.handler = { request in
            let path = request.url?.path ?? ""
            if path.hasSuffix("/following") {
                return .json(communityEnvelope(data: [
                    "items": [commUserRefJSON(userId: "u-3", followed: true),
                              commUserRefJSON(userId: "u-4", followed: true)],
                    "total": 2,
                    "page": 0,
                    "size": 20
                ]))
            }
            if path.hasSuffix("/follow"), request.httpMethod == "DELETE" {
                return .json(communityEnvelope(data: commFollowJSON(followed: false, followerCount: 1)))
            }
            return .json(communityEnvelope(data: nil, code: "104017"))
        }

        let model = MyFollowingModel()
        let intent = MyFollowingIntent(model: model,
                                       service: service,
                                       userIdProvider: { "me" })
        intent.viewOnAppear()

        XCTAssertTrue(waitUntil { model.contentState == .content })
        XCTAssertEqual(model.items.map(\.userId), ["u-3", "u-4"])

        intent.onTapUnfollow("u-3")
        XCTAssertTrue(waitUntil { model.items.count == 1 })
        XCTAssertEqual(model.items.map(\.userId), ["u-4"])
        XCTAssertEqual(StubURLProtocol.requests.count, 2, "列表 + 取关，不整页重载")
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

    private func postJSON(_ postId: String) -> [String: Any] {
        return [
            "postId": postId,
            "userId": "u-1",
            "authorName": "车友",
            "content": "正文-\(postId)",
            "images": [],
            "topics": [],
            "stat": ["likeCount": 1, "commentCount": 0, "viewCount": 5],
            "createdAt": "2026-12-12T08:00:00Z"
        ]
    }
}
