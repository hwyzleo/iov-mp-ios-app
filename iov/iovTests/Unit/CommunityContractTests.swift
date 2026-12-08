//
//  CommunityContractTests.swift
//  iovTests
//
//  Created by CR IOS-APP-DSN-CR-026 on 2026/12/08.
//

import XCTest
import Alamofire
@testable import iov

/// §34.4 / §34.10：社区域与探索页社区分页的请求契约（路径 / 查询 / 方法 / body / 错误面）。
final class CommunityContractTests: XCTestCase {

    private var service: RealCommunityService!
    private var exploreService: RealExploreService!

    override func setUp() {
        super.setUp()
        AuthEnvironment.shared.sessionRepository.clearSession()
        StubURLProtocol.reset()
        TspManager.networkManagerProvider = { makeStubbedNetworkManager() }
        service = RealCommunityService()
        exploreService = RealExploreService()
    }

    override func tearDown() {
        TspManager.networkManagerProvider = { NetworkManager.shared }
        StubURLProtocol.reset()
        service = nil
        exploreService = nil
        super.tearDown()
    }

    // MARK: - 探索页社区分页

    func testCommunityFeedSendsCursorAndPageSize() {
        StubURLProtocol.handler = { _ in
            .json(communityEnvelope(data: [
                "releaseId": "release-1",
                "componentId": "feed-1",
                "sort": "latest",
                "items": [communityPostItem("post-1")],
                "hasMore": true,
                "nextCursor": "cursor-2"
            ]))
        }

        let page = waitCommunityFeed(cursor: "cursor-1")

        XCTAssertEqual(page?.items.map(\.postId), ["post-1"])
        XCTAssertEqual(page?.nextCursor, "cursor-2")
        let request = StubURLProtocol.requests.first
        XCTAssertEqual(request?.httpMethod, "GET")
        XCTAssertEqual(request?.url?.path, "/api/mobile/explore/v1/community-feed")
        XCTAssertEqual(query(request), [
            "channelCode": "recommend",
            "componentId": "feed-1",
            "releaseId": "release-1",
            "cursor": "cursor-1",
            "pageSize": "10"
        ])
        XCTAssertNil(request?.value(forHTTPHeaderField: "Authorization"), "匿名浏览不带凭证")
    }

    func testCommunityGroupsSendsPageAndSize() {
        StubURLProtocol.handler = { _ in
            .json(communityEnvelope(data: [
                "releaseId": "release-1",
                "componentId": "group-1",
                "items": [communityGroupItem("group-1")],
                "total": 30,
                "page": 1,
                "size": 10,
                "hasMore": true
            ]))
        }

        let page = waitCommunityGroups(page: 1)

        XCTAssertEqual(page?.items.map(\.groupId), ["group-1"])
        XCTAssertEqual(page?.page, 1)
        let request = StubURLProtocol.requests.first
        XCTAssertEqual(request?.url?.path, "/api/mobile/explore/v1/community-groups")
        XCTAssertEqual(query(request), [
            "channelCode": "recommend",
            "componentId": "group-1",
            "releaseId": "release-1",
            "page": "1",
            "size": "10"
        ])
    }

    func testCommunityFeedBusinessCodes() {
        StubURLProtocol.handler = { _ in
            .json(communityEnvelope(data: nil, code: "105017"))
        }
        XCTAssertEqual(waitCommunityFeedFailure(), .releaseChanged)

        StubURLProtocol.reset()
        TspManager.networkManagerProvider = { makeStubbedNetworkManager() }
        StubURLProtocol.handler = { _ in
            .json(communityEnvelope(data: nil, code: "105009"))
        }
        XCTAssertEqual(waitCommunityFeedFailure(), .invalidArgument)

        StubURLProtocol.reset()
        TspManager.networkManagerProvider = { makeStubbedNetworkManager() }
        StubURLProtocol.handler = { _ in
            .json(communityEnvelope(data: nil, code: "105016"))
        }
        XCTAssertEqual(waitCommunityFeedFailure(), .serviceUnavailable)
    }

    // MARK: - 帖子详情

    func testPostDetailPathIsPercentEncoded() {
        StubURLProtocol.handler = { _ in
            .json(communityEnvelope(data: [
                "post": communityPostDTO("p/1 2"),
                "comments": communityPage([communityCommentDTO("c1")], total: 1, page: 0, size: 20)
            ]))
        }

        let detail = waitPostDetail(postId: "p/1 2")

        XCTAssertEqual(detail?.comments.map(\.id), ["c1"])
        let request = StubURLProtocol.requests.first
        XCTAssertEqual(request?.httpMethod, "GET")
        XCTAssertEqual(URLComponents(url: request!.url!, resolvingAgainstBaseURL: false)?.percentEncodedPath,
                       "/api/mobile/comm/v1/post/p%2F1%202")
    }

    func testPostDetailNotFoundCodeMapsToNotFound() {
        StubURLProtocol.handler = { _ in
            .json(communityEnvelope(data: nil, code: "104000"))
        }
        XCTAssertEqual(waitPostDetailFailure(), .notFound)
    }

