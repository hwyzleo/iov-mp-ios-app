//
//  ExploreServiceProtocol.swift
//  iov
//
//  Created by CR IOS-APP-DSN-CR-012 on 2026/11/26.
//

import Foundation

enum ExplorePageLoadOutcome: Equatable {
    case loaded(page: ExplorePageViewState, etag: String?)
    case notModified
}

/// 探索页只读服务：Intent 只依赖该协议，测试注入可控替身。
protocol ExploreServiceProtocol {
    func loadChannels(completion: @escaping (Result<[ExploreChannelViewState], ExploreFailure>) -> Void)

    func loadCurrentPage(channelCode: String,
                         pageSize: Int,
                         ifNoneMatch: String?,
                         completion: @escaping (Result<ExplorePageLoadOutcome, ExploreFailure>) -> Void)

    func loadArticleFeed(channelCode: String,
                         componentId: String,
                         releaseId: String,
                         cursor: String?,
                         pageSize: Int,
                         completion: @escaping (Result<ExploreFeedPageViewState, ExploreFailure>) -> Void)

    /// 社区流游标分页（CR-026）
    func loadCommunityFeed(channelCode: String,
                           componentId: String,
                           releaseId: String,
                           cursor: String?,
                           pageSize: Int,
                           completion: @escaping (Result<ExploreCommunityFeedPageViewState, ExploreFailure>) -> Void)

    /// 社群宫格物理分页（CR-026，page 0 基）
    func loadCommunityGroups(channelCode: String,
                             componentId: String,
                             releaseId: String,
                             page: Int,
                             size: Int,
                             completion: @escaping (Result<ExploreCommunityGroupPageViewState, ExploreFailure>) -> Void)

    /// 活动列表页码物理分页（CR-030，page 0 基）
    func loadActivityFeed(channelCode: String,
                          componentId: String,
                          releaseId: String,
                          page: Int,
                          size: Int,
                          completion: @escaping (Result<ExploreActivityFeedPageViewState, ExploreFailure>) -> Void)

    func loadArticleDetail(articleId: String,
                           revisionId: String,
                           completion: @escaping (Result<ExploreArticleDetailViewState, ExploreFailure>) -> Void)

    func loadCardDetail(cardId: String,
                        revisionId: String,
                        cursor: String?,
                        pageSize: Int,
                        completion: @escaping (Result<ExploreCardDetailViewState, ExploreFailure>) -> Void)

    /// 活动详情（CR-027）：内容与开关以 CMS 为准，互动计数为 CMS 降级快照
    func loadActivityDetail(activityId: String,
                            completion: @escaping (Result<ExploreActivityDetailViewState, ExploreFailure>) -> Void)

    /// 聚合搜索（CR-031）：五域分域独立分页；`keyword` trim 后 1~64，空 / 超限本地拦截。
    /// 未传入的分域不携带 `{domain}Page / {domain}Size`（服务端按缺省值处理）。
    func search(keyword: String,
                pages: [ExploreSearchDomain: Int],
                sizes: [ExploreSearchDomain: Int],
                completion: @escaping (Result<ExploreSearchViewState, ExploreFailure>) -> Void)
}
