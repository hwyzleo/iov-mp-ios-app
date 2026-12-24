//
//  ExploreBean.swift
//  iov
//
//  Created by CR IOS-APP-DSN-CR-012 on 2026/11/26.
//

import Foundation

// MARK: - 频道

/// 探索页频道（`GET /api/mobile/explore/v1/channels`）
struct ExploreChannelDTO: Codable, Equatable {
    var code: String
    var name: String
    var sortNo: Int?

    enum CodingKeys: String, CodingKey {
        case code, name, sortNo
    }
}

// MARK: - 页面

/// 页面内嵌频道（不含排序，排序由频道接口提供）
struct ExplorePageChannelDTO: Codable, Equatable {
    var code: String?
    var name: String?

    enum CodingKeys: String, CodingKey {
        case code, name
    }
}

/// 当前页面（`GET /api/mobile/explore/v1/pages/current`）
struct ExplorePageDTO: Codable {
    var schemaVersion: Int?
    var channel: ExplorePageChannelDTO?
    var releaseId: String?
    var publishedAt: String?
    var components: [ExploreComponentDTO]?

    enum CodingKeys: String, CodingKey {
        case schemaVersion, channel, releaseId, publishedAt, components
    }
}

/// 组件：配置字段与组件平铺，没有嵌套 `config`
struct ExploreComponentDTO: Codable {
    var type: String?
    var componentId: String?
    var sortNo: Int?
    var title: String?
    var style: String?
    var columns: Int?
    var intervalSeconds: Int?
    var items: [ExploreItemDTO]?
    var hasMore: Bool?
    var nextCursor: String?

    // COMMUNITY_FEED / COMMUNITY_GROUP（MKT-CMS-DSN-CR-007 平铺配置与分页元数据）
    /// 社区流排序（latest / hot），缺失按 latest
    var sort: String?
    /// 社群筛选的群类型（CAR_FRIEND / INTEREST），可空表示不筛选
    var groupType: String?
    /// 物理分页总条数（仅 COMMUNITY_GROUP）
    var total: Int?
    /// 物理分页页码（仅 COMMUNITY_GROUP，0 基）
    var page: Int?
    /// 物理分页页大小（仅 COMMUNITY_GROUP）
    var size: Int?
    /// 社区服务不可用时组件级降级标记（items 为空，不得伪造末页）
    var unavailable: Bool?
    /// 活动列表首屏条数约束（仅 ACTIVITY_FEED，服务端已收敛到 1...20；客户端只透传不校验）
    var maxItems: Int?

    enum CodingKeys: String, CodingKey {
        case type, componentId, sortNo, title, style, columns, intervalSeconds
        case items, hasMore, nextCursor
        case sort, groupType, total, page, size, unavailable
        case maxItems
    }
}

/// 条目：ARTICLE / CARD 字段并集，全部按可选处理。
struct ExploreItemDTO: Codable {
    var schemaVersion: Int?
    var itemType: String?
    var itemId: String?
    var sortNo: Int?
    var target: ExploreTargetDTO?

    // ARTICLE
    var articleId: String?
    var revisionId: String?
    var sourceType: String?
    var title: String?
    var summary: String?
    var cover: ExploreImageDTO?
    var images: [ExploreImageDTO]?
    var imageCount: Int?
    var imageLayout: String?
    var authorName: String?
    var authorAvatarUrl: String?
    var displayAt: String?
    /// 作者身份徽标（如「车主」）；CMS 未提供时卡片不渲染徽标
    var authorBadge: String?
    /// 点赞数 / 评论数：只做只读展示，缺失时不渲染，不得用 0 冒充
    var likeCount: Int?
    var commentCount: Int?

    // CARD
    var cardId: String?
    var name: String?

    // POST（社区帖子，MKT-CMS-DSN-CR-007）
    var postId: String?
    var userId: String?
    var content: String?
    var topics: [String]?
    /// 话题引用（IOS-APP-DSN-CR-041，mkt-cms 透传 mkt-comm）：缺失为空数组、元素非法不丢弃整页
    var topicRefs: [CommTopicRefDTO]
    var groupId: String?
    var viewCount: Int?
    var createdAt: String?
    /// 地点（CMS 透传 mkt-comm location；nil = 未定位）
    var location: CommPostLocationDTO?
    /// 作者关注态（可选；CMS 契约暂未下发，缺失即 nil → 卡片不渲染关注按钮、不伪造）
    var followed: Bool?

