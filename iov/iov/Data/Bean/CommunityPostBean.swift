//
//  CommunityPostBean.swift
//  iov
//
//  Created by CR IOS-APP-DSN-CR-026 on 2026/12/08.
//

import Foundation

// MARK: - 社区帖子 / 评论 / 社群 DTO（MKT-COMM `/api/mobile/comm/v1`）
//
// 字段与 MKT-COMM `CommPostView` / `CommCommentView` / `CommGroupView` /
// `CommPageView` 一一对应（IOS-APP-SPEC设计 §34.3）。
// 纪律：
// - 网络 DTO 不绑定视图；页面只消费 Domain/MVI 状态；
// - 作者字段可空：缺失即 nil，不用 userId 冒充、不伪造昵称头像；
// - 数值走 `TolerantNumber`（数字 / 数字字符串），时间走 `TspManager.parseTimestamp`；
// - 图片只用 URL 字符串，非法 URL 由映射层过滤，不在 DTO 强制解包。

/// 帖子统计（`stat`）
struct CommStatDTO: Codable, Equatable {
    /// 缺失即为 nil（不用 0 冒充读数，渲染层按缺失不展示）
    var viewCount: Int64?
    var likeCount: Int64?
    var commentCount: Int64?
    var favoriteCount: Int64?
    var shareCount: Int64?

    enum CodingKeys: String, CodingKey {
        case viewCount, likeCount, commentCount, favoriteCount, shareCount
    }

    init(viewCount: Int64? = nil,
         likeCount: Int64? = nil,
         commentCount: Int64? = nil,
         favoriteCount: Int64? = nil,
         shareCount: Int64? = nil) {
        self.viewCount = viewCount
        self.likeCount = likeCount
        self.commentCount = commentCount
        self.favoriteCount = favoriteCount
        self.shareCount = shareCount
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        viewCount = TolerantNumber.int64(container, forKey: .viewCount)
        likeCount = TolerantNumber.int64(container, forKey: .likeCount)
        commentCount = TolerantNumber.int64(container, forKey: .commentCount)
        favoriteCount = TolerantNumber.int64(container, forKey: .favoriteCount)
        shareCount = TolerantNumber.int64(container, forKey: .shareCount)
    }
}

/// 帖子地点（IOS-APP-DSN-CR-039 §47.3，MKT-COMM-DSN-CR-011 §23.3）
///
/// 服务端只存不解析；整体可空，全空视为未定位。
/// `coordType` 原样保留（不做本地推测/伪造），由映射层按受控枚举校验。
struct CommPostLocationDTO: Codable, Equatable {
    var poiId: String?
    var name: String?
    var address: String?
    var longitude: Double?
    var latitude: Double?
    var coordType: String?

    enum CodingKeys: String, CodingKey {
        case poiId, name, address, longitude, latitude, coordType
    }

    init(poiId: String? = nil,
         name: String? = nil,
         address: String? = nil,
         longitude: Double? = nil,
         latitude: Double? = nil,
         coordType: String? = nil) {
        self.poiId = poiId
        self.name = name
        self.address = address
        self.longitude = longitude
        self.latitude = latitude
        self.coordType = coordType
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        poiId = TolerantNumber.nonEmptyString(container, forKey: .poiId)
        name = TolerantNumber.nonEmptyString(container, forKey: .name)
        address = TolerantNumber.nonEmptyString(container, forKey: .address)
        longitude = TolerantNumber.double(container, forKey: .longitude)
        latitude = TolerantNumber.double(container, forKey: .latitude)
        coordType = TolerantNumber.nonEmptyString(container, forKey: .coordType)
    }

    /// 可编码为 URL 请求 body 的字典（nil 字段不编码，空串保留）
    func jsonObject() -> [String: Any] {
        var object: [String: Any] = [:]
        if let poiId = poiId { object["poiId"] = poiId }
        if let name = name { object["name"] = name }
        if let address = address { object["address"] = address }
        if let longitude = longitude { object["longitude"] = longitude }
        if let latitude = latitude { object["latitude"] = latitude }
        if let coordType = coordType { object["coordType"] = coordType }
        return object
    }
}

