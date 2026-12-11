//
//  ExploreTestSupport.swift
//  iovTests
//
//  Created by CR IOS-APP-DSN-CR-012 on 2026/11/26.
//

import Foundation
import XCTest
@testable import iov

// MARK: - 响应包络

func exploreEnvelope(data: Any?, code: String = "000000") -> Data {
    var payload: [String: Any] = [
        "code": code,
        "message": code == "000000" ? "ok" : "error",
        "ts": 1_700_000_000_000,
        "timestamp": 1_700_000_000_000
    ]
    if let data = data {
        payload["data"] = data
    }
    return try! JSONSerialization.data(withJSONObject: payload)
}

func exploreJSON(_ payload: Any) -> Data {
    return try! JSONSerialization.data(withJSONObject: payload)
}

// MARK: - 频道 / 图片 / 目标

func exploreChannel(_ code: String, _ name: String, sortNo: Int? = nil) -> [String: Any] {
    var payload: [String: Any] = ["code": code, "name": name]
    if let sortNo = sortNo { payload["sortNo"] = sortNo }
    return payload
}

func exploreImage(_ url: String?, width: Int? = nil, height: Int? = nil) -> [String: Any] {
    var payload: [String: Any] = [:]
    if let url = url { payload["url"] = url }
    if let width = width { payload["width"] = width }
    if let height = height { payload["height"] = height }
    payload["mime"] = "image/png"
    payload["size"] = 1024
    return payload
}

func exploreTargetArticle(_ articleId: String, _ revisionId: String) -> [String: Any] {
    return ["type": "ARTICLE", "articleId": articleId, "revisionId": revisionId]
}

func exploreTargetCard(_ cardId: String, _ revisionId: String) -> [String: Any] {
    return ["type": "CARD", "cardId": cardId, "revisionId": revisionId]
}

func exploreTargetH5(_ url: String) -> [String: Any] {
    return ["type": "H5", "url": url]
}

func exploreTargetNative(_ routeCode: String, _ params: [String: String] = [:]) -> [String: Any] {
    return ["type": "NATIVE", "routeCode": routeCode, "params": params]
}

// MARK: - 条目

func exploreArticleItem(_ itemId: String,
                        sortNo: Int? = nil,
                        title: String? = "标题",
                        summary: String? = "摘要",
                        images: [[String: Any]]? = nil,
                        imageCount: Int? = nil,
                        imageLayout: String? = nil,
                        authorName: String? = nil,
                        authorAvatarUrl: String? = nil,
                        authorBadge: String? = nil,
                        displayAt: String? = nil,
                        likeCount: Int? = nil,
                        commentCount: Int? = nil,
                        target: [String: Any]? = nil) -> [String: Any] {
    var payload: [String: Any] = [
        "schemaVersion": 1,
        "itemType": "ARTICLE",
        "itemId": itemId
    ]
    if let sortNo = sortNo { payload["sortNo"] = sortNo }
    if let title = title { payload["title"] = title }
    if let summary = summary { payload["summary"] = summary }
    if let images = images { payload["images"] = images }
    if let imageCount = imageCount { payload["imageCount"] = imageCount }
    if let imageLayout = imageLayout { payload["imageLayout"] = imageLayout }
    if let authorName = authorName { payload["authorName"] = authorName }
    if let authorAvatarUrl = authorAvatarUrl { payload["authorAvatarUrl"] = authorAvatarUrl }
    if let authorBadge = authorBadge { payload["authorBadge"] = authorBadge }
    if let displayAt = displayAt { payload["displayAt"] = displayAt }
    if let likeCount = likeCount { payload["likeCount"] = likeCount }
    if let commentCount = commentCount { payload["commentCount"] = commentCount }
    payload["articleId"] = itemId
    payload["revisionId"] = "rev-\(itemId)"
    payload["sourceType"] = "OFFICIAL"
    payload["target"] = target ?? exploreTargetArticle(itemId, "rev-\(itemId)")
    return payload
}

func exploreCardItem(_ itemId: String,
                      name: String? = nil,
                      summary: String? = nil,
                      cover: [String: Any]? = nil,
                      target: [String: Any]? = nil) -> [String: Any] {
    var payload: [String: Any] = [
        "schemaVersion": 1,
        "itemType": "CARD",
        "itemId": itemId,
        "cardId": itemId,
        "revisionId": "rev-\(itemId)"
    ]
    if let name = name { payload["name"] = name }
    if let summary = summary { payload["summary"] = summary }
    if let cover = cover { payload["cover"] = cover }
    payload["target"] = target ?? exploreTargetCard(itemId, "rev-\(itemId)")
    return payload
}

