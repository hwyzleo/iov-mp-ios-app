//
//  MyFollowListModelIntentTests.swift
//  iovTests
//
//  Created by CR IOS-APP-DSN-CR-034 on 2026/12/12.
//

import XCTest
import Combine
@testable import iov

/// §42.8：我的关注 / 我的粉丝列表 MVI（分页 + 行内回关 / 取关局部刷新）。
final class MyFollowListModelIntentTests: XCTestCase {

    private var service: FakeCommunityService!

    override func setUp() {
        super.setUp()
        service = FakeCommunityService()
    }


    // MARK: - 我的关注

    func testFollowingFirstPageUsesCurrentUser() {
        let harness = makeFollowing()
        service.followingResults = [.success(commFollowPageState(userId: "me",
                                                                 items: [commUserRefState("u-1", followed: true),
                                                                         commUserRefState("u-2", followed: true)],
                                                                 total: 2,
                                                                 page: 0,
                                                                 size: 20,
                                                                 hasMore: false))]

        harness.intent.viewOnAppear()

        XCTAssertEqual(service.followingCalls, [.init(userId: "me", page: 0, size: 20)])
        XCTAssertEqual(harness.model.contentState, .content)
        XCTAssertEqual(harness.model.items.map(\.userId), ["u-1", "u-2"])
    }

    func testFollowingRunsOnlyOnce() {
        let harness = makeFollowing()
        service.followingResults = [.success(commFollowPageState(userId: "me", items: [commUserRefState("u-1")]))]

        harness.intent.viewOnAppear()
        harness.intent.viewOnAppear()

        XCTAssertEqual(service.followingCalls.count, 1)
    }

    func testFollowingWithoutUserIdInterceptsLocally() {
        let harness = makeFollowing(userId: "  ")

        harness.intent.viewOnAppear()

        XCTAssertTrue(service.followingCalls.isEmpty, "缺 userId 零请求")
        XCTAssertEqual(harness.model.contentState, .error(.unauthorized))
        XCTAssertEqual(harness.sessionExpiryCount, 1)
    }

    func testFollowingPaginationAppendsAndDeduplicates() {
        let harness = makeFollowing()
        service.followingResults = [.success(commFollowPageState(userId: "me",
                                                                 items: [commUserRefState("u-1"), commUserRefState("u-2")],
                                                                 total: 3,
                                                                 page: 0,
                                                                 size: 2,
                                                                 hasMore: true)),
                                    .success(commFollowPageState(userId: "me",
                                                                 items: [commUserRefState("u-2"), commUserRefState("u-3")],
                                                                 total: 3,
                                                                 page: 1,
                                                                 size: 2,
                                                                 hasMore: false))]
        harness.intent.viewOnAppear()

        harness.intent.onLoadMore()

        XCTAssertEqual(service.followingCalls.map(\.page), [0, 1])
        XCTAssertEqual(harness.model.items.map(\.userId), ["u-1", "u-2", "u-3"])
        XCTAssertFalse(harness.model.hasMore)
    }

    func testFollowingLoadMoreSkippedWithoutMore() {
        let harness = makeFollowing()
        service.followingResults = [.success(commFollowPageState(userId: "me", items: [commUserRefState("u-1")], hasMore: false))]
        harness.intent.viewOnAppear()

        harness.intent.onLoadMore()

        XCTAssertEqual(service.followingCalls.count, 1)
    }

    func testFollowingUnfollowRemovesRow() {
        let harness = makeFollowing()
        service.followingResults = [.success(commFollowPageState(userId: "me",
                                                                 items: [commUserRefState("u-1", followed: true),
                                                                         commUserRefState("u-2", followed: true)]))]
        harness.intent.viewOnAppear()
        service.followResults = [.success(CommunityFollowResultViewState(followed: false, followerCount: 3))]

        harness.intent.onTapUnfollow("u-1")

        XCTAssertEqual(service.followCalls, [.init(targetUserId: "u-1", follow: false)])
        XCTAssertEqual(harness.model.items.map(\.userId), ["u-2"], "取关后不再属于「我的关注」")
    }