/// 话题引用（IOS-APP-DSN-CR-041，帖子 / 探索条目 `topicRefs[]`）
///
/// 契约：`{topicId, name}`；与既有 `topics:[String]` 并存、按位置对应。
/// - `topicId` 缺失 / 空串保留为空串（不伪造，不丢弃条目：位置对齐依赖它）；
/// - `name` 缺失 / 空白为 nil；
/// - 非法元素（null / 数字 / 字符串）由 `TolerantArrayDecoding` 丢弃。
struct CommTopicRefDTO: Codable, Equatable {
    var topicId: String
    var name: String?

    enum CodingKeys: String, CodingKey {
        case topicId, name
    }

    init(topicId: String = "", name: String? = nil) {
        self.topicId = topicId
        self.name = name
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        topicId = TolerantNumber.nonEmptyString(container, forKey: .topicId) ?? ""
        name = TolerantNumber.nonEmptyString(container, forKey: .name)
    }
}

/// 帖子（信息流 / 详情共用）
struct CommPostDTO: Codable {
    var postId: String
    var userId: String?
    var authorName: String?
    var authorAvatarUrl: String?
    var content: String?
    var images: [String]
    var topics: [String]
    /// 话题引用（CR-041）：与 `topics` 并存、按位置对应；缺失为 `[]`
    var topicRefs: [CommTopicRefDTO]
    var status: String?
    var repostOfPostId: String?
    var groupId: String?
    var groupPinned: Bool
    var originalDeleted: Bool
    var stat: CommStatDTO?
    /// 只读透传：本期不提供点赞 / 收藏 / 关注写入入口
    var liked: Bool
    var favorited: Bool
    var followed: Bool
    /// 地点（IOS-APP-DSN-CR-039 §47.3）：nil = 未定位
    var location: CommPostLocationDTO?
    /// 服务端原始时间文本（ISO-8601），解析交给展示层
    var createdAt: String?
    var updatedAt: String?

    enum CodingKeys: String, CodingKey {
        case postId, userId, authorName, authorAvatarUrl, content, images, topics, topicRefs
        case status, repostOfPostId, groupId, groupPinned
        case originalDeleted, stat, liked, favorited, followed, location, createdAt, updatedAt
    }

    init(postId: String,
         userId: String? = nil,
         authorName: String? = nil,
         authorAvatarUrl: String? = nil,
         content: String? = nil,
         images: [String] = [],
         topics: [String] = [],
         topicRefs: [CommTopicRefDTO] = [],
         status: String? = nil,
         repostOfPostId: String? = nil,
         groupId: String? = nil,
         groupPinned: Bool = false,
         originalDeleted: Bool = false,
         stat: CommStatDTO? = nil,
         liked: Bool = false,
         favorited: Bool = false,
         followed: Bool = false,
         location: CommPostLocationDTO? = nil,
         createdAt: String? = nil,
         updatedAt: String? = nil) {
        self.postId = postId
        self.userId = userId
        self.authorName = authorName
        self.authorAvatarUrl = authorAvatarUrl
        self.content = content
        self.images = images
        self.topics = topics
        self.topicRefs = topicRefs
        self.status = status
        self.repostOfPostId = repostOfPostId
        self.groupId = groupId
        self.groupPinned = groupPinned
        self.originalDeleted = originalDeleted
        self.stat = stat
        self.liked = liked
        self.favorited = favorited
        self.followed = followed
        self.location = location
        self.createdAt = createdAt
        self.updatedAt = updatedAt
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        postId = TolerantNumber.nonEmptyString(container, forKey: .postId) ?? ""
        userId = TolerantNumber.nonEmptyString(container, forKey: .userId)
        authorName = TolerantNumber.nonEmptyString(container, forKey: .authorName)
        authorAvatarUrl = TolerantNumber.nonEmptyString(container, forKey: .authorAvatarUrl)
        content = TolerantNumber.nonEmptyString(container, forKey: .content)
        // 元素级容错：非字符串元素丢弃，不因单个脏值丢掉整组图片 / 话题
        if let values = try? container.decode([AnyCodable].self, forKey: .images) {
            images = values.compactMap { $0.value as? String }
        } else {
            images = []
        }
        if let values = try? container.decode([AnyCodable].self, forKey: .topics) {
            topics = values.compactMap { $0.value as? String }
        } else {
            topics = []
        }
        // 话题引用元素级容错（CR-041）：非法元素丢弃，合法条目保持服务端顺序
        topicRefs = TolerantArrayDecoding.decode(container, forKey: .topicRefs)
        status = TolerantNumber.nonEmptyString(container, forKey: .status)
        repostOfPostId = TolerantNumber.nonEmptyString(container, forKey: .repostOfPostId)
        groupId = TolerantNumber.nonEmptyString(container, forKey: .groupId)
        groupPinned = TolerantNumber.bool(container, forKey: .groupPinned) ?? false
        originalDeleted = TolerantNumber.bool(container, forKey: .originalDeleted) ?? false
        stat = try? container.decodeIfPresent(CommStatDTO.self, forKey: .stat)
        liked = TolerantNumber.bool(container, forKey: .liked) ?? false
        favorited = TolerantNumber.bool(container, forKey: .favorited) ?? false
        followed = TolerantNumber.bool(container, forKey: .followed) ?? false
        location = try? container.decodeIfPresent(CommPostLocationDTO.self, forKey: .location)
        createdAt = TolerantNumber.timestampText(container, forKey: .createdAt)
        updatedAt = TolerantNumber.timestampText(container, forKey: .updatedAt)
    }