    // GROUP（社群，MKT-CMS-DSN-CR-007）
    var groupType: String?
    var avatar: String?
    var description: String?
    var memberCount: Int?
    var vehicleSeriesId: String?
    var vehicleSeriesName: String?

    // ACTIVITY（探索页活动列表条目，MKT-CMS-DSN-CR-009）
    // 活动条目由 CMS 读取时实时生成，不带 itemType / itemId（标识见 activityId）。
    var activityId: String?
    /// 活动地区文案（服务端原值，客户端只展示）
    var regionText: String?
    var startAt: String?
    var endAt: String?
    /// UPCOMING / ONGOING / ENDED（服务端按 startAt/endAt 实时推导）
    var phase: String?
    /// 互动计数不可用（mkt-comm 降级）：为 true 时计数为 null，不得渲染 0
    var interactionsUnavailable: Bool?

    enum CodingKeys: String, CodingKey {
        case schemaVersion, itemType, itemId, sortNo, target
        case articleId, revisionId, sourceType, title, summary, cover, images
        case imageCount, imageLayout, authorName, authorAvatarUrl, displayAt
        case authorBadge, likeCount, commentCount
        case cardId, name
        case postId, userId, content, topics, topicRefs, groupId, viewCount, createdAt, location, followed
        case groupType, avatar, description, memberCount, vehicleSeriesId, vehicleSeriesName
        case activityId, regionText, startAt, endAt, phase, interactionsUnavailable
    }

    /// 自定义解码（CR-041）：仅 `topicRefs` 做元素级容错（非法元素丢弃），
    /// 其余字段保持原合成口径（可选字段缺失 / null 为 nil，类型不符令整页解码失败）。
    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        schemaVersion = try container.decodeIfPresent(Int.self, forKey: .schemaVersion)
        itemType = try container.decodeIfPresent(String.self, forKey: .itemType)
        itemId = try container.decodeIfPresent(String.self, forKey: .itemId)
        sortNo = try container.decodeIfPresent(Int.self, forKey: .sortNo)
        target = try container.decodeIfPresent(ExploreTargetDTO.self, forKey: .target)

        articleId = try container.decodeIfPresent(String.self, forKey: .articleId)
        revisionId = try container.decodeIfPresent(String.self, forKey: .revisionId)
        sourceType = try container.decodeIfPresent(String.self, forKey: .sourceType)
        title = try container.decodeIfPresent(String.self, forKey: .title)
        summary = try container.decodeIfPresent(String.self, forKey: .summary)
        cover = try container.decodeIfPresent(ExploreImageDTO.self, forKey: .cover)
        images = try container.decodeIfPresent([ExploreImageDTO].self, forKey: .images)
        imageCount = try container.decodeIfPresent(Int.self, forKey: .imageCount)
        imageLayout = try container.decodeIfPresent(String.self, forKey: .imageLayout)
        authorName = try container.decodeIfPresent(String.self, forKey: .authorName)
        authorAvatarUrl = try container.decodeIfPresent(String.self, forKey: .authorAvatarUrl)
        displayAt = try container.decodeIfPresent(String.self, forKey: .displayAt)
        authorBadge = try container.decodeIfPresent(String.self, forKey: .authorBadge)
        likeCount = try container.decodeIfPresent(Int.self, forKey: .likeCount)
        commentCount = try container.decodeIfPresent(Int.self, forKey: .commentCount)

        cardId = try container.decodeIfPresent(String.self, forKey: .cardId)
        name = try container.decodeIfPresent(String.self, forKey: .name)

        postId = try container.decodeIfPresent(String.self, forKey: .postId)
        userId = try container.decodeIfPresent(String.self, forKey: .userId)
        content = try container.decodeIfPresent(String.self, forKey: .content)
        topics = try container.decodeIfPresent([String].self, forKey: .topics)
        topicRefs = TolerantArrayDecoding.decode(container, forKey: .topicRefs)
        groupId = try container.decodeIfPresent(String.self, forKey: .groupId)
        viewCount = try container.decodeIfPresent(Int.self, forKey: .viewCount)
        createdAt = try container.decodeIfPresent(String.self, forKey: .createdAt)
        location = try container.decodeIfPresent(CommPostLocationDTO.self, forKey: .location)
        followed = try container.decodeIfPresent(Bool.self, forKey: .followed)