    func testFollowingFollowUpdatesRowInPlace() {
        let harness = makeFollowing()
        service.followingResults = [.success(commFollowPageState(userId: "me",
                                                                 items: [commUserRefState("u-1", followed: false)]))]
        harness.intent.viewOnAppear()
        service.followResults = [.success(CommunityFollowResultViewState(followed: true, followerCount: 4))]

        harness.intent.onTapFollow("u-1")

        XCTAssertEqual(harness.model.items.map(\.followed), [true], "回关只回写该行")
        XCTAssertEqual(harness.model.items.map(\.userId), ["u-1"], "行保留，不整页重载")
    }

    func testFollowingOperationInFlightIsDeduplicated() {
        let harness = makeFollowing()
        service.followingResults = [.success(commFollowPageState(userId: "me",
                                                                 items: [commUserRefState("u-1", followed: true)]))]
        harness.intent.viewOnAppear()
        service.defersFollowCompletion = true
        service.followResults = [.success(CommunityFollowResultViewState(followed: false, followerCount: 0))]

        harness.intent.onTapUnfollow("u-1")
        harness.intent.onTapUnfollow("u-1")

        XCTAssertEqual(service.followCalls.count, 1, "在途时同一用户不重复请求")
        XCTAssertEqual(harness.model.operatingUserId, "u-1")

        service.flushFollow()

        XCTAssertNil(harness.model.operatingUserId)
        XCTAssertTrue(harness.model.items.isEmpty)
    }

    func testFollowingFailureShowsBannerAndKeepsRow() {
        let harness = makeFollowing()
        service.followingResults = [.success(commFollowPageState(userId: "me",
                                                                 items: [commUserRefState("u-1", followed: true)]))]
        harness.intent.viewOnAppear()
        service.followResults = [.failure(.serviceUnavailable)]

        harness.intent.onTapUnfollow("u-1")

        XCTAssertEqual(harness.model.bannerError, .serviceUnavailable)
        XCTAssertEqual(harness.model.items.map(\.userId), ["u-1"], "失败不移除行")
    }

    func testFollowingUnauthorizedOnUnfollowTriggersSessionExpiry() {
        let harness = makeFollowing()
        service.followingResults = [.success(commFollowPageState(userId: "me",
                                                                 items: [commUserRefState("u-1", followed: true)]))]
        harness.intent.viewOnAppear()
        service.followResults = [.failure(.unauthorized)]

        harness.intent.onTapUnfollow("u-1")

        XCTAssertEqual(harness.sessionExpiryCount, 1)
    }

    func testFollowingTapUserRoutesToProfile() {
        let harness = makeFollowing()

        harness.intent.onTapUser(" u-1 ")
        harness.intent.onTapUser("   ")

        XCTAssertEqual(harness.routes.value, [.userProfile(userId: "u-1")])
    }

    func testFollowingFailureStateOnFirstPage() {
        let harness = makeFollowing()
        service.followingResults = [.failure(.network)]

        harness.intent.viewOnAppear()

        XCTAssertEqual(harness.model.contentState, .error(.network))
    }

    func testFollowingDismissBanner() {
        let harness = makeFollowing()
        service.followingResults = [.success(commFollowPageState(userId: "me",
                                                                 items: [commUserRefState("u-1", followed: true)])),
                                    .failure(.network)]
        harness.intent.viewOnAppear()
        harness.intent.onTapUnfollow("u-1")
        XCTAssertNotNil(harness.model.bannerError)

        harness.intent.onDismissBanner()

        XCTAssertNil(harness.model.bannerError)
    }

    // MARK: - 我的粉丝

    func testFollowersFirstPageUsesFollowersEndpoint() {
        let harness = makeFollowers()
        service.followersResults = [.success(commFollowPageState(userId: "me",
                                                                 items: [commUserRefState("u-1", followed: false),
                                                                         commUserRefState("u-2", followed: true)]))]

        harness.intent.viewOnAppear()

        XCTAssertEqual(service.followersCalls, [.init(userId: "me", page: 0, size: 20)])
        XCTAssertTrue(service.followingCalls.isEmpty, "粉丝列表不得误用关注端点")
        XCTAssertEqual(harness.model.items.map(\.followed), [false, true])
    }