    func testUnauthorizedHTTP401MapsToUnauthorized() {
        StubURLProtocol.handler = { _ in
            .json(communityEnvelope(data: nil, code: "104012"), status: 401)
        }
        XCTAssertEqual(waitPostDetailFailure(), .unauthorized)
    }

    // MARK: - 回复

    func testRepliesSendsPageAndSize() {
        StubURLProtocol.handler = { _ in
            .json(communityEnvelope(data: communityPage([communityCommentDTO("c2")], total: 3, page: 1, size: 20)))
        }

        let page = waitReplies(rootId: "root/1", page: 1)

        XCTAssertEqual(page?.items.map(\.id), ["c2"])
        let request = StubURLProtocol.requests.first
        XCTAssertEqual(URLComponents(url: request!.url!, resolvingAgainstBaseURL: false)?.percentEncodedPath,
                       "/api/mobile/comm/v1/comment/root%2F1/replies")
        XCTAssertEqual(query(request), ["page": "1", "size": "20"])
    }

    // MARK: - 发表 / 删除

    func testCreateCommentBodyWithoutParentId() {
        StubURLProtocol.handler = { _ in
            .json(communityEnvelope(data: communityCommentDTO("c-new")))
        }

        let comment = waitCreateComment(content: "  你好  ", parentId: nil)

        XCTAssertEqual(comment?.id, "c-new")
        let request = StubURLProtocol.requests.first
        XCTAssertEqual(request?.httpMethod, "POST")
        XCTAssertEqual(request?.url?.path, "/api/mobile/comm/v1/comment")
        let body = requestBody(request)
        XCTAssertEqual(body?["postId"] as? String, "post-1")
        XCTAssertEqual(body?["content"] as? String, "你好", "内容去首尾空白后提交")
        XCTAssertNil(body?["parentId"], "一级评论不传 parentId")
    }

    func testCreateCommentBodyWithParentId() {
        StubURLProtocol.handler = { _ in
            .json(communityEnvelope(data: communityCommentDTO("c-reply", rootId: "c-root")))
        }

        _ = waitCreateComment(content: "回复", parentId: "c-root")

        let body = requestBody(StubURLProtocol.requests.first)
        XCTAssertEqual(body?["parentId"] as? String, "c-root")
    }

    func testCreateCommentEmptyContentDoesNotRequest() {
        let expectation = expectation(description: "create")
        var failure: CommunityFailure?
        service.createComment(postId: "post-1", content: "   ", parentId: nil) { result in
            if case let .failure(value) = result { failure = value }
            expectation.fulfill()
        }
        wait(for: [expectation], timeout: 3)

        XCTAssertEqual(failure, .invalidArgument)
        XCTAssertTrue(StubURLProtocol.requests.isEmpty, "空内容本地拦截，不发请求")
    }

    func testDeleteCommentUsesDeleteMethod() {
        StubURLProtocol.handler = { _ in
            .json(communityEnvelope(data: nil))
        }

        XCTAssertEqual(waitDeleteComment(commentId: "c/1"), true)
        let request = StubURLProtocol.requests.first
        XCTAssertEqual(request?.httpMethod, "DELETE")
        XCTAssertEqual(URLComponents(url: request!.url!, resolvingAgainstBaseURL: false)?.percentEncodedPath,
                       "/api/mobile/comm/v1/comment/c%2F1")
    }

    func testDeleteCommentForbiddenCode() {
        StubURLProtocol.handler = { _ in
            .json(communityEnvelope(data: nil, code: "104002"))
        }
        XCTAssertEqual(waitDeleteCommentFailure(), .forbidden)
    }

    // MARK: - 社群

    func testGroupDetailAndPostsPaths() {
        StubURLProtocol.handler = { _ in
            .json(communityEnvelope(data: communityGroupDTO("group-1")))
        }
        let group = waitGroup(groupId: "group-1")
        XCTAssertEqual(group?.groupId, "group-1")
        XCTAssertEqual(StubURLProtocol.requests.first?.url?.path, "/api/mobile/comm/v1/group/group-1")

        StubURLProtocol.reset()
        TspManager.networkManagerProvider = { makeStubbedNetworkManager() }
        StubURLProtocol.handler = { _ in
            .json(communityEnvelope(data: communityPage([communityPostDTO("p1")], total: 1, page: 0, size: 20)))
        }
        let posts = waitGroupPosts(page: 0)
        XCTAssertEqual(posts?.items.map(\.postId), ["p1"])
        let request = StubURLProtocol.requests.first
        XCTAssertEqual(request?.url?.path, "/api/mobile/comm/v1/group/group-1/posts")
        XCTAssertEqual(query(request), ["page": "0", "size": "20"])
        XCTAssertNil(request?.value(forHTTPHeaderField: "Authorization"), "匿名浏览不带凭证")
    }

