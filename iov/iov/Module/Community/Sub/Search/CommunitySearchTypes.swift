//
//  CommunitySearchTypes.swift
//  iov
//
//  Created by CR IOS-APP-DSN-CR-031 on 2026/12/11.
//

import Foundation

enum CommunitySearchTypes {
    enum Intent {}
    enum Model {
        enum ContentState: Equatable {
            /// 尚未搜索：展示本地搜索历史
            case idle
            case loading
            case content
            /// 五域均为「真无结果」（无域不可用）
            case empty
            case error(ExploreFailure)
        }
    }
}

// MARK: - 搜索 Tab

/// 搜索页 Tab：综合 + 五域分域。
enum ExploreSearchTab: String, CaseIterable, Identifiable, Equatable {
    case all
    case posts
    case users
    case topics
    case groups
    case activities

    var id: String { rawValue }

    /// 对应的搜索域；综合 Tab 为 nil
    var domain: ExploreSearchDomain? {
        switch self {
        case .all: return nil
        case .posts: return .posts
        case .users: return .users
        case .topics: return .topics
        case .groups: return .groups
        case .activities: return .activities
        }
    }

    /// 综合 Tab 每域最多展示条数（超出通过「查看更多」切到分域 Tab）
    static let previewItemLimit = 3
}

// MARK: - 分域追加结果

/// 分域翻页结果：一次只回写命中的那一域，其余域保持既有状态
enum CommunitySearchDomainPage {
    case posts(ExploreSearchPostsViewState)
    case users(ExploreSearchUsersViewState)
    case topics(ExploreSearchTopicsViewState)
    case groups(ExploreSearchGroupsViewState)
    case activities(ExploreSearchActivitiesViewState)

    var tab: ExploreSearchTab {
        switch self {
        case .posts: return .posts
        case .users: return .users
        case .topics: return .topics
        case .groups: return .groups
        case .activities: return .activities
        }
    }
}