// MARK: - 组件 / 页面

func exploreCardComponent(_ componentId: String,
                           sortNo: Int = 1,
                           title: String? = nil,
                           style: String? = nil,
                           columns: Int? = nil,
                           intervalSeconds: Int? = nil,
                           items: [[String: Any]]) -> [String: Any] {
    var payload: [String: Any] = [
        "type": "CARD_GRID",
        "componentId": componentId,
        "sortNo": sortNo,
        "items": items
    ]
    if let title = title { payload["title"] = title }
    if let style = style { payload["style"] = style }
    if let columns = columns { payload["columns"] = columns }
    if let intervalSeconds = intervalSeconds { payload["intervalSeconds"] = intervalSeconds }
    return payload
}

func exploreFeedComponent(_ componentId: String,
                          sortNo: Int = 3,
                          title: String? = nil,
                          items: [[String: Any]],
                          hasMore: Bool? = nil,
                          nextCursor: String? = nil) -> [String: Any] {
    var payload: [String: Any] = [
        "type": "ARTICLE_FEED",
        "componentId": componentId,
        "sortNo": sortNo,
        "items": items
    ]
    if let hasMore = hasMore { payload["hasMore"] = hasMore }
    if let nextCursor = nextCursor { payload["nextCursor"] = nextCursor }
    if let title = title { payload["title"] = title }
    return payload
}

func explorePage(channelCode: String,
                 channelName: String = "推荐",
                 releaseId: String = "release-1",
                 schemaVersion: Int? = 1,
                 publishedAt: String? = "2026-11-26T10:00:00.123Z",
                 components: [[String: Any]]) -> [String: Any] {
    var payload: [String: Any] = [
        "channel": ["code": channelCode, "name": channelName],
        "releaseId": releaseId,
        "components": components
    ]
    if let schemaVersion = schemaVersion { payload["schemaVersion"] = schemaVersion }
    if let publishedAt = publishedAt { payload["publishedAt"] = publishedAt }
    return payload
}

func exploreFeedPage(releaseId: String = "release-1",
                     componentId: String = "feed-1",
                     items: [[String: Any]],
                     hasMore: Bool? = nil,
                     nextCursor: String? = nil) -> [String: Any] {
    var payload: [String: Any] = [
        "releaseId": releaseId,
        "componentId": componentId,
        "items": items
    ]
    if let hasMore = hasMore { payload["hasMore"] = hasMore }
    if let nextCursor = nextCursor { payload["nextCursor"] = nextCursor }
    return payload
}

func exploreArticleDetail(articleId: String = "a1",
                          revisionId: String = "rev-a1",
                          sourceType: String = "OFFICIAL",
                          title: String? = "标题",
                          summary: String? = "摘要",
                          body: String? = "<p>正文</p>",
                          images: [[String: Any]]? = nil,
                          imageCount: Int? = nil,
                          imageLayout: String? = nil,
                          authorName: String? = "作者",
                          nativeRouteCode: String? = nil) -> [String: Any] {
    var payload: [String: Any] = [
        "articleId": articleId,
        "revisionId": revisionId,
        "sourceType": sourceType
    ]
    if let title = title { payload["title"] = title }
    if let summary = summary { payload["summary"] = summary }
    if let body = body { payload["body"] = body }
    if let images = images { payload["images"] = images }
    if let imageCount = imageCount { payload["imageCount"] = imageCount }
    if let imageLayout = imageLayout { payload["imageLayout"] = imageLayout }
    if let authorName = authorName { payload["authorName"] = authorName }
    if let nativeRouteCode = nativeRouteCode { payload["nativeRouteCode"] = nativeRouteCode }
    payload["displayAt"] = "2026-11-26T10:00:00Z"
    return payload
}

func exploreCardDetail(cardId: String = "c1",
                        revisionId: String = "rev-c1",
                        name: String? = "卡片",
                        summary: String? = "概要",
                        cover: [String: Any]? = nil,
                        images: [[String: Any]]? = nil,
                        imageCount: Int? = nil,
                        imageLayout: String? = nil,
                        target: [String: Any]? = nil,
                        items: [[String: Any]],
                        hasMore: Bool? = nil,
                        nextCursor: String? = nil) -> [String: Any] {
    var payload: [String: Any] = [
        "cardId": cardId,
        "revisionId": revisionId,
        "items": items
    ]
    if let name = name { payload["name"] = name }
    if let summary = summary { payload["summary"] = summary }
    if let cover = cover { payload["cover"] = cover }
    // images 传 nil 表示字段缺失（旧服务），传 [] 表示新契约明确无详情图
    if let images = images { payload["images"] = images }
    if let imageCount = imageCount { payload["imageCount"] = imageCount }
    if let imageLayout = imageLayout { payload["imageLayout"] = imageLayout }
    if let target = target { payload["target"] = target }
    if let hasMore = hasMore { payload["hasMore"] = hasMore }
    if let nextCursor = nextCursor { payload["nextCursor"] = nextCursor }
    return payload
}

