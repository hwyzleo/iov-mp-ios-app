//
//  ExploreSearchBean.swift
//  iov
//
//  Created by CR IOS-APP-DSN-CR-031 on 2026/12/11.
//

import Foundation

// MARK: - 聚合搜索（`GET /api/mobile/explore/v1/search`）

/// 五域聚合搜索响应（MKT-CMS-DSN-CR-011 / D-031）。
///
/// 契约事实（与 mkt-cms `MobileExploreSearchController` + `ExploreSearchAppService` 一一对应）：
/// - 五域键固定为 `posts / users / topics / groups / activities`；
/// - 每域 `{items, total, page, size, hasMore, unavailable}`，域不可用时 `items=[]` 且 `unavailable=true`；
/// - 搜索与发布版本无关：不返回 ETag，不接收 `releaseId / componentId`；
/// - 条目**不返回跳转目标**，客户端按各域标识合成路由（见 `ExploreSearchMapper`）。
struct ExploreSearchDTO: Codable {
    var keyword: String?
    var posts: ExploreSearchDomainDTO<ExploreSearchPostDTO>?
    var users: ExploreSearchDomainDTO<ExploreSearchUserDTO>?
    var topics: ExploreSearchDomainDTO<ExploreSearchTopicDTO>?
    var groups: ExploreSearchDomainDTO<ExploreSearchGroupDTO>?
    var activities: ExploreSearchDomainDTO<ExploreSearchActivityDTO>?

    enum CodingKeys: String, CodingKey {
        case keyword, posts, users, topics, groups, activities
    }

    init(keyword: String? = nil,
         posts: ExploreSearchDomainDTO<ExploreSearchPostDTO>? = nil,
         users: ExploreSearchDomainDTO<ExploreSearchUserDTO>? = nil,
         topics: ExploreSearchDomainDTO<ExploreSearchTopicDTO>? = nil,
         groups: ExploreSearchDomainDTO<ExploreSearchGroupDTO>? = nil,
         activities: ExploreSearchDomainDTO<ExploreSearchActivityDTO>? = nil) {
        self.keyword = keyword
        self.posts = posts
        self.users = users
        self.topics = topics
        self.groups = groups
        self.activities = activities
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        keyword = try? container.decodeIfPresent(String.self, forKey: .keyword)
        // 单域结构异常只让该域缺失（下游按 unavailable 处理），不得让整次搜索解码失败
        posts = try? container.decodeIfPresent(ExploreSearchDomainDTO<ExploreSearchPostDTO>.self, forKey: .posts)
        users = try? container.decodeIfPresent(ExploreSearchDomainDTO<ExploreSearchUserDTO>.self, forKey: .users)
        topics = try? container.decodeIfPresent(ExploreSearchDomainDTO<ExploreSearchTopicDTO>.self, forKey: .topics)
        groups = try? container.decodeIfPresent(ExploreSearchDomainDTO<ExploreSearchGroupDTO>.self, forKey: .groups)
        activities = try? container.decodeIfPresent(ExploreSearchDomainDTO<ExploreSearchActivityDTO>.self, forKey: .activities)
    }
}

/// 单域分页结果。
///
/// 纪律：`unavailable=true` 与「真无结果（total=0 且 unavailable=false）」必须显式区分，
/// 不得用空列表伪装不可用。
struct ExploreSearchDomainDTO<Item: Codable>: Codable {
    var items: [Item]?
    /// 服务端 `long`：域不可用时为 0（无业务含义）
    var total: Int64?
    var page: Int?
    var size: Int?
    var hasMore: Bool?
    var unavailable: Bool?

    enum CodingKeys: String, CodingKey {
        case items, total, page, size, hasMore, unavailable
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        // 单域结构异常不得让另外四域一起丢失：逐字段容错
        items = try? container.decodeIfPresent([Item].self, forKey: .items)
        total = TolerantNumber.int64(container, forKey: .total)
        page = ExploreSearchDecoding.int(container, forKey: .page)
        size = ExploreSearchDecoding.int(container, forKey: .size)
        hasMore = TolerantNumber.bool(container, forKey: .hasMore)
        unavailable = TolerantNumber.bool(container, forKey: .unavailable)
    }
}

