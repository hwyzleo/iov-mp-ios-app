//
//  ExploreAPI.swift
//  iov
//
//  Created by CR IOS-APP-DSN-CR-036 on 2026/12/22.
//

import Foundation
import Alamofire

/// 探索页 / 活动域端点（IOS-APP-DSN-CR-036）
enum ExploreEndpoint: APIEndpoint {
    case channels
    case currentPage(channelCode: String, pageSize: Int)
    case articleFeed(channelCode: String, componentId: String, releaseId: String, cursor: String?, pageSize: Int)
    case communityFeed(channelCode: String, componentId: String, releaseId: String, cursor: String?, pageSize: Int)
    case communityGroups(channelCode: String, componentId: String, releaseId: String, page: Int, size: Int)
    case activityFeed(channelCode: String, componentId: String, releaseId: String, page: Int, size: Int)
    case search(keyword: String, pages: [ExploreSearchDomain: Int], sizes: [ExploreSearchDomain: Int])
    case articleDetail(articleId: String, revisionId: String)
    case cardDetail(cardId: String, revisionId: String, cursor: String?, pageSize: Int)
    case activityDetail(activityId: String)

    var path: String {
        switch self {
        case .channels:
            return "/api/mobile/explore/v1/channels"
        case .currentPage:
            return "/api/mobile/explore/v1/pages/current"
        case .articleFeed:
            return "/api/mobile/explore/v1/article-feed"
        case .communityFeed:
            return "/api/mobile/explore/v1/community-feed"
        case .communityGroups:
            return "/api/mobile/explore/v1/community-groups"
        case .activityFeed:
            return "/api/mobile/explore/v1/activity-feed"
        case .search:
            return "/api/mobile/explore/v1/search"
        case let .articleDetail(articleId, revisionId):
            return "/api/mobile/explore/v1/articles/\(APIPath.encodeExploreComponent(articleId))/revisions/\(APIPath.encodeExploreComponent(revisionId))"
        case let .cardDetail(cardId, revisionId, _, _):
            return "/api/mobile/explore/v1/cards/\(APIPath.encodeExploreComponent(cardId))/revisions/\(APIPath.encodeExploreComponent(revisionId))"
        case let .activityDetail(activityId):
            return "/api/mobile/activity/v1/activities/\(APIPath.encodeExploreComponent(activityId))"
        }
    }

    var method: APIHTTPMethod { .get }

    var parameters: Parameters {
        switch self {
        case .channels, .articleDetail, .activityDetail:
            return [:]
        case let .currentPage(channelCode, pageSize):
            return ["channelCode": channelCode, "pageSize": pageSize]
        case let .articleFeed(channelCode, componentId, releaseId, cursor, pageSize):
            var parameters: Parameters = [
                "channelCode": channelCode,
                "componentId": componentId,
                "releaseId": releaseId,
                "pageSize": pageSize
            ]
            if let cursor = cursor, !cursor.isEmpty {
                parameters["cursor"] = cursor
            }
            return parameters
        case let .communityFeed(channelCode, componentId, releaseId, cursor, pageSize):
            var parameters: Parameters = [
                "channelCode": channelCode,
                "componentId": componentId,
                "releaseId": releaseId,
                "pageSize": pageSize
            ]
            if let cursor = cursor, !cursor.isEmpty {
                parameters["cursor"] = cursor
            }
            return parameters
        case let .communityGroups(channelCode, componentId, releaseId, page, size):
            return [
                "channelCode": channelCode,
                "componentId": componentId,
                "releaseId": releaseId,
                "page": max(page, 0),
                "size": max(size, 1)
            ]
        case let .activityFeed(channelCode, componentId, releaseId, page, size):
            return [
                "channelCode": channelCode,
                "componentId": componentId,
                "releaseId": releaseId,
                "page": max(page, 0),
                "size": max(size, 1)
            ]
        case let .search(keyword, pages, sizes):
            var parameters: Parameters = ["keyword": keyword]
            for domain in ExploreSearchDomain.allCases {
                if let page = pages[domain] {
                    parameters["\(domain.queryKey)Page"] = max(page, 0)
                }
                if let size = sizes[domain] {
                    parameters["\(domain.queryKey)Size"] = min(max(size, 1), 50)
                }
            }
            return parameters
        case let .cardDetail(_, _, cursor, pageSize):
            var parameters: Parameters = ["pageSize": pageSize]
            if let cursor = cursor, !cursor.isEmpty {
                parameters["cursor"] = cursor
            }
            return parameters
        }
    }

    var logResponseBody: Bool { false }
}

/// 探索页 / 活动域 API 客户端（11 个接口）
struct ExploreAPI {

    private let client: any APIClientProtocol

    init(client: any APIClientProtocol = AppDependencies.shared.apiClient) {
        self.client = client
    }

    /// 已启用频道列表
    func getExploreChannels() async -> Result<TspResponse<[ExploreChannelDTO]>, Error> {
        await client.request(ExploreEndpoint.channels, as: TspResponse<[ExploreChannelDTO]>.self)
    }