// MARK: - 解码 / 映射快捷方法

func decodeExplore<T: Decodable>(_ type: T.Type, _ payload: Any) throws -> T {
    let data = try JSONSerialization.data(withJSONObject: payload)
    return try TspManager.makeDecoder().decode(type, from: data)
}

func mapExplorePage(_ payload: [String: Any]) throws -> ExplorePageViewState {
    let dto = try decodeExplore(ExplorePageDTO.self, payload)
    switch ExploreViewStateMapper.mapPage(dto) {
    case let .success(page):
        return page
    case let .failure(failure):
        throw failure
    }
}

// MARK: - ViewState 构造

func makeChannelState(_ code: String, _ name: String = "推荐", sortNo: Int = 0) -> ExploreChannelViewState {
    return ExploreChannelViewState(code: code, name: name, sortNo: sortNo)
}

func makeArticleCard(_ id: String,
                     title: String? = "标题",
                     target: ExploreTargetViewState = .invalid,
                     images: [ExploreImageViewState] = [],
                     imageCount: Int = 0,
                     imageLayout: ExploreImageLayout? = nil) -> ExploreArticleCardViewState {
    return ExploreArticleCardViewState(
        id: id,
        sortNo: 0,
        title: title,
        summary: nil,
        authorName: nil,
        authorAvatarURL: nil,
        authorBadge: nil,
        displayAt: nil,
        images: images,
        imageCount: imageCount,
        imageLayout: imageLayout,
        likeCount: nil,
        commentCount: nil,
        target: target
    )
}

func makeFeedComponentState(_ id: String,
                            items: [ExploreArticleCardViewState],
                            hasMore: Bool = false,
                            nextCursor: String? = nil,
                            sortNo: Int = 1,
                            title: String? = nil) -> ExploreComponentViewState {
    return ExploreComponentViewState(
        id: id,
        sortNo: sortNo,
        title: title,
        content: .articleFeed(ExploreArticleFeedComponentViewState(items: items,
                                                                   hasMore: hasMore,
                                                                   nextCursor: nextCursor))
    )
}

func makePageState(channelCode: String = "recommend",
                   releaseId: String = "release-1",
                   components: [ExploreComponentViewState]) -> ExplorePageViewState {
    return ExplorePageViewState(
        schemaVersion: 1,
        channelCode: channelCode,
        channelName: "推荐",
        releaseId: releaseId,
        publishedAt: nil,
        components: components
    )
}

// MARK: - 服务替身

final class FakeExploreService: ExploreServiceProtocol {

    struct PageCall: Equatable {
        let channelCode: String
        let pageSize: Int
        let ifNoneMatch: String?
    }

    struct FeedCall: Equatable {
        let channelCode: String
        let componentId: String
        let releaseId: String
        let cursor: String?
        let pageSize: Int
    }

    struct CardCall: Equatable {
        let cardId: String
        let revisionId: String
        let cursor: String?
        let pageSize: Int
    }

    var channelResults: [Result<[ExploreChannelViewState], ExploreFailure>] = []
    var pageResults: [Result<ExplorePageLoadOutcome, ExploreFailure>] = []
    var feedResults: [Result<ExploreFeedPageViewState, ExploreFailure>] = []
    var articleResults: [Result<ExploreArticleDetailViewState, ExploreFailure>] = []
    var cardResults: [Result<ExploreCardDetailViewState, ExploreFailure>] = []
    var activityResults: [Result<ExploreActivityDetailViewState, ExploreFailure>] = []

    private(set) var channelCallCount = 0
    private(set) var pageCalls: [PageCall] = []
    private(set) var feedCalls: [FeedCall] = []
    private(set) var articleCalls: [(articleId: String, revisionId: String)] = []
    private(set) var cardCalls: [CardCall] = []
    private(set) var activityCalls: [String] = []

    var holdPage = false
    var holdFeed = false
    var holdChannels = false

    private var heldPage: [(Result<ExplorePageLoadOutcome, ExploreFailure>) -> Void] = []
    private var heldFeed: [(Result<ExploreFeedPageViewState, ExploreFailure>) -> Void] = []
    private var heldChannels: [(Result<[ExploreChannelViewState], ExploreFailure>) -> Void] = []

