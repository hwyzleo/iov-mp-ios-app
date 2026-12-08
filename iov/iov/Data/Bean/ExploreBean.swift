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

    enum CodingKeys: String, CodingKey {
        case type, componentId, sortNo, title, style, columns, intervalSeconds
        case items, hasMore, nextCursor
        case sort, groupType, total, page, size, unavailable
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
    var groupId: String?
    var viewCount: Int?
    var createdAt: String?

    // GROUP（社群，MKT-CMS-DSN-CR-007）
    var groupType: String?
    var avatar: String?
    var description: String?
    var memberCount: Int?
    var vehicleSeriesId: String?
    var vehicleSeriesName: String?

    enum CodingKeys: String, CodingKey {
        case schemaVersion, itemType, itemId, sortNo, target
        case articleId, revisionId, sourceType, title, summary, cover, images
        case imageCount, imageLayout, authorName, authorAvatarUrl, displayAt
        case authorBadge, likeCount, commentCount
        case cardId, name
        case postId, userId, content, topics, groupId, viewCount, createdAt
        case groupType, avatar, description, memberCount, vehicleSeriesId, vehicleSeriesName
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
    var url: String?
    var routeCode: String?
    var params: [String: String]?

    enum CodingKeys: String, CodingKey {
        case type, articleId, revisionId, cardId, postId, groupId, url, routeCode, params
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        type = try container.decodeIfPresent(String.self, forKey: .type)
        articleId = try container.decodeIfPresent(String.self, forKey: .articleId)
        revisionId = try container.decodeIfPresent(String.self, forKey: .revisionId)
        cardId = try container.decodeIfPresent(String.self, forKey: .cardId)
        postId = try container.decodeIfPresent(String.self, forKey: .postId)
        groupId = try container.decodeIfPresent(String.self, forKey: .groupId)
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