// MARK: - 帖子域

/// 帖子检索条目（字段沿用 mkt-comm 搜索契约）。
///
/// 注意：图片只有 URL，没有宽高/大小元数据；不返回个性化互动状态与 `target`。
struct ExploreSearchPostDTO: Codable {
    var postId: String?
    var userId: String?
    var authorName: String?
    var authorAvatarUrl: String?
    var content: String?
    /// 图片 URL 列表（仅 URL）
    var images: [String]
    var topics: [String]
    /// 话题引用（IOS-APP-DSN-CR-041，mkt-cms 透传 mkt-comm）；非法元素丢弃
    var topicRefs: [CommTopicRefDTO]
    var groupId: String?
    var viewCount: Int64?
    var likeCount: Int64?
    var commentCount: Int64?
    /// 地点（CMS 透传 mkt-comm location；nil = 未定位）
    var location: CommPostLocationDTO?
    /// 服务端原始时间文本（ISO-8601），解析交给映射层
    var createdAt: String?

    enum CodingKeys: String, CodingKey {
        case postId, userId, authorName, authorAvatarUrl, content, images, topics, topicRefs
        case groupId, viewCount, likeCount, commentCount, location, createdAt
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        postId = TolerantNumber.nonEmptyString(container, forKey: .postId)
        userId = TolerantNumber.nonEmptyString(container, forKey: .userId)
        authorName = TolerantNumber.nonEmptyString(container, forKey: .authorName)
        authorAvatarUrl = TolerantNumber.nonEmptyString(container, forKey: .authorAvatarUrl)
        content = TolerantNumber.nonEmptyString(container, forKey: .content)
        // 元素级容错：非字符串元素丢弃，不因单个脏值丢掉整组图片 / 话题
        images = ExploreSearchDecoding.stringArray(container, forKey: .images)
        topics = ExploreSearchDecoding.stringArray(container, forKey: .topics)
        topicRefs = TolerantArrayDecoding.decode(container, forKey: .topicRefs)
        groupId = TolerantNumber.nonEmptyString(container, forKey: .groupId)
        viewCount = TolerantNumber.int64(container, forKey: .viewCount)
        likeCount = TolerantNumber.int64(container, forKey: .likeCount)
        commentCount = TolerantNumber.int64(container, forKey: .commentCount)
        location = try? container.decodeIfPresent(CommPostLocationDTO.self, forKey: .location)
        createdAt = TolerantNumber.timestampText(container, forKey: .createdAt)
    }
}

// MARK: - 用户域

/// 用户检索条目：只有 `userId / nickname / avatarUrl`，不含任何敏感个人信息。
struct ExploreSearchUserDTO: Codable {
    var userId: String?
    var nickname: String?
    var avatarUrl: String?

    enum CodingKeys: String, CodingKey {
        case userId, nickname, avatarUrl
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        userId = TolerantNumber.nonEmptyString(container, forKey: .userId)
        nickname = TolerantNumber.nonEmptyString(container, forKey: .nickname)
        avatarUrl = TolerantNumber.nonEmptyString(container, forKey: .avatarUrl)
    }
}

// MARK: - 话题域

/// 话题检索条目（字段沿用 mkt-comm 搜索契约）。
struct ExploreSearchTopicDTO: Codable {
    var topicId: String?
    var name: String?
    var postCount: Int?

    enum CodingKeys: String, CodingKey {
        case topicId, name, postCount
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        topicId = TolerantNumber.nonEmptyString(container, forKey: .topicId)
        name = TolerantNumber.nonEmptyString(container, forKey: .name)
        postCount = ExploreSearchDecoding.int(container, forKey: .postCount)
    }
}

// MARK: - 群组域

