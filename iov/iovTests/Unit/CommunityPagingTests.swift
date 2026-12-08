//
//  CommunityPagingTests.swift
//  iovTests
//
//  Created by CR IOS-APP-DSN-CR-026 on 2026/12/08.
//

import XCTest
import Combine
@testable import iov

/// §34.5：社区流（游标）/ 社群宫格（物理分页）上下文隔离、追加去重、releaseId 变化重载。
final class CommunityPagingTests: XCTestCase {

    private var model: CommunityModel!
    private var service: FakeExploreService!
    private var intent: CommunityIntent!
    private var routeCancellable: AnyCancellable?

    override func setUp() {
        super.setUp()
        model = CommunityModel()
        service = FakeExploreService()
        intent = CommunityIntent(model: model, service: service)
        routeCancellable = model.routerSubject.screen.sink { _ in }
    }

    override func tearDown() {
        routeCancellable?.cancel()
        routeCancellable = nil
        intent = nil
        service = nil
        model = nil
        super.tearDown()
    }

    // MARK: - 规则

    func testPagingRule() {
        XCTAssertTrue(CommunityPagingRule.hasMore(total: 30, page: 0, size: 10, current: 10))
        XCTAssertTrue(CommunityPagingRule.hasMore(total: 30, page: 1, size: 10, current: 10))
        XCTAssertFalse(CommunityPagingRule.hasMore(total: 30, page: 2, size: 10, current: 10))
        XCTAssertFalse(CommunityPagingRule.hasMore(total: 5, page: 0, size: 0, current: 5))
        XCTAssertFalse(CommunityPagingRule.hasMore(total: 0, page: 0, size: 10, current: 0))
    }

    // MARK: - 追加去重

    func testApplyCommunityFeedPageDeduplicatesByPostId() {
        model.applyPage(makePageState(components: [communityFeedComponentState("feed-1",
                                                                               items: [communityPostState("p1")],
                                                                               hasMore: true,
                                                                               nextCursor: "c1")]))

        model.applyCommunityFeedPage(ExploreCommunityFeedPageViewState(releaseId: "release-1",
                                                                       componentId: "feed-1",
                                                                       sort: "latest",
                                                                       items: [communityPostState("p1"),
                                                                               communityPostState("p2")],
                                                                       hasMore: true,
                                                                       nextCursor: "c2"))

        guard case let .communityFeed(feed) = model.page?.components.first?.content else {
            return XCTFail("expected community feed")
        }
        XCTAssertEqual(feed.items.map(\.id), ["p1", "p2"])
        XCTAssertEqual(feed.nextCursor, "c2")
        XCTAssertTrue(feed.hasMore)
    }

    func testApplyCommunityGroupPageUpdatesPaginationMeta() {
        model.applyPage(makePageState(components: [communityGroupComponentState("group-1",
                                                                                items: [communityGroupItemState("g1")],
                                                                                total: 30,
                                                                                page: 0,
                                                                                size: 10,
                                                                                hasMore: true)]))

        model.applyCommunityGroupPage(ExploreCommunityGroupPageViewState(releaseId: "release-1",
                                                                         componentId: "group-1",
                                                                         items: [communityGroupItemState("g1"),
                                                                                 communityGroupItemState("g2")],
                                                                         total: 30,
                                                                         page: 1,
                                                                         size: 10,
                                                                         hasMore: true))

        guard case let .communityGroup(group) = model.page?.components.first?.content else {
            return XCTFail("expected community group")
        }
        XCTAssertEqual(group.items.map(\.id), ["g1", "g2"])
        XCTAssertEqual(group.page, 1)
        XCTAssertEqual(group.total, 30)
        XCTAssertTrue(group.hasMore)
    }