    /// 可用标识：缺 postId 的帖子无法详情 / 评论，列表层直接过滤
    var isValid: Bool { !postId.isEmpty }
}

/// 评论（根评论 / 楼中楼回复）
struct CommCommentDTO: Codable {
    var commentId: String
    /// 互动目标类型（POST / ACTIVITY，MKT-COMM-DSN-CR-007）
    var bizType: String?
    /// 互动目标业务标识（与 bizType 共同构成唯一目标身份）
    var bizId: String?
    /// 【废弃·保留一版】帖子标识；活动评论为 nil（不得折叠为空串）
    var postId: String?
    var userId: String?
    var authorName: String?
    var authorAvatarUrl: String?
    var content: String?
    var rootId: String?
    var parentId: String?
    var replyToUserId: String?
    var likeCount: Int64
    var status: String?
    var liked: Bool
    var replyCount: Int64
    var createdAt: String?

    enum CodingKeys: String, CodingKey {
        case commentId, bizType, bizId, postId, userId, authorName, authorAvatarUrl, content
        case rootId, parentId, replyToUserId, likeCount, status, liked, replyCount, createdAt
    }

    init(commentId: String,
         bizType: String? = nil,
         bizId: String? = nil,
         postId: String? = nil,
         userId: String? = nil,
         authorName: String? = nil,
         authorAvatarUrl: String? = nil,
         content: String? = nil,
         rootId: String? = nil,
         parentId: String? = nil,
         replyToUserId: String? = nil,
         likeCount: Int64 = 0,
         status: String? = nil,
         liked: Bool = false,
         replyCount: Int64 = 0,
         createdAt: String? = nil) {
        self.commentId = commentId
        self.bizType = bizType
        self.bizId = bizId
        self.postId = postId
        self.userId = userId
        self.authorName = authorName
        self.authorAvatarUrl = authorAvatarUrl
        self.content = content
        self.rootId = rootId
        self.parentId = parentId
        self.replyToUserId = replyToUserId
        self.likeCount = likeCount
        self.status = status
        self.liked = liked
        self.replyCount = replyCount
        self.createdAt = createdAt
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        commentId = TolerantNumber.nonEmptyString(container, forKey: .commentId) ?? ""
        bizType = TolerantNumber.nonEmptyString(container, forKey: .bizType)
        bizId = TolerantNumber.nonEmptyString(container, forKey: .bizId)
        postId = TolerantNumber.nonEmptyString(container, forKey: .postId)
        userId = TolerantNumber.nonEmptyString(container, forKey: .userId)
        authorName = TolerantNumber.nonEmptyString(container, forKey: .authorName)
        authorAvatarUrl = TolerantNumber.nonEmptyString(container, forKey: .authorAvatarUrl)
        content = TolerantNumber.nonEmptyString(container, forKey: .content)
        rootId = TolerantNumber.nonEmptyString(container, forKey: .rootId)
        parentId = TolerantNumber.nonEmptyString(container, forKey: .parentId)
        replyToUserId = TolerantNumber.nonEmptyString(container, forKey: .replyToUserId)
        likeCount = TolerantNumber.int64(container, forKey: .likeCount) ?? 0
        status = TolerantNumber.nonEmptyString(container, forKey: .status)
        liked = TolerantNumber.bool(container, forKey: .liked) ?? false
        replyCount = TolerantNumber.int64(container, forKey: .replyCount) ?? 0
        createdAt = TolerantNumber.timestampText(container, forKey: .createdAt)
    }

