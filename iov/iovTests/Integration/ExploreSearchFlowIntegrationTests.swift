//
//  ExploreSearchFlowIntegrationTests.swift
//  iovTests
//
//  Created by CR IOS-APP-DSN-CR-031 on 2026/12/11.
//

import XCTest
import Alamofire
import Combine
@testable import iov

/// TC-031-7：真实服务实现全链路（StubURLProtocol → RealExploreService → 搜索页 MVI → 本地历史 / 跳转）。
final class ExploreSearchFlowIntegrationTests: XCTestCase {

    private var defaults: UserDefaults!
    private var suiteName: String!

    override func setUp() {
        super.setUp()
        AuthEnvironment.shared.sessionRepository.clearSession()
        StubURLProtocol.reset()
        TspManager.networkManagerProvider = { makeStubbedNetworkManager() }
        (defaults, suiteName) = makeTemporaryUserDefaults()
    }

    override func tearDown() {
        if let suiteName = suiteName {
            defaults.removePersistentDomain(forName: suiteName)
        }
        TspManager.networkManagerProvider = { NetworkManager.shared }
        StubURLProtocol.reset()
        super.tearDown()
    }

    func testSearchFirstPageAndDomainPaginationFlow() {
        StubURLProtocol.handler = { request in
            let query = Self.query(of: request)
            let postsPage = Int(query["postsPage"] ?? "0") ?? 0
            if postsPage == 0 {
                return .json(exploreEnvelope(data: exploreSearchPayload(
                    keyword: "露营",
                    posts: exploreSearchDomain(items: [
                        exploreSearchPost("p1", images: ["https://cdn.example.com/1.png"], likeCount: 3),
                        exploreSearchPost("p2")
                    ], total: 3, page: 0, size: 10, hasMore: true),
                    users: exploreSearchDomain(items: [exploreSearchUser("u1")], total: 1),
                    topics: exploreSearchDomain(items: [exploreSearchTopic("t1")], total: 1),
                    groups: exploreSearchDomain(items: [exploreSearchGroup("g1")], total: 1),
                    activities: exploreSearchDomain(items: [exploreSearchActivity("a1")], total: 1)
                )))
            }
            return .json(exploreEnvelope(data: exploreSearchPayload(
                keyword: "露营",
                posts: exploreSearchDomain(items: [exploreSearchPost("p2"), exploreSearchPost("p3")],
                                           total: 3, page: 1, size: 10, hasMore: false)
            )))
        }

        let model = CommunitySearchModel()
        let intent = CommunitySearchIntent(model: model,
                                           service: RealExploreService(),
                                           historyStore: ExploreSearchHistoryStore(defaults: defaults,
                                                                                   storageKey: "history"))
        intent.viewOnAppear()
        intent.submit(keyword: "露营")

        XCTAssertTrue(waitUntil { model.contentState == .content && model.domains != nil })
        XCTAssertEqual(model.domains?.posts.items.map(\.id), ["p1", "p2"])
        XCTAssertEqual(model.domains?.posts.items.first?.imageLayout, .single)
        XCTAssertEqual(model.domains?.posts.items.first?.likeCount, 3)
        XCTAssertEqual(model.domains?.users.items.first?.id, "u1")
        XCTAssertEqual(model.domains?.topics.items.first?.id, "t1")
        XCTAssertEqual(model.domains?.groups.items.first?.id, "g1")
        XCTAssertEqual(model.domains?.activities.items.first?.id, "a1")
        XCTAssertEqual(model.history, ["露营"])

        intent.selectTab(.posts)
        intent.loadMore()

        XCTAssertTrue(waitUntil { model.domains?.posts.items.count == 3 })
        XCTAssertEqual(model.domains?.posts.items.map(\.id), ["p1", "p2", "p3"])
        XCTAssertFalse(model.domains?.posts.hasMore ?? true)
        XCTAssertEqual(StubURLProtocol.requests.count, 2)
    }

    func testUnavailableDomainsAndEmptyStateFlow() {
        StubURLProtocol.handler = { _ in
            .json(exploreEnvelope(data: exploreSearchPayload(
                keyword: "露营",
                posts: exploreSearchDomain(items: [], total: 0, unavailable: true),
                users: exploreSearchDomain(items: [exploreSearchUser("u1")], total: 1)
            )))
        }

        let model = CommunitySearchModel()
        let intent = CommunitySearchIntent(model: model,
                                           service: RealExploreService(),
                                           historyStore: ExploreSearchHistoryStore(defaults: defaults,
                                                                                   storageKey: "history"))
        intent.submit(keyword: "露营")

        XCTAssertTrue(waitUntil { model.contentState == .content })
        XCTAssertTrue(model.domains?.posts.unavailable ?? false)
        XCTAssertEqual(model.domains?.users.items.count, 1)
        XCTAssertFalse(model.domains?.showsEmptyContent ?? true)
    }

    func testWholePageFailureIsRetryable() {
        StubURLProtocol.handler = { _ in
            .json(exploreEnvelope(data: nil, code: "105016"))
        }

        let model = CommunitySearchModel()
        let intent = CommunitySearchIntent(model: model,
                                           service: RealExploreService(),
                                           historyStore: ExploreSearchHistoryStore(defaults: defaults,
                                                                                   storageKey: "history"))
        intent.submit(keyword: "露营")

        XCTAssertTrue(waitUntil { model.contentState == .error(.serviceUnavailable) })
        XCTAssertNil(model.domains)
    }

    func testResultTapRoutesToDetailScreens() {
        let model = CommunitySearchModel()
        let intent = CommunitySearchIntent(model: model,
                                           service: RealExploreService(),
                                           historyStore: ExploreSearchHistoryStore(defaults: defaults,
                                                                                   storageKey: "history"))
        var routes: [CommunitySearchRouter.ScreenType] = []
        let cancellable = model.routerSubject.screen.sink { routes.append($0) }

        intent.onTapResult(target: .post(postId: "p1"))
        intent.onTapResult(target: .group(groupId: "g1"))
        intent.onTapResult(target: .activity(activityId: "a1"))

        XCTAssertEqual(routes, [
            .communityPost(postId: "p1"),
            .communityGroup(groupId: "g1"),
            .activity(activityId: "a1")
        ])
        cancellable.cancel()
    }

    // MARK: - 辅助

    private static func query(of request: URLRequest) -> [String: String] {
        let components = URLComponents(url: request.url!, resolvingAgainstBaseURL: false)
        return Dictionary(uniqueKeysWithValues: (components?.queryItems ?? []).map { ($0.name, $0.value ?? "") })
    }

    private func waitUntil(_ condition: @escaping () -> Bool, timeout: TimeInterval = 5) -> Bool {
        let deadline = Date().addingTimeInterval(timeout)
        while Date() < deadline {
            if condition() { return true }
            RunLoop.current.run(until: Date().addingTimeInterval(0.02))
        }
        return condition()
    }
}