    func testFollowersFollowBackUpdatesRowInPlace() {
        let harness = makeFollowers()
        service.followersResults = [.success(commFollowPageState(userId: "me",
                                                                 items: [commUserRefState("u-1", followed: false)]))]
        harness.intent.viewOnAppear()
        service.followResults = [.success(CommunityFollowResultViewState(followed: true, followerCount: 5))]

        harness.intent.onTapFollow("u-1")

        XCTAssertEqual(service.followCalls, [.init(targetUserId: "u-1", follow: true)])
        XCTAssertEqual(harness.model.items.map(\.followed), [true], "回关成功回写该行")
        XCTAssertEqual(harness.model.items.count, 1, "粉丝关系未变，行保留")
    }

    func testFollowersUnfollowKeepsRowAndRevertsButton() {
        let harness = makeFollowers()
        service.followersResults = [.success(commFollowPageState(userId: "me",
                                                                 items: [commUserRefState("u-1", followed: true)]))]
        harness.intent.viewOnAppear()
        service.followResults = [.success(CommunityFollowResultViewState(followed: false, followerCount: 4))]

        harness.intent.onTapUnfollow("u-1")

        XCTAssertEqual(service.followCalls, [.init(targetUserId: "u-1", follow: false)])
        XCTAssertEqual(harness.model.items.map(\.followed), [false], "取关后回退为「回关」")
        XCTAssertEqual(harness.model.items.count, 1, "粉丝列表不从列表移除")
    }

    func testFollowersPaginationAppendsAndDeduplicates() {
        let harness = makeFollowers()
        service.followersResults = [.success(commFollowPageState(userId: "me",
                                                                 items: [commUserRefState("u-1")],
                                                                 total: 2,
                                                                 page: 0,
                                                                 size: 1,
                                                                 hasMore: true)),
                                    .success(commFollowPageState(userId: "me",
                                                                 items: [commUserRefState("u-1"), commUserRefState("u-2")],
                                                                 total: 2,
                                                                 page: 1,
                                                                 size: 1,
                                                                 hasMore: false))]
        harness.intent.viewOnAppear()

        harness.intent.onLoadMore()

        XCTAssertEqual(service.followersCalls.map(\.page), [0, 1])
        XCTAssertEqual(harness.model.items.map(\.userId), ["u-1", "u-2"])
    }

    func testFollowersWithoutUserIdInterceptsLocally() {
        let harness = makeFollowers(userId: "")

        harness.intent.viewOnAppear()

        XCTAssertTrue(service.followersCalls.isEmpty)
        XCTAssertEqual(harness.model.contentState, .error(.unauthorized))
        XCTAssertEqual(harness.sessionExpiryCount, 1)
    }

    func testFollowersTapUserRoutesToProfile() {
        let harness = makeFollowers()

        harness.intent.onTapUser("u-9")

        XCTAssertEqual(harness.routes.value, [.userProfile(userId: "u-9")])
    }

    // MARK: - 列表卡作者点击（路由落点）

    func testCommunityModelRoutesAuthorToUserProfile() {
        let model = CommunityModel()
        var routedUserId: String?
        let cancellable = model.routerSubject.screen.sink { screen in
            if case let .userProfile(userId) = screen { routedUserId = userId }
        }
        cancellables.append(cancellable)

        model.routeToUserProfile(userId: " u-1 ")
        model.routeToUserProfile(userId: "   ")

        XCTAssertEqual(routedUserId, "u-1", "社区流卡片作者点击进入他人主页（空 userId 忽略）")
    }

    func testCommunityGroupModelRoutesAuthorToUserProfile() {
        let model = CommunityGroupModel()
        var routedUserId: String?
        let cancellable = model.routerSubject.screen.sink { screen in
            if case let .userProfile(userId) = screen { routedUserId = userId }
        }
        cancellables.append(cancellable)

        model.routeToUserProfile(userId: "u-2")

        XCTAssertEqual(routedUserId, "u-2", "群帖子卡作者点击进入他人主页")
    }

    // MARK: - 社区流卡片关注（Intent + Model 局部回写）