    func enqueueChannels(_ result: Result<[ExploreChannelViewState], ExploreFailure>) {
        channelResults.append(result)
    }

    func enqueuePage(_ result: Result<ExplorePageLoadOutcome, ExploreFailure>) {
        pageResults.append(result)
    }

    func enqueueFeed(_ result: Result<ExploreFeedPageViewState, ExploreFailure>) {
        feedResults.append(result)
    }

    func enqueueArticle(_ result: Result<ExploreArticleDetailViewState, ExploreFailure>) {
        articleResults.append(result)
    }

    func enqueueCard(_ result: Result<ExploreCardDetailViewState, ExploreFailure>) {
        cardResults.append(result)
    }

    func enqueueActivity(_ result: Result<ExploreActivityDetailViewState, ExploreFailure>) {
        activityResults.append(result)
    }

    func completeHeldPage(_ result: Result<ExplorePageLoadOutcome, ExploreFailure>) {
        guard !heldPage.isEmpty else { return }
        heldPage.removeFirst()(result)
    }

    func completeHeldFeed(_ result: Result<ExploreFeedPageViewState, ExploreFailure>) {
        guard !heldFeed.isEmpty else { return }
        heldFeed.removeFirst()(result)
    }

    func completeHeldChannels(_ result: Result<[ExploreChannelViewState], ExploreFailure>) {
        guard !heldChannels.isEmpty else { return }
        heldChannels.removeFirst()(result)
    }

    func loadChannels(completion: @escaping (Result<[ExploreChannelViewState], ExploreFailure>) -> Void) {
        channelCallCount += 1
        if holdChannels {
            heldChannels.append(completion)
            return
        }
        guard !channelResults.isEmpty else {
            completion(.success([]))
            return
        }
        completion(channelResults.removeFirst())
    }

    func loadCurrentPage(channelCode: String,
                         pageSize: Int,
                         ifNoneMatch: String?,
                         completion: @escaping (Result<ExplorePageLoadOutcome, ExploreFailure>) -> Void) {
        pageCalls.append(PageCall(channelCode: channelCode, pageSize: pageSize, ifNoneMatch: ifNoneMatch))
        if holdPage {
            heldPage.append(completion)
            return
        }
        guard !pageResults.isEmpty else {
            completion(.failure(.invalidResponse))
            return
        }
        completion(pageResults.removeFirst())
    }

    func loadArticleFeed(channelCode: String,
                         componentId: String,
                         releaseId: String,
                         cursor: String?,
                         pageSize: Int,
                         completion: @escaping (Result<ExploreFeedPageViewState, ExploreFailure>) -> Void) {
        feedCalls.append(FeedCall(channelCode: channelCode,
                                  componentId: componentId,
                                  releaseId: releaseId,
                                  cursor: cursor,
                                  pageSize: pageSize))
        if holdFeed {
            heldFeed.append(completion)
            return
        }
        guard !feedResults.isEmpty else {
            completion(.failure(.invalidResponse))
            return
        }
        completion(feedResults.removeFirst())
    }

    struct CommunityFeedCall: Equatable {
        let channelCode: String
        let componentId: String
        let releaseId: String
        let cursor: String?
        let pageSize: Int
    }

    struct CommunityGroupCall: Equatable {
        let channelCode: String
        let componentId: String
        let releaseId: String
        let page: Int
        let size: Int
    }

    var communityFeedResults: [Result<ExploreCommunityFeedPageViewState, ExploreFailure>] = []
    var communityGroupResults: [Result<ExploreCommunityGroupPageViewState, ExploreFailure>] = []
    private(set) var communityFeedCalls: [CommunityFeedCall] = []
    private(set) var communityGroupCalls: [CommunityGroupCall] = []

    // CR-030 活动列表（页码物理分页）
    struct ActivityFeedCall: Equatable {
        let channelCode: String
        let componentId: String
        let releaseId: String
        let page: Int
        let size: Int
    }

    var activityFeedResults: [Result<ExploreActivityFeedPageViewState, ExploreFailure>] = []
    private(set) var activityFeedCalls: [ActivityFeedCall] = []

    func enqueueActivityFeed(_ result: Result<ExploreActivityFeedPageViewState, ExploreFailure>) {
        activityFeedResults.append(result)
    }

    func enqueueCommunityFeed(_ result: Result<ExploreCommunityFeedPageViewState, ExploreFailure>) {
        communityFeedResults.append(result)
    }

    func enqueueCommunityGroups(_ result: Result<ExploreCommunityGroupPageViewState, ExploreFailure>) {
        communityGroupResults.append(result)
    }