    func testGroupNotFoundCode() {
        StubURLProtocol.handler = { _ in
            .json(communityEnvelope(data: nil, code: "104019"))
        }
        let expectation = expectation(description: "group failure")
        var failure: CommunityFailure?
        service.loadGroup(groupId: "group-1") { result in
            if case let .failure(value) = result { failure = value }
            expectation.fulfill()
        }
        wait(for: [expectation], timeout: 3)
        XCTAssertEqual(failure, .notFound)
    }

    func testSuccessWithoutDataIsInvalidResponse() {
        StubURLProtocol.handler = { _ in
            .json(communityEnvelope(data: nil))
        }
        XCTAssertEqual(waitPostDetailFailure(), .invalidResponse)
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

    private func waitCommunityFeed(cursor: String?) -> ExploreCommunityFeedPageViewState? {
        let expectation = expectation(description: "community feed")
        var output: ExploreCommunityFeedPageViewState?
        exploreService.loadCommunityFeed(channelCode: "recommend",
                                         componentId: "feed-1",
                                         releaseId: "release-1",
                                         cursor: cursor,
                                         pageSize: 10) { result in
            if case let .success(page) = result { output = page }
            expectation.fulfill()
        }
        wait(for: [expectation], timeout: 3)
        return output
    }

    private func waitCommunityFeedFailure() -> ExploreFailure? {
        let expectation = expectation(description: "community feed failure")
        var output: ExploreFailure?
        exploreService.loadCommunityFeed(channelCode: "recommend",
                                         componentId: "feed-1",
                                         releaseId: "release-1",
                                         cursor: nil,
                                         pageSize: 10) { result in
            if case let .failure(failure) = result { output = failure }
            expectation.fulfill()
        }
        wait(for: [expectation], timeout: 3)
        return output
    }

    private func waitCommunityGroups(page: Int) -> ExploreCommunityGroupPageViewState? {
        let expectation = expectation(description: "community groups")
        var output: ExploreCommunityGroupPageViewState?
        exploreService.loadCommunityGroups(channelCode: "recommend",
                                           componentId: "group-1",
                                           releaseId: "release-1",
                                           page: page,
                                           size: 10) { result in
            if case let .success(value) = result { output = value }
            expectation.fulfill()
        }
        wait(for: [expectation], timeout: 3)
        return output
    }

    private func waitPostDetail(postId: String = "post-1") -> CommunityPostDetailViewState? {
        let expectation = expectation(description: "post detail")
        var output: CommunityPostDetailViewState?
        service.loadPostDetail(postId: postId) { result in
            if case let .success(value) = result { output = value }
            expectation.fulfill()
        }
        wait(for: [expectation], timeout: 3)
        return output
    }

    private func waitPostDetailFailure() -> CommunityFailure? {
        let expectation = expectation(description: "post detail failure")
        var output: CommunityFailure?
        service.loadPostDetail(postId: "post-1") { result in
            if case let .failure(value) = result { output = value }
            expectation.fulfill()
        }
        wait(for: [expectation], timeout: 3)
        return output
    }

    private func waitReplies(rootId: String, page: Int) -> CommunityReplyPageViewState? {
        let expectation = expectation(description: "replies")
        var output: CommunityReplyPageViewState?
        service.loadReplies(rootId: rootId, page: page, size: 20) { result in
            if case let .success(value) = result { output = value }
            expectation.fulfill()
        }
        wait(for: [expectation], timeout: 3)
        return output
    }

    private func waitCreateComment(content: String, parentId: String?) -> CommunityCommentViewState? {
        let expectation = expectation(description: "create comment")
        var output: CommunityCommentViewState?
        service.createComment(postId: "post-1", content: content, parentId: parentId) { result in
            if case let .success(value) = result { output = value }
            expectation.fulfill()
        }
        wait(for: [expectation], timeout: 3)
        return output
    }

    private func waitDeleteComment(commentId: String) -> Bool {
        let expectation = expectation(description: "delete comment")
        var success = false
        service.deleteComment(commentId: commentId) { result in
            if case .success = result { success = true }
            expectation.fulfill()
        }
        wait(for: [expectation], timeout: 3)
        return success
    }

    private func waitDeleteCommentFailure() -> CommunityFailure? {
        let expectation = expectation(description: "delete comment failure")
        var output: CommunityFailure?
        service.deleteComment(commentId: "c1") { result in
            if case let .failure(value) = result { output = value }
            expectation.fulfill()
        }
        wait(for: [expectation], timeout: 3)
        return output
    }

    private func waitGroup(groupId: String) -> CommunityGroupViewState? {
        let expectation = expectation(description: "group")
        var output: CommunityGroupViewState?
        service.loadGroup(groupId: groupId) { result in
            if case let .success(value) = result { output = value }
            expectation.fulfill()
        }
        wait(for: [expectation], timeout: 3)
        return output
    }

    private func waitGroupPosts(page: Int) -> CommunityGroupPostsViewState? {
        let expectation = expectation(description: "group posts")
        var output: CommunityGroupPostsViewState?
        service.loadGroupPosts(groupId: "group-1", page: page, size: 20) { result in
            if case let .success(value) = result { output = value }
            expectation.fulfill()
        }
        wait(for: [expectation], timeout: 3)
        return output
    }
}
