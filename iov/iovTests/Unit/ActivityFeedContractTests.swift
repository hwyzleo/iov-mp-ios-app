//
//  ActivityFeedContractTests.swift
//  iovTests
//
//  Created by CR IOS-APP-DSN-CR-030 on 2026/12/10.
//

import XCTest
import Alamofire
@testable import iov

/// CR-030 / 设计 §38.4～38.5：活动列表接口契约（method / path / query / 业务码）
/// 与「首页 ACTIVITY_FEED → 翻页」端到端链路（网络替身，不依赖真实 CMS）。
final class ActivityFeedContractTests: XCTestCase {

    private var service: RealExploreService!

    override func setUp() {
        super.setUp()
        AuthEnvironment.shared.sessionRepository.clearSession()
        StubURLProtocol.reset()
        service = RealExploreService(api: makeStubbedDependencies().exploreAPI)
    }

    override func tearDown() {
        StubURLProtocol.reset()
        service = nil
        super.tearDown()
    }

    // MARK: - 请求契约

    func testActivityFeedSendsPageBasedQueryWithoutCursor() {
        StubURLProtocol.handler = { _ in
            .json(exploreEnvelope(data: [
                "releaseId": "release-1",
                "componentId": "activity-1",
                "items": [exploreActivityItem("act-2",
                                              likeCount: 3,
                                              commentCount: 1,
                                              interactionsUnavailable: false)],
                "total": 25,
                "page": 1,
                "size": 12,
                "hasMore": true
            ]))
        }

        let page = waitActivityFeed(page: 1, size: 12)

        XCTAssertEqual(page?.items.map(\.id), ["act-2"])
        XCTAssertEqual(page?.items.first?.likeCount, 3)
        XCTAssertEqual(page?.items.first?.commentCount, 1)
        XCTAssertTrue(page?.hasMore ?? false)

        let request = StubURLProtocol.requests.first
        XCTAssertEqual(request?.httpMethod, "GET")
        XCTAssertEqual(request?.url?.path, "/api/mobile/explore/v1/activity-feed")
        let components = URLComponents(url: request!.url!, resolvingAgainstBaseURL: false)
        let query = Dictionary(uniqueKeysWithValues: (components?.queryItems ?? []).map { ($0.name, $0.value ?? "") })
        XCTAssertEqual(query, [
            "channelCode": "activity",
            "componentId": "activity-1",
            "releaseId": "release-1",
            "page": "1",
            "size": "12"
        ])
        XCTAssertNil(query["cursor"], "活动列表是页码物理分页，不得携带游标")
    }

    func testActivityFeedNegativePageIsClampedToZero() {
        StubURLProtocol.handler = { _ in
            .json(exploreEnvelope(data: [
                "releaseId": "release-1",
                "componentId": "activity-1",
                "items": [],
                "total": 0,
                "page": 0,
                "size": 10,
                "hasMore": false
            ]))
        }

        _ = waitActivityFeed(page: -3, size: 0)

        let components = URLComponents(url: StubURLProtocol.requests.first!.url!, resolvingAgainstBaseURL: false)
        let query = Dictionary(uniqueKeysWithValues: (components?.queryItems ?? []).map { ($0.name, $0.value ?? "") })
        XCTAssertEqual(query["page"], "0")
        XCTAssertEqual(query["size"], "1", "size 必须为正数（服务端 105009 兜底）")
    }

    // MARK: - 业务码

    func testActivityFeedReleaseChangedMapsToReleaseChanged() {
        StubURLProtocol.handler = { _ in
            .json(exploreEnvelope(data: nil, code: "105017"))
        }
        XCTAssertEqual(waitActivityFeedFailure(), .releaseChanged)
    }

    func testActivityFeedInvalidComponentMapsToInvalidArgument() {
        StubURLProtocol.handler = { _ in
            .json(exploreEnvelope(data: nil, code: "105009"))
        }
        XCTAssertEqual(waitActivityFeedFailure(), .invalidArgument)
    }

    func testActivityFeedServiceUnavailableMapsToServiceUnavailable() {
        StubURLProtocol.handler = { _ in
            .json(exploreEnvelope(data: nil, code: "105016"))
        }
        XCTAssertEqual(waitActivityFeedFailure(), .serviceUnavailable)
    }

    func testActivityFeedSuccessWithoutDataIsInvalidResponse() {
        StubURLProtocol.handler = { _ in
            .json(exploreEnvelope(data: nil))
        }
        XCTAssertEqual(waitActivityFeedFailure(), .invalidResponse)
    }

    func testActivityFeedResponseComponentMismatchIsRejected() {
        StubURLProtocol.handler = { _ in
            .json(exploreEnvelope(data: [
                "releaseId": "release-1",
                "componentId": "activity-9",
                "items": [],
                "total": 0,
                "page": 0,
                "size": 10,
                "hasMore": false
            ]))
        }
        XCTAssertEqual(waitActivityFeedFailure(), .invalidArgument)
    }

    // MARK: - 端到端（首页组件 → 翻页）