    func loadCommunityFeed(channelCode: String,
                           componentId: String,
                           releaseId: String,
                           cursor: String?,
                           pageSize: Int,
                           completion: @escaping (Result<ExploreCommunityFeedPageViewState, ExploreFailure>) -> Void) {
        communityFeedCalls.append(CommunityFeedCall(channelCode: channelCode,
                                                    componentId: componentId,
                                                    releaseId: releaseId,
                                                    cursor: cursor,
                                                    pageSize: pageSize))
        guard !communityFeedResults.isEmpty else {
            completion(.failure(.invalidResponse))
            return
        }
        completion(communityFeedResults.removeFirst())
    }

    func loadCommunityGroups(channelCode: String,
                             componentId: String,
                             releaseId: String,
                             page: Int,
                             size: Int,
                             completion: @escaping (Result<ExploreCommunityGroupPageViewState, ExploreFailure>) -> Void) {
        communityGroupCalls.append(CommunityGroupCall(channelCode: channelCode,
                                                      componentId: componentId,
                                                      releaseId: releaseId,
                                                      page: page,
                                                      size: size))
        guard !communityGroupResults.isEmpty else {
            completion(.failure(.invalidResponse))
            return
        }
        completion(communityGroupResults.removeFirst())
    }

    func loadActivityFeed(channelCode: String,
                          componentId: String,
                          releaseId: String,
                          page: Int,
                          size: Int,
                          completion: @escaping (Result<ExploreActivityFeedPageViewState, ExploreFailure>) -> Void) {
        activityFeedCalls.append(ActivityFeedCall(channelCode: channelCode,
                                                  componentId: componentId,
                                                  releaseId: releaseId,
                                                  page: page,
                                                  size: size))
        guard !activityFeedResults.isEmpty else {
            completion(.failure(.invalidResponse))
            return
        }
        completion(activityFeedResults.removeFirst())
    }

    func loadArticleDetail(articleId: String,
                           revisionId: String,
                           completion: @escaping (Result<ExploreArticleDetailViewState, ExploreFailure>) -> Void) {
        articleCalls.append((articleId, revisionId))
        guard !articleResults.isEmpty else {
            completion(.failure(.invalidResponse))
            return
        }
        completion(articleResults.removeFirst())
    }

    func loadCardDetail(cardId: String,
                        revisionId: String,
                        cursor: String?,
                        pageSize: Int,
                        completion: @escaping (Result<ExploreCardDetailViewState, ExploreFailure>) -> Void) {
        cardCalls.append(CardCall(cardId: cardId,
                                  revisionId: revisionId,
                                  cursor: cursor,
                                  pageSize: pageSize))
        guard !cardResults.isEmpty else {
            completion(.failure(.invalidResponse))
            return
        }
        completion(cardResults.removeFirst())
    }

    func loadActivityDetail(activityId: String,
                            completion: @escaping (Result<ExploreActivityDetailViewState, ExploreFailure>) -> Void) {
        activityCalls.append(activityId)
        guard !activityResults.isEmpty else {
            completion(.failure(.invalidResponse))
            return
        }
        completion(activityResults.removeFirst())
    }

    // MARK: - 聚合搜索（CR-031）

    struct SearchCall: Equatable {
        let keyword: String
        let pages: [ExploreSearchDomain: Int]
        let sizes: [ExploreSearchDomain: Int]
    }

    var searchResults: [Result<ExploreSearchViewState, ExploreFailure>] = []
    private(set) var searchCalls: [SearchCall] = []
    var holdSearch = false
    private var heldSearch: [(Result<ExploreSearchViewState, ExploreFailure>) -> Void] = []

    func enqueueSearch(_ result: Result<ExploreSearchViewState, ExploreFailure>) {
        searchResults.append(result)
    }

    func completeHeldSearch(_ result: Result<ExploreSearchViewState, ExploreFailure>) {
        guard !heldSearch.isEmpty else { return }
        heldSearch.removeFirst()(result)
    }

    func search(keyword: String,
                pages: [ExploreSearchDomain: Int],
                sizes: [ExploreSearchDomain: Int],
                completion: @escaping (Result<ExploreSearchViewState, ExploreFailure>) -> Void) {
        searchCalls.append(SearchCall(keyword: keyword, pages: pages, sizes: sizes))
        if holdSearch {
            heldSearch.append(completion)
            return
        }
        guard !searchResults.isEmpty else {
            completion(.failure(.invalidResponse))
            return
        }
        completion(searchResults.removeFirst())
    }
}