/// 群组检索条目（字段沿用 mkt-comm 搜索契约）。
struct ExploreSearchGroupDTO: Codable {
    var groupId: String?
    var name: String?
    var groupType: String?
    var avatar: String?
    var description: String?
    var memberCount: Int64?
    var vehicleSeriesId: String?
    var vehicleSeriesName: String?

    enum CodingKeys: String, CodingKey {
        case groupId, name, groupType, avatar, description
        case memberCount, vehicleSeriesId, vehicleSeriesName
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        groupId = TolerantNumber.nonEmptyString(container, forKey: .groupId)
        name = TolerantNumber.nonEmptyString(container, forKey: .name)
        groupType = TolerantNumber.nonEmptyString(container, forKey: .groupType)
        avatar = TolerantNumber.nonEmptyString(container, forKey: .avatar)
        description = TolerantNumber.nonEmptyString(container, forKey: .description)
        memberCount = TolerantNumber.int64(container, forKey: .memberCount)
        vehicleSeriesId = TolerantNumber.nonEmptyString(container, forKey: .vehicleSeriesId)
        vehicleSeriesName = TolerantNumber.nonEmptyString(container, forKey: .vehicleSeriesName)
    }
}

// MARK: - 活动域

/// 活动检索条目：字段与探索页活动列表条目一致（读取时生成，不物化）。
///
/// 互动计数来自 mkt-comm，不可用时为 `null` 且 `interactionsUnavailable=true`，不得伪造 0。
struct ExploreSearchActivityDTO: Codable {
    var activityId: String?
    var title: String?
    var summary: String?
    /// 封面（有序图集首图；无图为 null）
    var cover: ExploreImageDTO?
    var regionText: String?
    var startAt: String?
    var endAt: String?
    /// UPCOMING / ONGOING（搜索只返回未结束活动）
    var phase: String?
    var likeCount: Int64?
    var commentCount: Int64?
    var interactionsUnavailable: Bool?

    enum CodingKeys: String, CodingKey {
        case activityId, title, summary, cover, regionText, startAt, endAt, phase
        case likeCount, commentCount, interactionsUnavailable
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        activityId = TolerantNumber.nonEmptyString(container, forKey: .activityId)
        title = TolerantNumber.nonEmptyString(container, forKey: .title)
        summary = TolerantNumber.nonEmptyString(container, forKey: .summary)
        cover = try? container.decodeIfPresent(ExploreImageDTO.self, forKey: .cover)
        regionText = TolerantNumber.nonEmptyString(container, forKey: .regionText)
        startAt = TolerantNumber.timestampText(container, forKey: .startAt)
        endAt = TolerantNumber.timestampText(container, forKey: .endAt)
        phase = TolerantNumber.nonEmptyString(container, forKey: .phase)
        likeCount = TolerantNumber.int64(container, forKey: .likeCount)
        commentCount = TolerantNumber.int64(container, forKey: .commentCount)
        interactionsUnavailable = TolerantNumber.bool(container, forKey: .interactionsUnavailable)
    }
}

// MARK: - 解码辅助

enum ExploreSearchDecoding {

    /// 小整数容错（页码 / 页大小 / 话题帖子数）：非数值返回 nil，不做语义猜测
    static func int<K: CodingKey>(_ container: KeyedDecodingContainer<K>, forKey key: K) -> Int? {
        guard let value = TolerantNumber.int64(container, forKey: key) else { return nil }
        return Int(clamping: value)
    }

    /// 字符串数组元素级容错：`null` / 数字 / 对象元素一律丢弃
    static func stringArray<K: CodingKey>(_ container: KeyedDecodingContainer<K>,
                                          forKey key: K) -> [String] {
        guard let values = try? container.decode([AnyCodable].self, forKey: key) else {
            return []
        }
        return values.compactMap { value -> String? in
            guard let text = value.value as? String else { return nil }
            let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
            return trimmed.isEmpty ? nil : text
        }
    }
}