        groupType = try container.decodeIfPresent(String.self, forKey: .groupType)
        avatar = try container.decodeIfPresent(String.self, forKey: .avatar)
        description = try container.decodeIfPresent(String.self, forKey: .description)
        memberCount = try container.decodeIfPresent(Int.self, forKey: .memberCount)
        vehicleSeriesId = try container.decodeIfPresent(String.self, forKey: .vehicleSeriesId)
        vehicleSeriesName = try container.decodeIfPresent(String.self, forKey: .vehicleSeriesName)

        activityId = try container.decodeIfPresent(String.self, forKey: .activityId)
        regionText = try container.decodeIfPresent(String.self, forKey: .regionText)
        startAt = try container.decodeIfPresent(String.self, forKey: .startAt)
        endAt = try container.decodeIfPresent(String.self, forKey: .endAt)
        phase = try container.decodeIfPresent(String.self, forKey: .phase)
        interactionsUnavailable = try container.decodeIfPresent(Bool.self, forKey: .interactionsUnavailable)
    }
}

/// 图片（非法 URL / 尺寸由映射层转为不可用，不在 DTO 强制解包）
struct ExploreImageDTO: Codable, Equatable {
    var url: String?
    var width: Int?
    var height: Int?
    var mime: String?
    var size: Int64?

    enum CodingKeys: String, CodingKey {
        case url, width, height, mime, size
    }
}

/// 类型化跳转目标（判别联合）
struct ExploreTargetDTO: Codable {
    var type: String?
    var articleId: String?
    var revisionId: String?
    var cardId: String?
    /// 社区帖子目标标识（POST，MKT-CMS 输出 postId，不输出 refId）
    var postId: String?
    /// 社群目标标识（GROUP，MKT-CMS 输出 groupId，不输出 refId）
    var groupId: String?
    /// 活动目标标识（ACTIVITY，MKT-CMS 输出 activityId，不带 revisionId）
    var activityId: String?
    var url: String?
    var routeCode: String?
    var params: [String: String]?

    enum CodingKeys: String, CodingKey {
        case type, articleId, revisionId, cardId, postId, groupId, activityId, url, routeCode, params
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        type = try container.decodeIfPresent(String.self, forKey: .type)
        articleId = try container.decodeIfPresent(String.self, forKey: .articleId)
        revisionId = try container.decodeIfPresent(String.self, forKey: .revisionId)
        cardId = try container.decodeIfPresent(String.self, forKey: .cardId)
        postId = try container.decodeIfPresent(String.self, forKey: .postId)
        groupId = try container.decodeIfPresent(String.self, forKey: .groupId)
        activityId = try container.decodeIfPresent(String.self, forKey: .activityId)
        url = try container.decodeIfPresent(String.self, forKey: .url)
        routeCode = try container.decodeIfPresent(String.self, forKey: .routeCode)
        // 参数必须是字符串键值；非法结构只让目标不可解析，不让整页解析失败
        params = try? container.decodeIfPresent([String: String].self, forKey: .params)
    }
}

// MARK: - 文章详情

struct ExploreArticleDetailDTO: Codable {
    var articleId: String?
    var revisionId: String?
    var sourceType: String?
    var title: String?
    var summary: String?
    var cover: ExploreImageDTO?
    var images: [ExploreImageDTO]?
    var imageCount: Int?
    var imageLayout: String?
    var authorName: String?
    var authorAvatarUrl: String?
    var displayAt: String?
    var contentHash: String?
    var publishedAt: String?
    var contentType: String?
    var body: String?
    var sourceContentId: String?
    var nativeRouteCode: String?

    enum CodingKeys: String, CodingKey {
        case articleId, revisionId, sourceType, title, summary, cover, images
        case imageCount, imageLayout, authorName, authorAvatarUrl, displayAt
        case contentHash, publishedAt, contentType, body
        case sourceContentId, nativeRouteCode
    }
}

// MARK: - 卡片详情