    func testDiscardFeedPaginationResetsAllPaginationKinds() {
        model.applyPage(makePageState(components: [
            feedComponentState("article-1"),
            communityFeedComponentState("feed-1",
                                        items: [communityPostState("p1")],
                                        hasMore: true,
                                        nextCursor: "c1"),
            communityGroupComponentState("group-1",
                                         items: [communityGroupItemState("g1")],
                                         total: 30,
                                         page: 0,
                                         size: 10,
                                         hasMore: true)
        ]))

        model.discardFeedPagination()

        let components = model.page?.components ?? []
        guard case let .articleFeed(article) = components[0].content,
              case let .communityFeed(feed) = components[1].content,
              case let .communityGroup(group) = components[2].content else {
            return XCTFail("expected components")
        }
        XCTAssertFalse(article.hasMore)
        XCTAssertFalse(feed.hasMore)
        XCTAssertNil(feed.nextCursor)
        XCTAssertFalse(group.hasMore)
    }

    // MARK: - Intent：游标 / 页码透传

    func testCommunityFeedLoadMorePassesCursorUnchanged() {
        service.enqueueChannels(.success([makeChannelState("recommend")]))
        service.enqueuePage(.success(.loaded(page: makePageState(components: [
            communityFeedComponentState("feed-1",
                                        items: [communityPostState("p1")],
                                        hasMore: true,
                                        nextCursor: "cursor-abc")
        ]), etag: nil)))
        service.enqueueCommunityFeed(.success(ExploreCommunityFeedPageViewState(releaseId: "release-1",
                                                                                componentId: "feed-1",
                                                                                sort: "latest",
                                                                                items: [communityPostState("p2")],
                                                                                hasMore: false,
                                                                                nextCursor: nil)))
        intent.viewOnAppear()
        intent.loadMore(componentId: "feed-1")

        XCTAssertEqual(service.communityFeedCalls, [.init(channelCode: "recommend",
                                                          componentId: "feed-1",
                                                          releaseId: "release-1",
                                                          cursor: "cursor-abc",
                                                          pageSize: 10)])
        guard case let .communityFeed(feed) = model.page?.components.first?.content else {
            return XCTFail("expected community feed")
        }
        XCTAssertEqual(feed.items.map(\.id), ["p1", "p2"])
        XCTAssertFalse(feed.hasMore)
    }

    func testCommunityFeedWithoutNextCursorNeverRequests() {
        service.enqueueChannels(.success([makeChannelState("recommend")]))
        service.enqueuePage(.success(.loaded(page: makePageState(components: [
            communityFeedComponentState("feed-1", items: [communityPostState("p1")], hasMore: true, nextCursor: nil)
        ]), etag: nil)))
        intent.viewOnAppear()
        intent.loadMore(componentId: "feed-1")

        XCTAssertTrue(service.communityFeedCalls.isEmpty, "hasMore 无游标不得用空游标请求")
    }

    func testCommunityGroupLoadMoreIncrementsPage() {
        service.enqueueChannels(.success([makeChannelState("recommend")]))
        service.enqueuePage(.success(.loaded(page: makePageState(components: [
            communityGroupComponentState("group-1",
                                         items: [communityGroupItemState("g1")],
                                         total: 30,
                                         page: 0,
                                         size: 10,
                                         hasMore: true)
        ]), etag: nil)))
        service.enqueueCommunityGroups(.success(ExploreCommunityGroupPageViewState(releaseId: "release-1",
                                                                                  componentId: "group-1",
                                                                                  items: [communityGroupItemState("g2")],
                                                                                  total: 30,
                                                                                  page: 1,
                                                                                  size: 10,
                                                                                  hasMore: true)))
        intent.viewOnAppear()
        intent.loadMore(componentId: "group-1")

        XCTAssertEqual(service.communityGroupCalls, [.init(channelCode: "recommend",
                                                           componentId: "group-1",
                                                           releaseId: "release-1",
                                                           page: 1,
                                                           size: 10)])
        guard case let .communityGroup(group) = model.page?.components.first?.content else {
            return XCTFail("expected community group")
        }
        XCTAssertEqual(group.items.map(\.id), ["g1", "g2"])
        XCTAssertEqual(group.page, 1)
    }

    // MARK: - 发布版本变化