    func testActivityFeedFirstScreenAndLoadMoreFlow() {
        StubURLProtocol.handler = { request in
            let path = request.url?.path ?? ""
            if path.hasSuffix("/channels") {
                return .json(exploreEnvelope(data: [exploreChannel("activity", "活动")]))
            }
            if path.hasSuffix("/pages/current") {
                return .json(exploreEnvelope(data: explorePage(
                    channelCode: "activity",
                    components: [exploreActivityFeedComponent("activity-1",
                                                              columns: 2,
                                                              maxItems: 10,
                                                              items: [exploreActivityItem("act-1")],
                                                              total: 3,
                                                              page: 0,
                                                              size: 10,
                                                              hasMore: true)]
                )))
            }
            if path.hasSuffix("/activity-feed") {
                return .json(exploreEnvelope(data: [
                    "releaseId": "release-1",
                    "componentId": "activity-1",
                    "items": [exploreActivityItem("act-1"), exploreActivityItem("act-2")],
                    "total": 3,
                    "page": 1,
                    "size": 10,
                    "hasMore": true
                ]))
            }
            return .json(Data(), status: 404)
        }

        let model = CommunityModel()
        let intent = CommunityIntent(model: model,
                                     service: service,
                                     communityService: RealCommunityService(api: makeStubbedDependencies().communityAPI))
        intent.viewOnAppear()
        waitUntil(timeout: 5, description: "activity feed first screen") {
            if case .content = model.contentState { return true }
            return false
        }
        XCTAssertEqual(model.page?.activityFeed(componentId: "activity-1")?.items.map(\.id), ["act-1"])

        intent.loadMore(componentId: "activity-1")
        waitUntil(timeout: 5, description: "activity feed appended") {
            model.page?.activityFeed(componentId: "activity-1")?.items.count == 2
        }
        let feed = model.page?.activityFeed(componentId: "activity-1")
        XCTAssertEqual(feed?.items.map(\.id), ["act-1", "act-2"], "按 activityId 去重")
        XCTAssertEqual(feed?.page, 1)
        XCTAssertEqual(feed?.size, 10)
        XCTAssertTrue(feed?.hasMore ?? false)

        let feedRequests = StubURLProtocol.requests.filter { $0.url?.path.hasSuffix("/activity-feed") == true }
        XCTAssertEqual(feedRequests.count, 1)
        let components = URLComponents(url: feedRequests[0].url!, resolvingAgainstBaseURL: false)
        let query = Dictionary(uniqueKeysWithValues: (components?.queryItems ?? []).map { ($0.name, $0.value ?? "") })
        XCTAssertEqual(query["page"], "1")
        XCTAssertEqual(query["size"], "10", "页大小沿用组件首屏 size")
        XCTAssertEqual(query["releaseId"], "release-1")
    }

    func testActivityFeedEmptyFirstScreenRendersEmptyWithoutRequest() {
        StubURLProtocol.handler = { request in
            let path = request.url?.path ?? ""
            if path.hasSuffix("/channels") {
                return .json(exploreEnvelope(data: [exploreChannel("activity", "活动")]))
            }
            if path.hasSuffix("/pages/current") {
                return .json(exploreEnvelope(data: explorePage(
                    channelCode: "activity",
                    components: [exploreActivityFeedComponent("activity-1",
                                                              items: [],
                                                              total: 0,
                                                              page: 0,
                                                              size: 10,
                                                              hasMore: false)]
                )))
            }
            return .json(Data(), status: 404)
        }

        let model = CommunityModel()
        let intent = CommunityIntent(model: model,
                                     service: service,
                                     communityService: RealCommunityService(api: makeStubbedDependencies().communityAPI))
        intent.viewOnAppear()
        waitUntil(timeout: 5, description: "empty activity feed") {
            if case .content = model.contentState { return true }
            return false
        }
        XCTAssertEqual(model.page?.activityFeed(componentId: "activity-1")?.items.count, 0)

        intent.loadMore(componentId: "activity-1")
        let feedRequests = StubURLProtocol.requests.filter { $0.url?.path.hasSuffix("/activity-feed") == true }
        XCTAssertTrue(feedRequests.isEmpty, "空列表 hasMore=false 时不得发起翻页请求")
    }

    // MARK: - 等待辅助

    private func waitActivityFeed(page: Int, size: Int) -> ExploreActivityFeedPageViewState? {
        let expectation = expectation(description: "activity feed")
        var output: ExploreActivityFeedPageViewState?
        service.loadActivityFeed(channelCode: "activity",
                                 componentId: "activity-1",
                                 releaseId: "release-1",
                                 page: page,
                                 size: size) { result in
            if case let .success(value) = result { output = value }
            expectation.fulfill()
        }
        wait(for: [expectation], timeout: 3)
        return output
    }

    private func waitActivityFeedFailure() -> ExploreFailure? {
        let expectation = expectation(description: "activity feed failure")
        var output: ExploreFailure?
        service.loadActivityFeed(channelCode: "activity",
                                 componentId: "activity-1",
                                 releaseId: "release-1",
                                 page: 1,
                                 size: 10) { result in
            if case let .failure(failure) = result { output = failure }
            expectation.fulfill()
        }
        wait(for: [expectation], timeout: 3)
        return output
    }
}