/// 统一卡片详情（`GET /api/mobile/explore/v1/cards/{cardId}/revisions/{revisionId}`）
struct ExploreCardDetailDTO: Codable {
    var cardId: String?
    var revisionId: String?
    var name: String?
    var summary: String?
    var cover: ExploreImageDTO?
    /// 详情可见图集：nil 表示旧服务未提供（可用 cover 单图兼容），[] 表示新契约明确无详情图
    var images: [ExploreImageDTO]?
    var imageCount: Int?
    var imageLayout: String?
    var target: ExploreTargetDTO?
    var items: [ExploreItemDTO]?
    var hasMore: Bool?
    var nextCursor: String?

    enum CodingKeys: String, CodingKey {
        case cardId, revisionId, name, summary, cover
        case images, imageCount, imageLayout
        case target, items, hasMore, nextCursor
    }
}

// MARK: - 信息流分页

struct ExploreFeedPageDTO: Codable {
    var releaseId: String?
    var componentId: String?
    var items: [ExploreItemDTO]?
    var hasMore: Bool?
    var nextCursor: String?

    enum CodingKeys: String, CodingKey {
        case releaseId, componentId, items, hasMore, nextCursor
    }
}

// MARK: - 社区分页

/// 社区流翻页（`GET /api/mobile/explore/v1/community-feed`）
struct ExploreCommunityFeedPageDTO: Codable {
    var releaseId: String?
    var componentId: String?
    /// latest / hot
    var sort: String?
    var items: [ExploreItemDTO]?
    var hasMore: Bool?
    var nextCursor: String?

    enum CodingKeys: String, CodingKey {
        case releaseId, componentId, sort, items, hasMore, nextCursor
    }
}

/// 社群宫格翻页（`GET /api/mobile/explore/v1/community-groups`）
struct ExploreCommunityGroupPageDTO: Codable {
    var releaseId: String?
    var componentId: String?
    var items: [ExploreItemDTO]?
    var total: Int?
    var page: Int?
    var size: Int?
    var hasMore: Bool?

    enum CodingKeys: String, CodingKey {
        case releaseId, componentId, items, total, page, size, hasMore
    }
}

// MARK: - 活动列表分页（IOS-APP-DSN-CR-030）

/// 活动列表翻页（`GET /api/mobile/explore/v1/activity-feed`，页码物理分页，page 0 基）
struct ExploreActivityFeedPageDTO: Codable {
    var releaseId: String?
    var componentId: String?
    var items: [ExploreItemDTO]?
    var total: Int?
    var page: Int?
    var size: Int?
    var hasMore: Bool?

    enum CodingKeys: String, CodingKey {
        case releaseId, componentId, items, total, page, size, hasMore
    }
}

// MARK: - 活动详情（IOS-APP-DSN-CR-027）

/// 活动当前发布修订（`data.published` 嵌套对象，MKT-CMS-DSN-CR-008 §21）。
/// 字段与 CMS `ActivityWebAssembler#revisionView` 一一对应；全部按可选处理。
struct ExploreActivityPublishedDTO: Codable {
    var revisionId: String?
    var revisionNo: Int?
    var title: String?
    var summary: String?
    var regionText: String?
    /// ISO-8601（CMS `write-dates-as-timestamps: false`），解析走 `TspManager.parseTimestamp`
    var startAt: String?
    var endAt: String?
    var commentable: Bool?
    var likeable: Bool?
    var contentType: String?
    var contentHash: String?
    var cover: ExploreImageDTO?
    var images: [ExploreImageDTO]?
    var imageCount: Int?
    var imageLayout: String?
    var body: String?

    enum CodingKeys: String, CodingKey {
        case revisionId, revisionNo, title, summary, regionText, startAt, endAt
        case commentable, likeable, contentType, contentHash
        case cover, images, imageCount, imageLayout, body
    }
}

/// 活动详情（`GET /api/mobile/activity/v1/activities/{activityId}`）。
/// 互动计数由 CMS 批量读取 mkt-comm；不可用时为 nil 且 `interactionsUnavailable=true`，
/// 客户端不得把 nil 渲染成 0。
struct ExploreActivityDetailDTO: Codable {
    var activityId: String?
    /// UPCOMING / ONGOING / ENDED
    var phase: String?
    var published: ExploreActivityPublishedDTO?
    /// 服务端为 Long；缺失/null 表示互动计数不可用（不得渲染为 0）
    var likeCount: Int64?
    var commentCount: Int64?
    var interactionsUnavailable: Bool?

    enum CodingKeys: String, CodingKey {
        case activityId, phase, published
        case likeCount, commentCount, interactionsUnavailable
    }
}