    var isValid: Bool { !commentId.isEmpty }
}

/// 物理分页（`CommPageView<T>`）
struct CommPageDTO<T: Codable>: Codable {
    var items: [T]
    var total: Int64
    var page: Int
    var size: Int

    enum CodingKeys: String, CodingKey {
        case items, total, page, size
    }

    init(items: [T] = [], total: Int64 = 0, page: Int = 0, size: Int = 0) {
        self.items = items
        self.total = total
        self.page = page
        self.size = size
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        items = (try? container.decode([T].self, forKey: .items)) ?? []
        total = TolerantNumber.int64(container, forKey: .total) ?? 0
        page = (try? container.decode(Int.self, forKey: .page)) ?? 0
        size = (try? container.decode(Int.self, forKey: .size)) ?? 0
    }
}

/// 帖子详情（`GET /post/{postId}`）
struct CommPostDetailDTO: Codable {
    var post: CommPostDTO?
    var comments: CommPageDTO<CommCommentDTO>?

    enum CodingKeys: String, CodingKey {
        case post, comments
    }
}

/// 社群（`GET /group/{groupId}`）
struct CommGroupDTO: Codable {
    var groupId: String
    var name: String?
    var groupType: String?
    var vehicleSeriesId: String?
    var vehicleSeriesName: String?
    var description: String?
    var avatar: String?
    var joinMode: String?
    var memberLimit: Int
    var memberCount: Int
    var ownerId: String?
    var status: String?
    /// 当前用户与群关系：NONE / PENDING / MEMBER / ADMIN / OWNER，未登录为 nil
    var relation: String?
    var pendingRequestId: String?
    var createdAt: String?
    var updatedAt: String?

    enum CodingKeys: String, CodingKey {
        case groupId, name, groupType, vehicleSeriesId, vehicleSeriesName
        case description, avatar, joinMode, memberLimit, memberCount
        case ownerId, status, relation, pendingRequestId, createdAt, updatedAt
    }