    func testCommunityFeedCardFollowUpdatesItemInPlace() {
        let model = CommunityModel()
        model.applyPage(communityFeedPage(followed: false))
        let intent = CommunityIntent(model: model,
                                     service: FakeExploreService(),
                                     communityService: service)
        service.followResults = [.success(CommunityFollowResultViewState(followed: true, followerCount: 5))]

        intent.onTapFollow(userId: " u1 ")

        XCTAssertEqual(service.followCalls, [.init(targetUserId: "u1", follow: true)])
        XCTAssertEqual(model.page?.communityFeed(componentId: "c1")?.items.first?.followed, true)
        XCTAssertFalse(model.followingUserIds.contains("u1"))
        XCTAssertNil(model.followError)
    }

    func testCommunityFeedCardUnfollowUsesCurrentState() {
        let model = CommunityModel()
        model.applyPage(communityFeedPage(followed: true))
        let intent = CommunityIntent(model: model,
                                     service: FakeExploreService(),
                                     communityService: service)
        service.followResults = [.success(CommunityFollowResultViewState(followed: false, followerCount: 1))]

        intent.onTapFollow(userId: "u1")

        XCTAssertEqual(service.followCalls, [.init(targetUserId: "u1", follow: false)], "已关注状态点击走取关")
        XCTAssertEqual(model.page?.communityFeed(componentId: "c1")?.items.first?.followed, false)
    }

    func testCommunityFeedCardFollowInFlightIsDeduplicated() {
        let model = CommunityModel()
        model.applyPage(communityFeedPage(followed: false))
        let intent = CommunityIntent(model: model,
                                     service: FakeExploreService(),
                                     communityService: service)
        service.defersFollowCompletion = true
        service.followResults = [.success(CommunityFollowResultViewState(followed: true, followerCount: 5))]

        intent.onTapFollow(userId: "u1")
        intent.onTapFollow(userId: "u1")

        XCTAssertEqual(service.followCalls.count, 1)
        XCTAssertTrue(model.followingUserIds.contains("u1"))

        service.flushFollow()

        XCTAssertFalse(model.followingUserIds.contains("u1"))
        XCTAssertEqual(model.page?.communityFeed(componentId: "c1")?.items.first?.followed, true)
    }

    func testCommunityFeedCardFollowFailureKeepsStateAndSetsError() {
        let model = CommunityModel()
        model.applyPage(communityFeedPage(followed: false))
        let intent = CommunityIntent(model: model,
                                     service: FakeExploreService(),
                                     communityService: service)
        service.followResults = [.failure(.serviceUnavailable)]

        intent.onTapFollow(userId: "u1")

        XCTAssertEqual(model.followError, .serviceUnavailable)
        XCTAssertEqual(model.page?.communityFeed(componentId: "c1")?.items.first?.followed, false)

        intent.dismissFollowError()
        XCTAssertNil(model.followError)
    }

    private func communityFeedPage(followed: Bool?) -> ExplorePageViewState {
        let post = ExplorePostItemViewState(id: "p1",
                                            postId: "p1",
                                            userId: "u1",
                                            authorName: "车友",
                                            authorAvatarURL: nil,
                                            content: "正文",
                                            cover: nil,
                                            images: [],
                                            imageCount: 0,
                                            imageLayout: nil,
                                            topics: [],
                                            groupId: nil,
                                            viewCount: nil,
                                            likeCount: nil,
                                            commentCount: nil,
                                            createdAt: nil,
                                            target: .post(postId: "p1"),
                                            followed: followed)
        return makePageState(components: [
            ExploreComponentViewState(id: "c1",
                                      sortNo: 1,
                                      title: nil,
                                      content: .communityFeed(ExploreCommunityFeedComponentViewState(
                                        sort: nil,
                                        items: [post],
                                        hasMore: false,
                                        nextCursor: nil)))
        ])
    }

    // MARK: - Harness

    private struct FollowingHarness {
        let model: MyFollowingModel
        let intent: MyFollowingIntent
        let routes: Box<[MyFollowingRouter.ScreenType]>
        let sessionExpiry: Box<Int>

        var sessionExpiryCount: Int { sessionExpiry.value }
    }

    private struct FollowersHarness {
        let model: MyFollowersModel
        let intent: MyFollowersIntent
        let routes: Box<[MyFollowersRouter.ScreenType]>
        let sessionExpiry: Box<Int>

        var sessionExpiryCount: Int { sessionExpiry.value }
    }

    private final class Box<T> {
        var value: T
        init(_ value: T) { self.value = value }
    }

