//
//  ExploreViewState.swift
//  iov
//
//  Created by CR IOS-APP-DSN-CR-012 on 2026/11/26.
//

import Foundation

// MARK: - 频道

struct ExploreChannelViewState: Identifiable, Equatable {
    var id: String { code }
    let code: String
    let name: String
    let sortNo: Int
}

// MARK: - 图片

/// 图片：非法 URL / 非法尺寸转为不可用，渲染层不得强制解包
struct ExploreImageViewState: Equatable {
    let url: URL?
    let width: Int?
    let height: Int?
    let mime: String?
    let size: Int64?

    var isAvailable: Bool { url != nil }
}

enum ExploreImageLayout: String, Equatable {
    case single = "SINGLE"
    case twoColumns = "TWO_COLUMNS"
    case oneLargeTwoSmall = "ONE_LARGE_TWO_SMALL"
    case twoByTwo = "TWO_BY_TWO"
    case threeColumns = "THREE_COLUMNS"
    case nineGridWithCount = "NINE_GRID_WITH_COUNT"
}

// MARK: - 跳转目标

struct ArticleRevisionRef: Hashable {
    let articleId: String
    let revisionId: String
}

/// 卡片详情目标（MKT-CMS-DSN-CR-006：TOPIC 目标统一为 CARD）
struct CardRevisionRef: Hashable {
    let cardId: String
    let revisionId: String
}

/// 条目目标：仅做结构化映射；HTTPS / NATIVE 白名单校验由 `ExploreTargetResolver` 负责。
enum ExploreTargetViewState: Equatable {
    case article(ArticleRevisionRef)
    case card(CardRevisionRef)
    case h5(URL)
    case native(routeCode: String, params: [String: String])
    /// 社区帖子（MKT-CMS 输出 POST + postId，不输出 refId）
    case post(postId: String)
    /// 社群（MKT-CMS 输出 GROUP + groupId，不输出 refId）
    case group(groupId: String)
    /// 活动详情（ACTIVITY，MKT-CMS 输出 activityId，不带 revisionId）
    case activity(activityId: String)
    case invalid
}

// MARK: - 社区帖子条目

/// 社区流帖子卡片（COMMUNITY_FEED）：作者字段可缺省，缺失时整段不渲染。
struct ExplorePostItemViewState: Identifiable, Equatable {
    let id: String
    let postId: String
    let userId: String?
    let authorName: String?
    let authorAvatarURL: URL?
    let content: String?
    /// 信息流封面（服务端 cover，可为空）
    let cover: ExploreImageViewState?
    let images: [ExploreImageViewState]
    let imageCount: Int
    let imageLayout: ExploreImageLayout?
    let topics: [String]
    /// 话题引用（IOS-APP-DSN-CR-041）：与 `topics` 并存、按位置对应；
    /// 缺失 / 元素缺 topicId 为退化态（仅展示、不可点击）。
    var topicRefs: [CommunityTopicRefViewState] = []
    let groupId: String?
    let viewCount: Int?
    let likeCount: Int?
    let commentCount: Int?
    let createdAt: Date?
    let target: ExploreTargetViewState
    /// 当前登录用户是否已关注作者（IOS-APP-DSN-CR-034）。
    ///
    /// `nil` = 服务端未提供作者关注态（CMS 探索页信息流 / 搜索结果契约不含个性化状态），
    /// 此时卡片不渲染关注按钮，也不本地猜测；群帖子等 mkt-comm 直连列表由服务端下发真实状态。
    var followed: Bool? = nil
    /// 地点（IOS-APP-DSN-CR-039）：nil / 空 = 未定位（不渲染地点行，不伪造）
    var location: CommunityPostLocation? = nil

    /// 是否具备可展示的只读计数（缺失不渲染，不用 0 冒充）
    var hasMetrics: Bool {
        return likeCount != nil || commentCount != nil
    }

    /// 第 `index` 个话题 chip 的可点击 `topicId`：
    /// 仅当 `topicRefs` 按位置存在且 `topicId` 去空白后非空时返回（否则不可点，不伪造、不回退按名称跳转）。
    func clickableTopicId(at index: Int) -> String? {
        guard index >= 0, topicRefs.indices.contains(index) else { return nil }
        let trimmed = topicRefs[index].topicId.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }

    /// 回写作者关注态（关注 / 取关成功后局部更新，不整页重载）
    func withFollowed(_ value: Bool?) -> ExplorePostItemViewState {
        var copy = self
        copy.followed = value
        return copy
    }
}

