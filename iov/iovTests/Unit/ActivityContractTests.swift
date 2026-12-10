//
//  ActivityContractTests.swift
//  iovTests
//
//  Created by CR IOS-APP-DSN-CR-027 on 2026/12/09.
//

import XCTest
import Alamofire
@testable import iov

/// §35.4 / §35.5：活动详情与活动互动（评论列表 / 发表 / 点赞 / 互动计数）请求契约与错误面。
final class ActivityContractTests: XCTestCase {

    private var exploreService: RealExploreService!
    private var communityService: RealCommunityService!

    override func setUp() {
        super.setUp()
        AuthEnvironment.shared.sessionRepository.clearSession()
        StubURLProtocol.reset()
        TspManager.networkManagerProvider = { makeStubbedNetworkManager() }
        exploreService = RealExploreService()
        communityService = RealCommunityService()
    }

    override func tearDown() {
        TspManager.networkManagerProvider = { NetworkManager.shared }
        StubURLProtocol.reset()
        exploreService = nil
        communityService = nil
        super.tearDown()
    }

    // MARK: - 活动详情

    func testActivityDetailPathIsPercentEncodedAndAnonymous() {
        StubURLProtocol.handler = { _ in
            .json(communityEnvelope(data: activityDetailJSON(activityId: "act/1 2")))
        }

        let detail = waitActivityDetail("act/1 2")

        XCTAssertEqual(detail?.activityId, "act/1 2")
        let request = StubURLProtocol.requests.first
        XCTAssertEqual(request?.httpMethod, "GET")
        XCTAssertEqual(request?.url?.path, "/api/mobile/activity/v1/activities/act/1 2")
        XCTAssertEqual(request?.url?.absoluteString.contains("%2F"), true, "路径段必须百分号编码")
        XCTAssertNil(request?.value(forHTTPHeaderField: "Authorization"), "匿名浏览不带凭证")
    }

    func testActivityDetailBusinessCodeIsContentUnavailable() {
        StubURLProtocol.handler = { _ in
            .json(communityEnvelope(data: nil, code: "105019"), status: 404)
        }
        let expectation = expectation(description: "activity detail failure")
        var failure: ExploreFailure?
        exploreService.loadActivityDetail(activityId: "act-404") { result in
            if case let .failure(value) = result { failure = value }
            expectation.fulfill()
        }
        wait(for: [expectation], timeout: 3)
        XCTAssertEqual(failure, .contentUnavailable)
    }

    func testActivityDetailSuccessWithoutDataIsInvalidResponse() {
        StubURLProtocol.handler = { _ in
            .json(communityEnvelope(data: nil))
        }
        let expectation = expectation(description: "activity detail missing data")
        var failure: ExploreFailure?
        exploreService.loadActivityDetail(activityId: "act-1") { result in
            if case let .failure(value) = result { failure = value }
            expectation.fulfill()
        }
        wait(for: [expectation], timeout: 3)
        XCTAssertEqual(failure, .invalidResponse)
    }

    // MARK: - 评论列表

    func testCommentListSendsBizTypeAndPage() {
        StubURLProtocol.handler = { _ in
            .json(communityEnvelope(data: communityPage([activityCommentDTO("c-1")],
                                                        total: 21,
                                                        page: 1,
                                                        size: 20)))
        }

        let page = waitComments(bizType: "ACTIVITY", bizId: "act-1", page: 1)

        XCTAssertEqual(page?.items.map(\.id), ["c-1"])
        XCTAssertEqual(page?.page, 1)
        XCTAssertEqual(page?.hasMore, false, "page*size + 条数 = 21，不小于 total")
        let request = StubURLProtocol.requests.first
        XCTAssertEqual(request?.httpMethod, "GET")
        XCTAssertEqual(request?.url?.path, "/api/mobile/comm/v1/comment/list")
        XCTAssertEqual(query(request), [
            "bizType": "ACTIVITY",
            "bizId": "act-1",
            "page": "1",
            "size": "20"
        ])
        XCTAssertNil(request?.value(forHTTPHeaderField: "Authorization"), "匿名可读评论")
    }

    func testCommentListWithoutBizIdIsLocalInvalidArgument() {
        let expectation = expectation(description: "comment list invalid")
        var failure: CommunityFailure?
        communityService.loadComments(bizType: "ACTIVITY", bizId: "   ", page: 0, size: 20) { result in
            if case let .failure(value) = result { failure = value }
            expectation.fulfill()
        }
        wait(for: [expectation], timeout: 3)
        XCTAssertEqual(failure, .invalidArgument)
        XCTAssertTrue(StubURLProtocol.requests.isEmpty, "本地拦截不发请求")
    }

