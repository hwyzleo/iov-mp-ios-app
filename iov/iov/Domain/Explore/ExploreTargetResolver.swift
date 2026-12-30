//
//  ExploreTargetResolver.swift
//  iov
//
//  Created by CR IOS-APP-DSN-CR-012 on 2026/11/26.
//

import Foundation

/// 类型化路由命令：View 不得自行决定业务跳转。
enum ExploreRouteCommand: Equatable {
    case article(ArticleRevisionRef)
    case card(CardRevisionRef)
    case web(URL)
    case native(ExploreNativeDestination)
    /// 社区帖子详情（CR-026）
    case communityPost(postId: String)
    /// 社群详情（CR-026）
    case communityGroup(groupId: String)
    /// 活动详情（CR-027）
    case activity(activityId: String)
}

/// 纯逻辑目标解析器：只有明确合法的目标才会生成路由命令。
struct ExploreTargetResolver {

    private let nativeRegistry: ExploreNativeRouteRegistry

    init(nativeRegistry: ExploreNativeRouteRegistry = .production) {
        self.nativeRegistry = nativeRegistry
    }

    func resolve(_ target: ExploreTargetViewState) -> Result<ExploreRouteCommand, ExploreTargetResolutionError> {
        switch target {
        case let .article(ref):
            guard !ref.articleId.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
                  !ref.revisionId.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
                return .failure(.unavailable)
            }
            return .success(.article(ref))
        case let .card(ref):
            guard !ref.cardId.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty,
                  !ref.revisionId.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
                return .failure(.unavailable)
            }
            return .success(.card(ref))
        case let .post(postId):
            guard !postId.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
                return .failure(.unavailable)
            }
            return .success(.communityPost(postId: postId))
        case let .group(groupId):
            guard !groupId.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
                return .failure(.unavailable)
            }
            return .success(.communityGroup(groupId: groupId))
        case let .activity(activityId):
            guard !activityId.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty else {
                return .failure(.unavailable)
            }
            return .success(.activity(activityId: activityId))
        case let .h5(url):
            guard ExploreWebPolicy.isAllowedH5URL(url) else {
                return .failure(.insecureURL)
            }
            return .success(.web(url))
        case let .native(routeCode, params):
            switch nativeRegistry.resolve(routeCode: routeCode, params: params) {
            case let .success(destination):
                return .success(.native(destination))
            case .failure(.unsupportedRoute):
                return .failure(.unsupportedNativeRoute)
            case .failure(.invalidParameters):
                return .failure(.invalidNativeParameters)
            }
        case .invalid:
            return .failure(.unavailable)
        }
    }
}