/// 社群宫格条目（COMMUNITY_GROUP）
struct ExploreGroupItemViewState: Identifiable, Equatable {
    let id: String
    let groupId: String
    let name: String?
    let groupType: String?
    let avatarURL: URL?
    let description: String?
    let memberCount: Int?
    let vehicleSeriesName: String?
    let target: ExploreTargetViewState
}

// MARK: - 卡片条目

/// 统一卡片条目（CARD）：轮播 / 宫格 / 横向滑动 / 左图右文共用同一快照。
struct ExploreCardItemViewState: Identifiable, Equatable {
    let id: String
    let cardId: String
    let revisionId: String
    let name: String?
    let summary: String?
    /// 封面始终取完整图集首图；详情图集见 `images`
    let cover: ExploreImageViewState?
    /// 详情可见图集（showInDetail=true 子集）
    let images: [ExploreImageViewState]
    let imageCount: Int
    let imageLayout: ExploreImageLayout?
    let target: ExploreTargetViewState
}

struct ExploreArticleCardViewState: Identifiable, Equatable {
    let id: String
    let sortNo: Int
    let title: String?
    let summary: String?
    let authorName: String?
    let authorAvatarURL: URL?
    /// 作者身份徽标（如「车主」）；为空时不渲染，不得由客户端推测
    let authorBadge: String?
    let displayAt: Date?
    let images: [ExploreImageViewState]
    let imageCount: Int
    let imageLayout: ExploreImageLayout?
    /// 点赞数 / 评论数：CMS 可选字段，缺失时不渲染，禁止用 0 冒充
    let likeCount: Int?
    let commentCount: Int?
    let target: ExploreTargetViewState

    /// 是否具备可展示的只读互动指标
    var hasInteractionMetrics: Bool {
        return likeCount != nil || commentCount != nil
    }
}

// MARK: - 组件

/// CARD_GRID 展示样式：内容类型与展示形态解耦（MKT-CMS-DSN-CR-006）
enum ExploreCardGridStyle: Equatable {
    case carousel
    case adaptiveGrid(columns: Int)
    case horizontalScroll
    case imageTextList
}

struct ExploreCardGridComponentViewState: Equatable {
    let style: ExploreCardGridStyle
    /// 轮播间隔（秒），仅 CAROUSEL 使用；其余样式忽略
    let intervalSeconds: Int
    let items: [ExploreCardItemViewState]
}

struct ExploreArticleFeedComponentViewState: Equatable {
    let items: [ExploreArticleCardViewState]
    let hasMore: Bool
    let nextCursor: String?
}

/// 社区流组件（COMMUNITY_FEED）：筛选条件归服务端，客户端只保存当前页与游标。
struct ExploreCommunityFeedComponentViewState: Equatable {
    /// latest / hot；缺失按 latest 展示（不参与请求）
    let sort: String?
    let items: [ExplorePostItemViewState]
    let hasMore: Bool
    let nextCursor: String?
}

/// 社群宫格组件（COMMUNITY_GROUP）：物理分页（page 0 基）。
struct ExploreCommunityGroupComponentViewState: Equatable {
    /// latest / hot 等筛选归服务端；本字段仅透传
    let groupType: String?
    /// 网格列数（CMS 配置 2/3/4，非法回退 2）
    let columns: Int
    let items: [ExploreGroupItemViewState]
    let total: Int
    let page: Int
    let size: Int
    let hasMore: Bool
}

// MARK: - 活动列表（CR-030）

/// 活动列表展示样式（MKT-CMS-DSN-CR-009：仅 ADAPTIVE_GRID / HORIZONTAL_SCROLL / IMAGE_TEXT_LIST）
enum ExploreActivityFeedStyle: Equatable {
    case adaptiveGrid(columns: Int)
    case horizontalScroll
    case imageTextList
}

/// 活动列表条目：封面 / 标题 / 摘要 / 地区 / 起止时间 / phase / 只读计数。
///
/// 纪律：`interactionsUnavailable` 或计数缺失时展示「-」，不得渲染 0 也不得伪造读数。
struct ExploreActivityItemViewState: Identifiable, Equatable {
    let id: String
    let activityId: String
    let title: String?
    let summary: String?
    let cover: ExploreImageViewState?
    let regionText: String?
    let startAt: Date?
    let endAt: Date?
    let phase: ExploreActivityPhase
    /// 缺失 / 互动不可用时为 nil（不渲染 0）
    let likeCount: Int?
    let commentCount: Int?
    /// 互动服务降级标记：为 true 时计数一律展示「-」
    let interactionsUnavailable: Bool
    let target: ExploreTargetViewState

    /// 是否展示只读计数行（互动不可用时也要展示占位「-」，以表达「计数不可用」而非「无互动」）
    var showsMetrics: Bool {
        return interactionsUnavailable || likeCount != nil || commentCount != nil
    }
}