    // MARK: - 发表评论

    func testCreateCommentSendsBizTargetWithoutPostId() {
        StubURLProtocol.handler = { _ in
            .json(communityEnvelope(data: activityCommentDTO("c-new", status: "PENDING")))
        }

        let comment = waitCreateComment(bizType: "ACTIVITY", bizId: "act-1", content: "活动评论", parentId: nil)

        XCTAssertEqual(comment?.status, "PENDING")
        let request = StubURLProtocol.requests.first
        XCTAssertEqual(request?.httpMethod, "POST")
        XCTAssertEqual(request?.url?.path, "/api/mobile/comm/v1/comment")
        let body = requestBody(request)
        XCTAssertEqual(body?["bizType"] as? String, "ACTIVITY")
        XCTAssertEqual(body?["bizId"] as? String, "act-1")
        XCTAssertEqual(body?["content"] as? String, "活动评论")
        XCTAssertNil(body?["postId"], "活动评论不传 postId")
        XCTAssertNil(body?["parentId"], "一级评论不传 parentId")
    }

    func testCreateCommentReplySendsParentId() {
        StubURLProtocol.handler = { _ in
            .json(communityEnvelope(data: activityCommentDTO("r-new", status: "PENDING")))
        }

        _ = waitCreateComment(bizType: "ACTIVITY", bizId: "act-1", content: "回复", parentId: "root-1")

        XCTAssertEqual(requestBody(StubURLProtocol.requests.first)?["parentId"] as? String, "root-1")
    }

    func testCreateCommentTrimsContentAndRejectsEmptyLocally() {
        let expectation = expectation(description: "empty comment")
        var failure: CommunityFailure?
        communityService.createComment(bizType: "ACTIVITY", bizId: "act-1", content: "   ", parentId: nil) { result in
            if case let .failure(value) = result { failure = value }
            expectation.fulfill()
        }
        wait(for: [expectation], timeout: 3)
        XCTAssertEqual(failure, .invalidArgument)
        XCTAssertTrue(StubURLProtocol.requests.isEmpty)
    }

    // MARK: - 点赞 / 取消点赞

    func testLikeSendsTargetBodyAndParsesResult() {
        StubURLProtocol.handler = { _ in
            .json(communityEnvelope(data: ["liked": true, "likeCount": 8]))
        }

        let result = waitLike(liked: true)

        XCTAssertEqual(result?.liked, true)
        XCTAssertEqual(result?.likeCount, 8)
        let request = StubURLProtocol.requests.first
        XCTAssertEqual(request?.httpMethod, "POST")
        XCTAssertEqual(request?.url?.path, "/api/mobile/comm/v1/like")
        let body = requestBody(request)
        XCTAssertEqual(body?["targetType"] as? String, "ACTIVITY")
        XCTAssertEqual(body?["targetId"] as? String, "act-1")
    }

    func testUnlikeSendsQueryParameters() {
        StubURLProtocol.handler = { _ in
            .json(communityEnvelope(data: ["liked": false, "likeCount": 7]))
        }

        let result = waitLike(liked: false)

        XCTAssertEqual(result?.liked, false)
        XCTAssertEqual(result?.likeCount, 7)
        let request = StubURLProtocol.requests.first
        XCTAssertEqual(request?.httpMethod, "DELETE")
        XCTAssertEqual(request?.url?.path, "/api/mobile/comm/v1/like")
        XCTAssertEqual(query(request), ["targetType": "ACTIVITY", "targetId": "act-1"])
    }

    // MARK: - 互动计数

    func testInteractionStatQueryAndNullableSwitches() {
        StubURLProtocol.handler = { _ in
            .json(communityEnvelope(data: [
                "bizType": "ACTIVITY",
                "bizId": "act-1",
                "likeCount": 5,
                "commentCount": 4,
                "liked": true,
                "commentable": NSNull(),
                "likeable": true
            ]))
        }

        let stat = waitInteractionStat()

        XCTAssertEqual(stat?.likeCount, 5)
        XCTAssertEqual(stat?.commentCount, 4)
        XCTAssertEqual(stat?.liked, true)
        XCTAssertNil(stat?.commentable)
        XCTAssertEqual(stat?.likeable, true)
        let request = StubURLProtocol.requests.first
        XCTAssertEqual(request?.httpMethod, "GET")
        XCTAssertEqual(request?.url?.path, "/api/mobile/comm/v1/interaction/stat")
        XCTAssertEqual(query(request), ["bizType": "ACTIVITY", "bizId": "act-1"])
    }