    init(groupId: String,
         name: String? = nil,
         groupType: String? = nil,
         vehicleSeriesId: String? = nil,
         vehicleSeriesName: String? = nil,
         description: String? = nil,
         avatar: String? = nil,
         joinMode: String? = nil,
         memberLimit: Int = 0,
         memberCount: Int = 0,
         ownerId: String? = nil,
         status: String? = nil,
         relation: String? = nil,
         pendingRequestId: String? = nil,
         createdAt: String? = nil,
         updatedAt: String? = nil) {
        self.groupId = groupId
        self.name = name
        self.groupType = groupType
        self.vehicleSeriesId = vehicleSeriesId
        self.vehicleSeriesName = vehicleSeriesName
        self.description = description
        self.avatar = avatar
        self.joinMode = joinMode
        self.memberLimit = memberLimit
        self.memberCount = memberCount
        self.ownerId = ownerId
        self.status = status
        self.relation = relation
        self.pendingRequestId = pendingRequestId
        self.createdAt = createdAt
        self.updatedAt = updatedAt
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        groupId = TolerantNumber.nonEmptyString(container, forKey: .groupId) ?? ""
        name = TolerantNumber.nonEmptyString(container, forKey: .name)
        groupType = TolerantNumber.nonEmptyString(container, forKey: .groupType)
        vehicleSeriesId = TolerantNumber.nonEmptyString(container, forKey: .vehicleSeriesId)
        vehicleSeriesName = TolerantNumber.nonEmptyString(container, forKey: .vehicleSeriesName)
        description = TolerantNumber.nonEmptyString(container, forKey: .description)
        avatar = TolerantNumber.nonEmptyString(container, forKey: .avatar)
        joinMode = TolerantNumber.nonEmptyString(container, forKey: .joinMode)
        memberLimit = (try? container.decode(Int.self, forKey: .memberLimit)) ?? 0
        memberCount = (try? container.decode(Int.self, forKey: .memberCount)) ?? 0
        ownerId = TolerantNumber.nonEmptyString(container, forKey: .ownerId)
        status = TolerantNumber.nonEmptyString(container, forKey: .status)
        relation = TolerantNumber.nonEmptyString(container, forKey: .relation)
        pendingRequestId = TolerantNumber.nonEmptyString(container, forKey: .pendingRequestId)
        createdAt = TolerantNumber.timestampText(container, forKey: .createdAt)
        updatedAt = TolerantNumber.timestampText(container, forKey: .updatedAt)
    }

    var isValid: Bool { !groupId.isEmpty }
}

/// 评论创建请求（`POST /comment`）
///
/// 活动评论使用 `bizType=ACTIVITY + bizId`；帖子评论保留 `postId` 兼容（等价 `bizType=POST,bizId=postId`）。
struct CommCommentCreateRequest: Codable {
    /// 互动目标类型（POST / ACTIVITY）；帖子评论可不传（服务端缺省 POST）
    var bizType: String?
    /// 互动目标业务标识（与 bizType 共同构成唯一目标身份）
    var bizId: String?
    /// 【兼容】帖子标识；与 bizId 二选一
    var postId: String?
    var content: String
    /// 回复某条根评论时传该评论标识；一级评论不传
    var parentId: String?

    enum CodingKeys: String, CodingKey {
        case bizType, bizId, postId, content, parentId
    }

    init(bizType: String? = nil,
         bizId: String? = nil,
         postId: String? = nil,
         content: String,
         parentId: String? = nil) {
        self.bizType = bizType
        self.bizId = bizId
        self.postId = postId
        self.content = content
        self.parentId = parentId
    }
}

/// 互动目标计数与互动状态（`GET /interaction/stat`，MKT-COMM-DSN-CR-007 §19.5.2）
struct CommInteractionStatDTO: Codable, Equatable {
    var bizType: String?
    var bizId: String?
    var likeCount: Int64?
    var commentCount: Int64?
    /// 当前用户是否已点赞（匿名恒 false）
    var liked: Bool?
    /// 目标可评论开关：活动为缓存快照或 null（读路径不调 CMS）
    var commentable: Bool?
    /// 目标可点赞开关：活动为缓存快照或 null
    var likeable: Bool?

    enum CodingKeys: String, CodingKey {
        case bizType, bizId, likeCount, commentCount, liked, commentable, likeable
    }
}

/// 点赞 / 取消点赞结果（`CommLikeView`）
struct CommLikeDTO: Codable, Equatable {
    var liked: Bool?
    var likeCount: Int64?

    enum CodingKeys: String, CodingKey {
        case liked, likeCount
    }
}