    private var cancellables: [AnyCancellable] = []

    private func makeFollowing(userId: String? = "me") -> FollowingHarness {
        let model = MyFollowingModel()
        let routes = Box<[MyFollowingRouter.ScreenType]>([])
        let expiry = Box<Int>(0)
        let intent = MyFollowingIntent(model: model,
                                       service: service,
                                       userIdProvider: { userId },
                                       sessionExpiryHandler: { expiry.value += 1 })
        let cancellable = model.routerSubject.screen.sink { routes.value.append($0) }
        cancellables.append(cancellable)
        return FollowingHarness(model: model, intent: intent, routes: routes, sessionExpiry: expiry)
    }

    private func makeFollowers(userId: String? = "me") -> FollowersHarness {
        let model = MyFollowersModel()
        let routes = Box<[MyFollowersRouter.ScreenType]>([])
        let expiry = Box<Int>(0)
        let intent = MyFollowersIntent(model: model,
                                       service: service,
                                       userIdProvider: { userId },
                                       sessionExpiryHandler: { expiry.value += 1 })
        let cancellable = model.routerSubject.screen.sink { routes.value.append($0) }
        cancellables.append(cancellable)
        return FollowersHarness(model: model, intent: intent, routes: routes, sessionExpiry: expiry)
    }

    override func tearDown() {
        cancellables.forEach { $0.cancel() }
        cancellables = []
        service = nil
        super.tearDown()
    }

    // MARK: - 社区流作者关注态兜底解析（CR-034）

    func testCommunityFeedResolvesAuthorFollowStateForLoggedInViewer() {
        let model = CommunityModel()
        let explore = FakeExploreService()
        let cache = CommunityFollowStateCache()
        let intent = CommunityIntent(model: model,
                                     service: explore,
                                     communityService: service,
                                     viewerProvider: { "me" },
                                     followStateCache: cache)
        service.profileResults = [.success(commUserProfileState(userId: "u1", followed: true))]
        explore.enqueueChannels(.success([makeChannelState("a")]))
        explore.enqueuePage(.success(.loaded(page: communityFeedPage(followed: nil), etag: nil)))

        intent.viewOnAppear()

        XCTAssertEqual(service.profileCalls, ["u1"], "CMS 信息流不含关注态：按作者解析一次")
        XCTAssertEqual(model.page?.communityFeed(componentId: "c1")?.items.first?.followed, true)
        XCTAssertEqual(cache.followed(userId: "u1", viewerId: "me"), true, "解析结果写入会话缓存")
    }

    func testCommunityFeedAnonymousMarksAuthorsAsNotFollowedWithoutRequests() {
        let model = CommunityModel()
        let explore = FakeExploreService()
        let intent = CommunityIntent(model: model,
                                     service: explore,
                                     communityService: service,
                                     viewerProvider: { nil },
                                     followStateCache: CommunityFollowStateCache())
        explore.enqueueChannels(.success([makeChannelState("a")]))
        explore.enqueuePage(.success(.loaded(page: communityFeedPage(followed: nil), etag: nil)))

        intent.viewOnAppear()

        XCTAssertTrue(service.profileCalls.isEmpty, "匿名零请求")
        XCTAssertEqual(model.page?.communityFeed(componentId: "c1")?.items.first?.followed, false,
                       "匿名未关注是确定事实 → 展示「关注」按钮（点击进登录门禁）")
    }

    func testCommunityFeedInvisibleAuthorStaysUnknown() {
        let model = CommunityModel()
        let explore = FakeExploreService()
        let intent = CommunityIntent(model: model,
                                     service: explore,
                                     communityService: service,
                                     viewerProvider: { "me" },
                                     followStateCache: CommunityFollowStateCache())
        service.profileResults = [.success(.invisible(userId: "u1"))]
        explore.enqueueChannels(.success([makeChannelState("a")]))
        explore.enqueuePage(.success(.loaded(page: communityFeedPage(followed: nil), etag: nil)))

        intent.viewOnAppear()

        XCTAssertEqual(service.profileCalls, ["u1"])
        XCTAssertNil(model.page?.communityFeed(componentId: "c1")?.items.first?.followed,
                     "主页不可见 / 解析失败保持未知，不渲染按钮、不猜测")
    }
}
