//
//  RealExploreService.swift
//  iov
//
//  Created by CR IOS-APP-DSN-CR-012 on 2026/11/26.
//

import Foundation
import Alamofire

/// 生产实现：复用共享网络层，解释 HTTP 200 / 304 与 `TspResponse` 业务码。
final class RealExploreService: ExploreServiceProtocol {

    private let api: ExploreAPI

    init(api: ExploreAPI = AppDependencies.shared.exploreAPI) {
        self.api = api
    }

    static let defaultPageSize = 10

    /// 聚合搜索关键词长度上限（服务端 trim 后 1~64，非法 105009）
    static let searchKeywordMaxLength = 64

    /// 聚合搜索分域页大小：缺省 10，上限 50（服务端 1~50）
    static let searchPageSize = 10
    static let searchPageSizeMax = 50

    // MARK: - 频道

    func loadChannels(completion: @escaping (Result<[ExploreChannelViewState], ExploreFailure>) -> Void) {
        Task { @MainActor in
            let result = await api.getExploreChannels()
            switch result {
            case let .failure(error):
                completion(.failure(Self.mapTransportError(error)))
            case let .success(response):
                guard response.isSuccess else {
                    completion(.failure(Self.mapBusinessCode(response.code)))
                    return
                }
                guard let data = response.data else {
                    completion(.failure(.invalidResponse))
                    return
                }
                completion(.success(ExploreViewStateMapper.mapChannels(data)))
            }
        }
    }

    // MARK: - 当前页面