/// 活动列表组件（ACTIVITY_FEED）：页码物理分页（page 0 基，`size` 为服务端下发的页大小）。
struct ExploreActivityFeedComponentViewState: Equatable {
    let style: ExploreActivityFeedStyle
    /// 网格列数：仅 `adaptiveGrid` 使用（CMS 配置 2/3/4，非法回退 2）
    let columns: Int?
    let items: [ExploreActivityItemViewState]
    let total: Int
    let page: Int
    let size: Int
    let hasMore: Bool
}

enum ExploreComponentContentViewState: Equatable {
    case cardGrid(ExploreCardGridComponentViewState)
    case articleFeed(ExploreArticleFeedComponentViewState)
    case communityFeed(ExploreCommunityFeedComponentViewState)
    case communityGroup(ExploreCommunityGroupComponentViewState)
    case activityFeed(ExploreActivityFeedComponentViewState)
    case unknown
}

struct ExploreComponentViewState: Identifiable, Equatable {
    let id: String
    let sortNo: Int
    let title: String?
    let content: ExploreComponentContentViewState
}

// MARK: - 页面

struct ExplorePageViewState: Equatable {
    let schemaVersion: Int
    let channelCode: String
    let channelName: String
    let releaseId: String
    let publishedAt: Date?
    let components: [ExploreComponentViewState]

    /// 是否存在可渲染组件（未知组件不参与页面空态判定）
    var hasRenderableComponent: Bool {
        components.contains { component in
            if case .unknown = component.content {
                return false
            }
            return true
        }
    }

    func feed(componentId: String) -> ExploreArticleFeedComponentViewState? {
        guard let component = components.first(where: { $0.id == componentId }),
              case let .articleFeed(feed) = component.content else {
            return nil
        }
        return feed
    }

    /// 回写社区流中某个作者的关注态（关注 / 取关成功后局部更新卡片，不整页重载）
    func applyingAuthorFollow(followed: Bool, userId: String) -> ExplorePageViewState {
        let updated = components.map { component -> ExploreComponentViewState in
            guard case let .communityFeed(feed) = component.content else { return component }
            let updatedFeed = ExploreCommunityFeedComponentViewState(
                sort: feed.sort,
                items: feed.items.map { $0.userId == userId ? $0.withFollowed(followed) : $0 },
                hasMore: feed.hasMore,
                nextCursor: feed.nextCursor
            )
            return ExploreComponentViewState(id: component.id,
                                             sortNo: component.sortNo,
                                             title: component.title,
                                             content: .communityFeed(updatedFeed))
        }
        return ExplorePageViewState(schemaVersion: schemaVersion,
                                    channelCode: channelCode,
                                    channelName: channelName,
                                    releaseId: releaseId,
                                    publishedAt: publishedAt,
                                    components: updated)
    }

    func communityFeed(componentId: String) -> ExploreCommunityFeedComponentViewState? {
        guard let component = components.first(where: { $0.id == componentId }),
              case let .communityFeed(feed) = component.content else {
            return nil
        }
        return feed
    }

    func communityGroup(componentId: String) -> ExploreCommunityGroupComponentViewState? {
        guard let component = components.first(where: { $0.id == componentId }),
              case let .communityGroup(group) = component.content else {
            return nil
        }
        return group
    }

    func activityFeed(componentId: String) -> ExploreActivityFeedComponentViewState? {
        guard let component = components.first(where: { $0.id == componentId }),
              case let .activityFeed(feed) = component.content else {
            return nil
        }
        return feed
    }
}

// MARK: - 文章详情

enum ExploreArticleBody: Equatable {
    case officialHTML(String)
    case ugcReference(sourceContentId: String?, nativeRouteCode: String?)
}

struct ExploreArticleDetailViewState: Equatable {
    let articleId: String
    let revisionId: String
    let title: String?
    let summary: String?
    let cover: ExploreImageViewState?
    let images: [ExploreImageViewState]
    let imageCount: Int
    let imageLayout: ExploreImageLayout?
    let authorName: String?
    let authorAvatarURL: URL?
    let displayAt: Date?
    let body: ExploreArticleBody

    /// 详情顶部轮播用图：过滤非法 URL；图集全部不可用时退回兼容 cover
    var galleryImages: [ExploreImageViewState] {
        let available = images.filter(\.isAvailable)
        if !available.isEmpty { return available }
        if let cover = cover, cover.isAvailable { return [cover] }
        return []
    }
}

// MARK: - 卡片详情