// MARK: - 帖子写操作（IOS-APP-DSN-CR-032 §40.3，mkt-comm 已实现契约）
//
// 契约（相对 `/api/mobile/comm/v1`，均需登录）：
//   POST   /post                     {content, images:[accessUrl]} → CommPostDTO
//   PUT    /post/{postId}            {content, images}             → CommPostDTO
//   DELETE /post/{postId}                                          → data 为空
//   POST   /post/{postId}/repost     {content?}                    → CommPostDTO
//
// 字段纪律：`content` 可空（仅图片或纯转发）；`images` 为 mkt-comm 已确认的 EDD-OSS `accessUrl`，
// 不是预签名 `uploadUrl`；本地按服务端口径做前置拦截（正文 ≤500 字、正文与图片不能同时为空）。

/// 发帖请求（`POST /post`）
struct CommPostCreateRequest: Codable, Equatable {
    /// 正文（≤500 字，可空：仅图片）
    var content: String?
    /// 图片访问地址（EDD-OSS accessUrl），服务端按顺序落库
    var images: [String]
    /// 地点（可选，nil 不编码）
    var location: CommPostLocationDTO?

    enum CodingKeys: String, CodingKey {
        case content, images, location
    }

    init(content: String? = nil, images: [String] = [], location: CommPostLocationDTO? = nil) {
        self.content = content
        self.images = images
        self.location = location
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        content = TolerantNumber.nonEmptyString(container, forKey: .content)
        if let values = try? container.decode([AnyCodable].self, forKey: .images) {
            images = values.compactMap { $0.value as? String }
        } else {
            images = []
        }
        location = try? container.decodeIfPresent(CommPostLocationDTO.self, forKey: .location)
    }
}

/// 编辑请求（`PUT /post/{postId}`）
struct CommPostUpdateRequest: Codable, Equatable {
    var content: String?
    var images: [String]
    /// 地点（可选；nil = 清空位置）
    var location: CommPostLocationDTO?

    enum CodingKeys: String, CodingKey {
        case content, images, location
    }

    init(content: String? = nil, images: [String] = [], location: CommPostLocationDTO? = nil) {
        self.content = content
        self.images = images
        self.location = location
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        content = TolerantNumber.nonEmptyString(container, forKey: .content)
        if let values = try? container.decode([AnyCodable].self, forKey: .images) {
            images = values.compactMap { $0.value as? String }
        } else {
            images = []
        }
        location = try? container.decodeIfPresent(CommPostLocationDTO.self, forKey: .location)
    }
}

/// 转发请求（`POST /post/{postId}/repost`）：仅附言，不传图片
struct CommRepostRequest: Codable, Equatable {
    /// 转发附言（可空：纯转发）
    var content: String?

    enum CodingKeys: String, CodingKey {
        case content
    }

    init(content: String? = nil) {
        self.content = content
    }
}

/// 图片上传申请请求（`POST /image/uploads`）
struct CommImageUploadRequest: Codable, Equatable {
    var originalFilename: String
    /// 仅 `image/jpeg` / `image/png` / `image/webp`
    var contentType: String
    /// 字节数（服务端上限默认 10 MiB，按配置下发校验）
    var size: Int64

    enum CodingKeys: String, CodingKey {
        case originalFilename, contentType, size
    }
}

/// 图片上传任务（`POST /image/uploads` 的 `data`）
///
/// 预签名直传凭证：`uploadUrl` 为绝对地址且含签名 query，日志只记录 host + path。
struct CommImageUploadTaskDTO: Codable, Equatable {
    var objectId: String
    var objectKey: String?
    var uploadUrl: String?
    var httpMethod: String?
    var contentType: String?
    /// 过期时刻（epoch 毫秒）
    var expiresAt: Int64?

    enum CodingKeys: String, CodingKey {
        case objectId, objectKey, uploadUrl, httpMethod, contentType, expiresAt
    }

    init(objectId: String,
         objectKey: String? = nil,
         uploadUrl: String? = nil,
         httpMethod: String? = nil,
         contentType: String? = nil,
         expiresAt: Int64? = nil) {
        self.objectId = objectId
        self.objectKey = objectKey
        self.uploadUrl = uploadUrl
        self.httpMethod = httpMethod
        self.contentType = contentType
        self.expiresAt = expiresAt
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        objectId = TolerantNumber.nonEmptyString(container, forKey: .objectId) ?? ""
        objectKey = TolerantNumber.nonEmptyString(container, forKey: .objectKey)
        uploadUrl = TolerantNumber.nonEmptyString(container, forKey: .uploadUrl)
        httpMethod = TolerantNumber.nonEmptyString(container, forKey: .httpMethod)
        contentType = TolerantNumber.nonEmptyString(container, forKey: .contentType)
        expiresAt = TolerantNumber.int64(container, forKey: .expiresAt)
    }