    func loadCurrentPage(channelCode: String,
                         pageSize: Int,
                         ifNoneMatch: String?,
                         completion: @escaping (Result<ExplorePageLoadOutcome, ExploreFailure>) -> Void) {
        guard !channelCode.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
            completion(.failure(.invalidArgument))
            return
        }
        Task { @MainActor in
            let result = await api.getExploreCurrentPage(channelCode: channelCode,
                                     pageSize: pageSize,
                                     ifNoneMatch: ifNoneMatch)
            switch result {
            case let .failure(error):
                completion(.failure(Self.mapTransportError(error)))
            case let .success(outcome):
                switch outcome {
                case .notModified:
                    completion(.success(.notModified))
                case let .loaded(response, etag):
                    guard response.isSuccess else {
                        completion(.failure(Self.mapBusinessCode(response.code)))
                        return
                    }
                    guard let dto = response.data else {
                        completion(.failure(.invalidResponse))
                        return
                    }
                    switch ExploreViewStateMapper.mapPage(dto) {
                    case let .failure(failure):
                        completion(.failure(failure))
                    case let .success(page):
                        guard page.channelCode == channelCode else {
                            // 过期或错配页面不得覆盖当前频道
                            completion(.failure(.invalidResponse))
                            return
                        }
                        completion(.success(.loaded(page: page, etag: etag)))
                    }
                }
            }
        }
    }

    // MARK: - 文章流

    func loadArticleFeed(channelCode: String,
                         componentId: String,
                         releaseId: String,
                         cursor: String?,
                         pageSize: Int,
                         completion: @escaping (Result<ExploreFeedPageViewState, ExploreFailure>) -> Void) {
        guard !channelCode.isEmpty, !componentId.isEmpty, !releaseId.isEmpty else {
            completion(.failure(.invalidArgument))
            return
        }
        Task { @MainActor in
            let result = await api.getExploreArticleFeed(channelCode: channelCode,
                                     componentId: componentId,
                                     releaseId: releaseId,
                                     cursor: cursor,
                                     pageSize: pageSize)
            switch result {
            case let .failure(error):
                completion(.failure(Self.mapTransportError(error)))
            case let .success(response):
                guard response.isSuccess else {
                    completion(.failure(Self.mapBusinessCode(response.code)))
                    return
                }
                guard let dto = response.data else {
                    completion(.failure(.invalidResponse))
                    return
                }
                completion(ExploreViewStateMapper.mapFeedPage(dto,
                                                               expectedReleaseId: releaseId,
                                                               expectedComponentId: componentId))
            }
        }
    }

    // MARK: - 社区流 / 社群（CR-026）

    func loadCommunityFeed(channelCode: String,
                           componentId: String,
                           releaseId: String,
                           cursor: String?,
                           pageSize: Int,
                           completion: @escaping (Result<ExploreCommunityFeedPageViewState, ExploreFailure>) -> Void) {
        guard !channelCode.isEmpty, !componentId.isEmpty, !releaseId.isEmpty else {
            completion(.failure(.invalidArgument))
            return
        }
        Task { @MainActor in
            let result = await api.getExploreCommunityFeed(channelCode: channelCode,
                                       componentId: componentId,
                                       releaseId: releaseId,
                                       cursor: cursor,
                                       pageSize: pageSize)
            switch result {
            case let .failure(error):
                completion(.failure(Self.mapTransportError(error)))
            case let .success(response):
                guard response.isSuccess else {
                    completion(.failure(Self.mapBusinessCode(response.code)))
                    return
                }
                guard let dto = response.data else {
                    completion(.failure(.invalidResponse))
                    return
                }
                completion(ExploreViewStateMapper.mapCommunityFeedPage(dto,
                                                                        expectedReleaseId: releaseId,
                                                                        expectedComponentId: componentId))
            }
        }
    }

    func loadCommunityGroups(channelCode: String,
                             componentId: String,
                             releaseId: String,
                             page: Int,
                             size: Int,
                             completion: @escaping (Result<ExploreCommunityGroupPageViewState, ExploreFailure>) -> Void) {
        guard !channelCode.isEmpty, !componentId.isEmpty, !releaseId.isEmpty else {
            completion(.failure(.invalidArgument))
            return
        }
        Task { @MainActor in
            let result = await api.getExploreCommunityGroups(channelCode: channelCode,
                                         componentId: componentId,
                                         releaseId: releaseId,
                                         page: page,
                                         size: size)
            switch result {
            case let .failure(error):
                completion(.failure(Self.mapTransportError(error)))
            case let .success(response):
                guard response.isSuccess else {
                    completion(.failure(Self.mapBusinessCode(response.code)))
                    return
                }
                guard let dto = response.data else {
                    completion(.failure(.invalidResponse))
                    return
                }
                completion(ExploreViewStateMapper.mapCommunityGroupPage(dto,
                                                                         expectedReleaseId: releaseId,
                                                                         expectedComponentId: componentId,
                                                                         expectedPage: page))
            }
        }
    }

    // MARK: - 活动列表（CR-030）

    func loadActivityFeed(channelCode: String,
                          componentId: String,
                          releaseId: String,
                          page: Int,
                          size: Int,
                          completion: @escaping (Result<ExploreActivityFeedPageViewState, ExploreFailure>) -> Void) {
        guard !channelCode.isEmpty, !componentId.isEmpty, !releaseId.isEmpty else {
            completion(.failure(.invalidArgument))
            return
        }
        Task { @MainActor in
            let result = await api.getExploreActivityFeed(channelCode: channelCode,
                                      componentId: componentId,
                                      releaseId: releaseId,
                                      page: page,
                                      size: size)
            switch result {
            case let .failure(error):
                completion(.failure(Self.mapTransportError(error)))
            case let .success(response):
                guard response.isSuccess else {
                    completion(.failure(Self.mapBusinessCode(response.code)))
                    return
                }
                guard let dto = response.data else {
                    completion(.failure(.invalidResponse))
                    return
                }
                completion(ExploreViewStateMapper.mapActivityFeedPage(dto,
                                                                      expectedReleaseId: releaseId,
                                                                      expectedComponentId: componentId))
            }
        }
    }

    // MARK: - 文章详情

    func loadArticleDetail(articleId: String,
                           revisionId: String,
                           completion: @escaping (Result<ExploreArticleDetailViewState, ExploreFailure>) -> Void) {
        guard !articleId.isEmpty, !revisionId.isEmpty else {
            completion(.failure(.invalidArgument))
            return
        }
        Task { @MainActor in
            let result = await api.getExploreArticleDetail(articleId: articleId, revisionId: revisionId)
            switch result {
            case let .failure(error):
                completion(.failure(Self.mapTransportError(error)))
            case let .success(response):
                guard response.isSuccess else {
                    completion(.failure(Self.mapBusinessCode(response.code)))
                    return
                }
                guard let dto = response.data else {
                    completion(.failure(.invalidResponse))
                    return
                }
                completion(ExploreViewStateMapper.mapArticleDetail(dto,
                                                                    expectedArticleId: articleId,
                                                                    expectedRevisionId: revisionId))
            }
        }
    }

    // MARK: - 卡片详情

    func loadCardDetail(cardId: String,
                        revisionId: String,
                        cursor: String?,
                        pageSize: Int,
                        completion: @escaping (Result<ExploreCardDetailViewState, ExploreFailure>) -> Void) {
        guard !cardId.isEmpty, !revisionId.isEmpty else {
            completion(.failure(.invalidArgument))
            return
        }
        Task { @MainActor in
            let result = await api.getExploreCardDetail(cardId: cardId,
                                    revisionId: revisionId,
                                    cursor: cursor,
                                    pageSize: pageSize)
            switch result {
            case let .failure(error):
                completion(.failure(Self.mapTransportError(error)))
            case let .success(response):
                guard response.isSuccess else {
                    completion(.failure(Self.mapBusinessCode(response.code)))
                    return
                }
                guard let dto = response.data else {
                    completion(.failure(.invalidResponse))
                    return
                }
                completion(ExploreViewStateMapper.mapCardDetail(dto,
                                                                 expectedCardId: cardId,
                                                                 expectedRevisionId: revisionId))
            }
        }
    }

    // MARK: - 活动详情（CR-027）

    func loadActivityDetail(activityId: String,
                            completion: @escaping (Result<ExploreActivityDetailViewState, ExploreFailure>) -> Void) {
        let id = activityId.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !id.isEmpty else {
            completion(.failure(.invalidArgument))
            return
        }
        Task { @MainActor in
            let result = await api.getActivityDetail(activityId: id)
            switch result {
            case let .failure(error):
                completion(.failure(Self.mapTransportError(error)))
            case let .success(response):
                guard response.isSuccess else {
                    completion(.failure(Self.mapBusinessCode(response.code)))
                    return
                }
                guard let dto = response.data else {
                    completion(.failure(.invalidResponse))
                    return
                }
                completion(ExploreViewStateMapper.mapActivityDetail(dto, expectedActivityId: id))
            }
        }
    }

    // MARK: - 聚合搜索（CR-031）

    /// 聚合搜索：`keyword` trim 后 1~64，否则本地拦截（零请求）。
    /// 错误复用 `ExploreFailure` 既有分类（105009 → invalidArgument、105016 → serviceUnavailable）。
    func search(keyword: String,
                pages: [ExploreSearchDomain: Int],
                sizes: [ExploreSearchDomain: Int],
                completion: @escaping (Result<ExploreSearchViewState, ExploreFailure>) -> Void) {
        let trimmed = keyword.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, trimmed.count <= Self.searchKeywordMaxLength else {
            completion(.failure(.invalidArgument))
            return
        }
        Task { @MainActor in
            let result = await api.getExploreSearch(keyword: trimmed, pages: pages, sizes: sizes)
            switch result {
            case let .failure(error):
                completion(.failure(Self.mapTransportError(error)))
            case let .success(response):
                guard response.isSuccess else {
                    completion(.failure(Self.mapBusinessCode(response.code)))
                    return
                }
                guard let dto = response.data else {
                    completion(.failure(.invalidResponse))
                    return
                }
                completion(.success(ExploreSearchMapper.mapSearch(dto)))
            }
        }
    }

    // MARK: - 错误映射
    static func mapTransportError(_ error: Error) -> ExploreFailure {
        if let failure = error as? ExploreFailure {
            return failure
        }
        if let afError = error as? AFError,
           let underlying = afError.underlyingError as? URLError {
            return .network
        }
        let nsError = error as NSError
        if nsError.domain == NSURLErrorDomain {
            return .network
        }
        return .invalidResponse
    }

    static func mapBusinessCode(_ code: String) -> ExploreFailure {
        switch code {
        case "105009": return .invalidArgument
        case "105010": return .contentUnavailable
        case "105011": return .noContent
        case "105016": return .serviceUnavailable
        case "105017": return .releaseChanged
        /// 活动不存在 / 未发布 / 已下线（MKT-CMS-DSN-CR-008 §8）
        case "105019": return .contentUnavailable
        default:
            if code.hasPrefix("401") { return .unauthorized }
            return .unknown
        }
    }
}