/// 统一卡片详情（原专题详情，MKT-CMS-DSN-CR-006 收敛为卡片）。
struct ExploreCardDetailViewState: Equatable {
    let cardId: String
    let revisionId: String
    let name: String?
    let summary: String?
    /// 兼容元数据，不再作为新契约详情图集的隐式数据源
    let cover: ExploreImageViewState?
    let images: [ExploreImageViewState]
    let imageCount: Int
    let imageLayout: ExploreImageLayout?
    /// 卡片跳转目标（为空时服务端回退为卡片自身详情）
    let target: ExploreTargetViewState
    let items: [ExploreArticleCardViewState]
    let hasMore: Bool
    let nextCursor: String?

    /// 详情顶部轮播用图：过滤非法 URL，避免占位图进入轮播
    var galleryImages: [ExploreImageViewState] {
        return images.filter(\.isAvailable)
    }
}

// MARK: - 活动详情（IOS-APP-DSN-CR-027）

/// 活动展示状态：服务端按 `startAt / endAt` 实时推导，客户端只做展示。
enum ExploreActivityPhase: Equatable {
    case upcoming
    case ongoing
    case ended
    /// 未识别取值保留原值，不猜测为相邻状态
    case unknown(raw: String)

    static func parse(_ raw: String?) -> ExploreActivityPhase {
        let value = (raw ?? "").trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
        switch value {
        case "UPCOMING": return .upcoming
        case "ONGOING": return .ongoing
        case "ENDED": return .ended
        default: return .unknown(raw: value.isEmpty ? "-" : value)
        }
    }
}

/// 活动详情（`GET /api/mobile/activity/v1/activities/{activityId}`）。
///
/// 纪律：内容与 `commentable / likeable / phase` 以 CMS 详情为准；
/// 实时计数与 `liked` 以 mkt-comm `interaction/stat` 为准；
/// `interactionsUnavailable` 时计数为 nil，不得渲染成 0。
struct ExploreActivityDetailViewState: Equatable {
    let activityId: String
    let revisionId: String
    let revisionNo: Int?
    let phase: ExploreActivityPhase
    let title: String?
    let summary: String?
    let regionText: String?
    let startAt: Date?
    let endAt: Date?
    /// CMS 权威开关（mkt-comm 快照为 nil 时回退值）
    let commentable: Bool?
    let likeable: Bool?
    let contentType: String?
    let contentHash: String?
    let cover: ExploreImageViewState?
    let images: [ExploreImageViewState]
    let imageCount: Int
    let imageLayout: ExploreImageLayout?
    /// 官方正文（CMS 已清洗 HTML），nil 时不渲染正文区
    let bodyHTML: String?
    let likeCount: Int?
    let commentCount: Int?
    let interactionsUnavailable: Bool

    /// 详情顶部轮播用图：过滤非法 URL
    var galleryImages: [ExploreImageViewState] {
        return images.filter(\.isAvailable)
    }

    /// 是否具备可展示的只读互动计数（缺失不渲染，不用 0 冒充）
    var hasInteractionMetrics: Bool {
        return likeCount != nil || commentCount != nil
    }
}

// MARK: - 分页结果

struct ExploreFeedPageViewState: Equatable {
    let releaseId: String
    let componentId: String
    let items: [ExploreArticleCardViewState]
    let hasMore: Bool
    let nextCursor: String?
}

struct ExploreCommunityFeedPageViewState: Equatable {
    let releaseId: String
    let componentId: String
    let sort: String?
    let items: [ExplorePostItemViewState]
    let hasMore: Bool
    let nextCursor: String?
}

struct ExploreCommunityGroupPageViewState: Equatable {
    let releaseId: String
    let componentId: String
    let items: [ExploreGroupItemViewState]
    let total: Int
    let page: Int
    let size: Int
    let hasMore: Bool
}

/// 活动列表翻页（CR-030）：页码物理分页，`hasMore` 以服务端字段为准。
struct ExploreActivityFeedPageViewState: Equatable {
    let releaseId: String
    let componentId: String
    let items: [ExploreActivityItemViewState]
    let total: Int
    let page: Int
    let size: Int
    let hasMore: Bool
}

// MARK: - 错误与状态

enum ExploreFailure: Error, Equatable {
    case network
    case serviceUnavailable
    case contentUnavailable
    case noContent
    case invalidArgument
    case releaseChanged
    case unsupportedSchemaVersion(Int)
    case invalidResponse
    case invalidTarget
    case unauthorized
    case unknown
}

enum ExploreContentState: Equatable {
    case loading
    case content
    case empty
    case error(ExploreFailure)
}

enum ExplorePresentationError: Equatable {
    case refresh(ExploreFailure)
    case feed(componentId: String, failure: ExploreFailure)
    case target(ExploreFailure)
}