    /// 可用凭证：缺 objectId / uploadUrl 的任务无法直传，列表层直接判定失败
    var isValid: Bool { !objectId.isEmpty && uploadUrl != nil }
}

/// 已完成上传的图片（`POST /image/uploads/{objectId}/complete` 的 `data`）
struct CommImageUploadedImageDTO: Codable, Equatable {
    var objectId: String
    var objectKey: String?
    /// 可访问地址，发帖 / 编辑直接作为 `images[]` 元素提交
    var accessUrl: String?
    var contentType: String?
    var size: Int64?
    var status: String?

    enum CodingKeys: String, CodingKey {
        case objectId, objectKey, accessUrl, contentType, size, status
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        objectId = TolerantNumber.nonEmptyString(container, forKey: .objectId) ?? ""
        objectKey = TolerantNumber.nonEmptyString(container, forKey: .objectKey)
        accessUrl = TolerantNumber.nonEmptyString(container, forKey: .accessUrl)
        contentType = TolerantNumber.nonEmptyString(container, forKey: .contentType)
        size = TolerantNumber.int64(container, forKey: .size)
        status = TolerantNumber.nonEmptyString(container, forKey: .status)
    }

    /// 可用结果：缺 accessUrl 视为确认失败（不得把空地址当图片提交）
    var isValid: Bool { !objectId.isEmpty && accessUrl != nil }
}

// MARK: - 话题（IOS-APP-DSN-CR-040 §48.2）

/// 话题列表条目（`GET /api/mobile/comm/v1/topic` 的 `data.items[]`）
///
/// 契约：`topicId/name/description/icon/postCount/top/status/createdAt`；
/// 数值 / 布尔走 `TolerantNumber` 容错，时间原样保留后由映射层 `TspManager.parseTimestamp` 解析；
/// `icon` 非法 URL 由映射层丢弃（不在 DTO 过滤、不伪造）。
struct CommTopicDTO: Codable, Equatable {
    var topicId: String?
    var name: String?
    var description: String?
    var icon: String?
    var postCount: Int64?
    var top: Bool
    var status: String?
    /// 原始时间文本（ISO-8601 或 epoch 数字串），解析交给映射层
    var createdAt: String?

    enum CodingKeys: String, CodingKey {
        case topicId, name, description, icon, postCount, top, status, createdAt
    }

    init(topicId: String? = nil,
         name: String? = nil,
         description: String? = nil,
         icon: String? = nil,
         postCount: Int64? = nil,
         top: Bool = false,
         status: String? = nil,
         createdAt: String? = nil) {
        self.topicId = topicId
        self.name = name
        self.description = description
        self.icon = icon
        self.postCount = postCount
        self.top = top
        self.status = status
        self.createdAt = createdAt
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        topicId = TolerantNumber.nonEmptyString(container, forKey: .topicId)
        name = TolerantNumber.nonEmptyString(container, forKey: .name)
        description = TolerantNumber.nonEmptyString(container, forKey: .description)
        icon = TolerantNumber.nonEmptyString(container, forKey: .icon)
        postCount = TolerantNumber.int64(container, forKey: .postCount)
        top = TolerantNumber.bool(container, forKey: .top) ?? false
        status = TolerantNumber.nonEmptyString(container, forKey: .status)
        createdAt = TolerantNumber.timestampText(container, forKey: .createdAt)
    }

    /// 可用话题：缺 `topicId` 或 `name` 的行无法展示 / 插入，映射层直接丢弃
    var isValid: Bool {
        return !(topicId ?? "").isEmpty && !(name ?? "").isEmpty
    }
}