    // MARK: - 错误码

    func testCommunityFailureMapsActivityInteractionCodes() {
        XCTAssertEqual(CommunityFailure.from(code: "104030"), .notFound)
        XCTAssertEqual(CommunityFailure.from(code: "104031"), .forbidden)
        XCTAssertEqual(CommunityFailure.from(code: "104017"), .serviceUnavailable)
        XCTAssertEqual(CommunityFailure.from(code: "104012"), .unauthorized)
        XCTAssertEqual(CommunityFailure.from(statusCode: 404, code: "104030"), .notFound,
                       "活动不存在（104030）即使 HTTP 404 也按业务语义")
        XCTAssertEqual(CommunityFailure.from(statusCode: 403, code: "104031"), .forbidden)
    }

    func testLikeRejectedWhenActivityOffline() {
        StubURLProtocol.handler = { _ in
            .json(communityEnvelope(data: nil, code: "104031"), status: 403)
        }

        let expectation = expectation(description: "like rejected")
        var failure: CommunityFailure?
        communityService.like(targetType: "ACTIVITY", targetId: "act-1") { result in
            if case let .failure(value) = result { failure = value }
            expectation.fulfill()
        }
        wait(for: [expectation], timeout: 3)
        XCTAssertEqual(failure, .forbidden)
    }

    // MARK: - Helpers

    private func query(_ request: URLRequest?) -> [String: String] {
        guard let url = request?.url,
              let components = URLComponents(url: url, resolvingAgainstBaseURL: false) else {
            return [:]
        }
        return Dictionary(uniqueKeysWithValues: (components.queryItems ?? []).map { ($0.name, $0.value ?? "") })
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
        let buffer = UnsafeMutablePointer<UInt8>.allocate(capacity: 4096)
        defer { buffer.deallocate() }
        while stream.hasBytesAvailable {
            let read = stream.read(buffer, maxLength: 4096)
            if read <= 0 { break }
            data.append(buffer, count: read)
        }
        return try? JSONSerialization.jsonObject(with: data) as? [String: Any]
    }

    private func waitActivityDetail(_ activityId: String) -> ExploreActivityDetailViewState? {
        let expectation = expectation(description: "activity detail")
        var detail: ExploreActivityDetailViewState?
        exploreService.loadActivityDetail(activityId: activityId) { result in
            if case let .success(value) = result { detail = value }
            expectation.fulfill()
        }
        wait(for: [expectation], timeout: 3)
        return detail
    }

    private func waitComments(bizType: String, bizId: String, page: Int) -> CommunityCommentPageViewState? {
        let expectation = expectation(description: "comments")
        var result: CommunityCommentPageViewState?
        communityService.loadComments(bizType: bizType, bizId: bizId, page: page, size: 20) { outcome in
            if case let .success(value) = outcome { result = value }
            expectation.fulfill()
        }
        wait(for: [expectation], timeout: 3)
        return result
    }

    private func waitCreateComment(bizType: String,
                                   bizId: String,
                                   content: String,
                                   parentId: String?) -> CommunityCommentViewState? {
        let expectation = expectation(description: "create comment")
        var result: CommunityCommentViewState?
        communityService.createComment(bizType: bizType, bizId: bizId, content: content, parentId: parentId) { outcome in
            if case let .success(value) = outcome { result = value }
            expectation.fulfill()
        }
        wait(for: [expectation], timeout: 3)
        return result
    }

    private func waitLike(liked: Bool) -> CommunityLikeResultViewState? {
        let expectation = expectation(description: "like")
        var result: CommunityLikeResultViewState?
        let completion: (Result<CommunityLikeResultViewState, CommunityFailure>) -> Void = { outcome in
            if case let .success(value) = outcome { result = value }
            expectation.fulfill()
        }
        if liked {
            communityService.like(targetType: "ACTIVITY", targetId: "act-1", completion: completion)
        } else {
            communityService.unlike(targetType: "ACTIVITY", targetId: "act-1", completion: completion)
        }
        wait(for: [expectation], timeout: 3)
        return result
    }

    private func waitInteractionStat() -> CommunityInteractionStatViewState? {
        let expectation = expectation(description: "interaction stat")
        var result: CommunityInteractionStatViewState?
        communityService.loadInteractionStat(bizType: "ACTIVITY", bizId: "act-1") { outcome in
            if case let .success(value) = outcome { result = value }
            expectation.fulfill()
        }
        wait(for: [expectation], timeout: 3)
        return result
    }
}