    func testCommunityFeedReleaseChangedReloadsWholePage() {
        service.enqueueChannels(.success([makeChannelState("recommend")]))
        service.enqueuePage(.success(.loaded(page: makePageState(releaseId: "release-1",
                                                                 components: [communityFeedComponentState("feed-1",
                                                                                                           items: [communityPostState("p1")],
                                                                                                           hasMore: true,
                                                                                                           nextCursor: "c1")]),
                                      etag: "e1")))
        intent.viewOnAppear()

        service.enqueueCommunityFeed(.failure(.releaseChanged))
        service.enqueuePage(.success(.loaded(page: makePageState(releaseId: "release-2",
                                                                 components: [communityFeedComponentState("feed-1",
                                                                                                           items: [communityPostState("p9")],
                                                                                                           hasMore: false,
                                                                                                           nextCursor: nil)]),
                                      etag: "e2")))
        intent.loadMore(componentId: "feed-1")

        XCTAssertEqual(model.page?.releaseId, "release-2")
        XCTAssertEqual(service.pageCalls.count, 2)
        XCTAssertNil(service.pageCalls.last?.ifNoneMatch, "发布版本变化必须刷新，不带 ETag")
        guard case let .communityFeed(feed) = model.page?.components.first?.content else {
            return XCTFail("expected community feed")
        }
        XCTAssertEqual(feed.items.map(\.id), ["p9"])
    }

    func testCommunityGroupFailureKeepsExistingItemsAndReportsPresentationError() {
        service.enqueueChannels(.success([makeChannelState("recommend")]))
        service.enqueuePage(.success(.loaded(page: makePageState(components: [
            communityGroupComponentState("group-1",
                                         items: [communityGroupItemState("g1")],
                                         total: 30,
                                         page: 0,
                                         size: 10,
                                         hasMore: true)
        ]), etag: nil)))
        intent.viewOnAppear()

        service.enqueueCommunityGroups(.failure(.serviceUnavailable))
        intent.loadMore(componentId: "group-1")

        guard case let .communityGroup(group) = model.page?.components.first?.content else {
            return XCTFail("expected community group")
        }
        XCTAssertEqual(group.items.map(\.id), ["g1"])
        XCTAssertEqual(model.presentationError, .feed(componentId: "group-1", failure: .serviceUnavailable))
    }
}

// MARK: - 视图状态构造

private func communityFeedComponentState(_ id: String,
                                        items: [ExplorePostItemViewState],
                                        hasMore: Bool,
                                        nextCursor: String?) -> ExploreComponentViewState {
    ExploreComponentViewState(id: id,
                              sortNo: 1,
                              title: nil,
                              content: .communityFeed(ExploreCommunityFeedComponentViewState(sort: "latest",
                                                                                             items: items,
                                                                                             hasMore: hasMore,
                                                                                             nextCursor: nextCursor)))
}

private func communityGroupComponentState(_ id: String,
                                          items: [ExploreGroupItemViewState],
                                          total: Int,
                                          page: Int,
                                          size: Int,
                                          hasMore: Bool) -> ExploreComponentViewState {
    ExploreComponentViewState(id: id,
                              sortNo: 1,
                              title: nil,
                              content: .communityGroup(ExploreCommunityGroupComponentViewState(groupType: nil,
                                                                                               columns: 2,
                                                                                               items: items,
                                                                                               total: total,
                                                                                               page: page,
                                                                                               size: size,
                                                                                               hasMore: hasMore)))
}

private func communityGroupItemState(_ groupId: String) -> ExploreGroupItemViewState {
    ExploreGroupItemViewState(id: groupId,
                              groupId: groupId,
                              name: "车友群",
                              groupType: "CAR_FRIEND",
                              avatarURL: nil,
                              description: nil,
                              memberCount: 12,
                              vehicleSeriesName: nil,
                              target: .group(groupId: groupId))
}

private func feedComponentState(_ id: String) -> ExploreComponentViewState {
    ExploreComponentViewState(id: id,
                              sortNo: 1,
                              title: nil,
                              content: .articleFeed(ExploreArticleFeedComponentViewState(items: [],
                                                                                         hasMore: true,
                                                                                         nextCursor: "a1")))
}