    /// 当前频道页面（条件 GET，支持 ETag / HTTP 304）
    func getExploreCurrentPage(channelCode: String,
                               pageSize: Int,
                               ifNoneMatch: String?) async -> Result<TspManager.ConditionalGetOutcome<ExplorePageDTO>, Error> {
        await client.conditionalGet(ExploreEndpoint.currentPage(channelCode: channelCode, pageSize: pageSize),
                                    ifNoneMatch: ifNoneMatch,
                                    as: ExplorePageDTO.self)
    }

    /// 文章流独立游标分页
    func getExploreArticleFeed(channelCode: String,
                               componentId: String,
                               releaseId: String,
                               cursor: String?,
                               pageSize: Int) async -> Result<TspResponse<ExploreFeedPageDTO>, Error> {
        await client.request(ExploreEndpoint.articleFeed(channelCode: channelCode,
                                                      componentId: componentId,
                                                      releaseId: releaseId,
                                                      cursor: cursor,
                                                      pageSize: pageSize),
                          as: TspResponse<ExploreFeedPageDTO>.self)
    }

    /// 社区流独立游标分页（`cursor` 为服务端不透明编码，客户端只透传）
    func getExploreCommunityFeed(channelCode: String,
                                 componentId: String,
                                 releaseId: String,
                                 cursor: String?,
                                 pageSize: Int) async -> Result<TspResponse<ExploreCommunityFeedPageDTO>, Error> {
        await client.request(ExploreEndpoint.communityFeed(channelCode: channelCode,
                                                        componentId: componentId,
                                                        releaseId: releaseId,
                                                        cursor: cursor,
                                                        pageSize: pageSize),
                          as: TspResponse<ExploreCommunityFeedPageDTO>.self)
    }

    /// 社群宫格物理分页（`page` 从 0 起）
    func getExploreCommunityGroups(channelCode: String,
                                   componentId: String,
                                   releaseId: String,
                                   page: Int,
                                   size: Int) async -> Result<TspResponse<ExploreCommunityGroupPageDTO>, Error> {
        await client.request(ExploreEndpoint.communityGroups(channelCode: channelCode,
                                                          componentId: componentId,
                                                          releaseId: releaseId,
                                                          page: page,
                                                          size: size),
                          as: TspResponse<ExploreCommunityGroupPageDTO>.self)
    }

    /// 活动列表页码物理分页（`page` 从 0 起，`size` 沿用首屏页大小）
    func getExploreActivityFeed(channelCode: String,
                                componentId: String,
                                releaseId: String,
                                page: Int,
                                size: Int) async -> Result<TspResponse<ExploreActivityFeedPageDTO>, Error> {
        await client.request(ExploreEndpoint.activityFeed(channelCode: channelCode,
                                                       componentId: componentId,
                                                       releaseId: releaseId,
                                                       page: page,
                                                       size: size),
                          as: TspResponse<ExploreActivityFeedPageDTO>.self)
    }

    /// 探索页聚合搜索（MKT-CMS-DSN-CR-011 / D-031）。
    ///
    /// - `keyword` 必填（服务端 trim 后 1~64，非法 105009）；
    /// - 五域各自可选 `{domain}Page`（0 基）/ `{domain}Size`（缺省 10、上限 50）；
    /// - 与发布版本无关：不带 `releaseId / componentId / cursor`，不写 ETag。
    func getExploreSearch(keyword: String,
                          pages: [ExploreSearchDomain: Int],
                          sizes: [ExploreSearchDomain: Int]) async -> Result<TspResponse<ExploreSearchDTO>, Error> {
        await client.request(ExploreEndpoint.search(keyword: keyword, pages: pages, sizes: sizes),
                          as: TspResponse<ExploreSearchDTO>.self)
    }

    /// 指定文章修订详情
    func getExploreArticleDetail(articleId: String,
                                 revisionId: String) async -> Result<TspResponse<ExploreArticleDetailDTO>, Error> {
        await client.request(ExploreEndpoint.articleDetail(articleId: articleId, revisionId: revisionId),
                          as: TspResponse<ExploreArticleDetailDTO>.self)
    }

    /// 指定卡片修订详情（游标分页）
    func getExploreCardDetail(cardId: String,
                              revisionId: String,
                              cursor: String?,
                              pageSize: Int) async -> Result<TspResponse<ExploreCardDetailDTO>, Error> {
        await client.request(ExploreEndpoint.cardDetail(cardId: cardId,
                                                     revisionId: revisionId,
                                                     cursor: cursor,
                                                     pageSize: pageSize),
                          as: TspResponse<ExploreCardDetailDTO>.self)
    }

    /// 活动详情（`data` 为 `ExploreActivityDetailDTO`）
    func getActivityDetail(activityId: String) async -> Result<TspResponse<ExploreActivityDetailDTO>, Error> {
        await client.request(ExploreEndpoint.activityDetail(activityId: activityId),
                          as: TspResponse<ExploreActivityDetailDTO>.self)
    }
}
