//
//  CommunityViewStateMapper.swift
//  iov
//
//  Created by CR IOS-APP-DSN-CR-026 on 2026/12/08.
//

import Foundation

/// 社区域 DTO → UI 状态纯映射（IOS-APP-SPEC设计 §34.3 / §34.9）。
///
/// - 不依赖 SwiftUI，不访问网络；
/// - 作者字段为 nil 时保留 nil（不渲染、不回退 userId）；
/// - 计数负值按缺失处理（不展示不可能的读数）；
/// - 图片 / 头像 URL 非法即丢弃该项，不崩溃、不强制解包。
enum CommunityViewStateMapper {

    // MARK: - 帖子

    /// 帖子 → 社区卡片状态（详情头部与群帖子列表共用）
    static func mapPost(_ dto: CommPostDTO) -> ExplorePostItemViewState? {
        guard dto.isValid else { return nil }
        let images = mapImages(dto.images)
        let imageCount = images.count
        return ExplorePostItemViewState(
            id: dto.postId,
            postId: dto.postId,
            userId: nonEmpty(dto.userId),
            authorName: nonEmpty(dto.authorName),
            authorAvatarURL: validRemoteURL(dto.authorAvatarUrl),
            content: nonEmpty(dto.content),
            cover: images.first,
            images: images,
            imageCount: imageCount,
            imageLayout: ExploreViewStateMapper.resolveImageLayout(declared: nil, count: imageCount),
            topics: mapTopics(dto.topics),
            topicRefs: mapTopicRefs(dto.topicRefs),
            groupId: nonEmpty(dto.groupId),
            viewCount: nonNegative(dto.stat?.viewCount),
            likeCount: nonNegative(dto.stat?.likeCount),
            commentCount: nonNegative(dto.stat?.commentCount),
            createdAt: parseDate(dto.createdAt),
            target: .post(postId: dto.postId),
            followed: dto.followed,
            location: mapLocation(dto.location)
        )
    }

    // MARK: - 地点（CR-039）

    /// 帖子地点映射（服务端只存不解析）：
    /// - 缺失 / 全空 → nil（未定位）；
    /// - 数值容错已在 DTO 完成；`coordType` 非法不本地伪造（归一为 nil）；
    /// - 缺失字段不补 0（保持 nil）。
    static func mapLocation(_ dto: CommPostLocationDTO?) -> CommunityPostLocation? {
        guard let dto = dto else { return nil }
        let location = CommunityPostLocation(poiId: dto.poiId ?? "",
                                             name: dto.name ?? "",
                                             address: dto.address ?? "",
                                             longitude: dto.longitude,
                                             latitude: dto.latitude,
                                             coordType: dto.coordType).normalized
        return location.isEmpty ? nil : location
    }

    // MARK: - 评论

    static func mapComment(_ dto: CommCommentDTO) -> CommunityCommentViewState? {
        guard dto.isValid else { return nil }
        return CommunityCommentViewState(
            id: dto.commentId,
            postId: nonEmpty(dto.postId),
            userId: nonEmpty(dto.userId),
            authorName: nonEmpty(dto.authorName),
            authorAvatarURL: validRemoteURL(dto.authorAvatarUrl),
            content: nonEmpty(dto.content),
            rootId: nonEmpty(dto.rootId),
            parentId: nonEmpty(dto.parentId),
            replyToUserId: nonEmpty(dto.replyToUserId),
            likeCount: nonNegative(dto.likeCount),
            replyCount: nonNegative(dto.replyCount) ?? 0,
            status: nonEmpty(dto.status),
            createdAt: parseDate(dto.createdAt)
        )
    }

    static func mapComments(_ dtos: [CommCommentDTO]) -> [CommunityCommentViewState] {
        return dtos.compactMap(mapComment)
    }

    // MARK: - 帖子详情

    static func mapPostDetail(
        _ dto: CommPostDetailDTO,
        expectedPostId: String
    ) -> Result<CommunityPostDetailViewState, CommunityFailure> {
        guard let rawPost = dto.post else {
            return .failure(.invalidResponse)
        }
        guard rawPost.isValid, rawPost.postId == expectedPostId else {
            // 服务端返回了不属于本次请求的帖子：不得用错误内容覆盖页面
            return .failure(.invalidResponse)
        }
        guard let post = mapPost(rawPost) else {
            return .failure(.invalidResponse)
        }
        let commentPage = dto.comments
        return .success(CommunityPostDetailViewState(
            post: post,
            comments: mapComments(commentPage?.items ?? []),
            commentTotal: commentTotal(commentPage?.total),
            commentPage: commentPage?.page ?? 0,
            commentSize: commentPage?.size ?? 0
        ))
    }

    // MARK: - 回复分页

    static func mapReplies(
        _ dto: CommPageDTO<CommCommentDTO>,
        rootId: String
    ) -> Result<CommunityReplyPageViewState, CommunityFailure> {
        let items = mapComments(dto.items)
        let total = commentTotal(dto.total)
        return .success(CommunityReplyPageViewState(
            rootId: rootId,
            items: items,
            total: total,
            page: dto.page,
            size: dto.size,
            hasMore: CommunityPagingRule.hasMore(total: total,
                                                 page: dto.page,
                                                 size: dto.size,
                                                 current: items.count)
        ))
    }

    // MARK: - 互动目标评论分页 / 计数（CR-027）

    /// 按互动目标（`bizType + bizId`）的一级评论物理分页
    static func mapCommentsPage(
        _ dto: CommPageDTO<CommCommentDTO>,
        bizType: String,
        bizId: String
    ) -> Result<CommunityCommentPageViewState, CommunityFailure> {
        let items = mapComments(dto.items)
        let total = commentTotal(dto.total)
        return .success(CommunityCommentPageViewState(
            bizType: bizType,
            bizId: bizId,
            items: items,
            total: total,
            page: dto.page,
            size: dto.size,
            hasMore: CommunityPagingRule.hasMore(total: total,
                                                 page: dto.page,
                                                 size: dto.size,
                                                 current: items.count)
        ))
    }

    /// 互动计数与点赞状态：`bizId` 必须与请求一致；计数缺失按 0（服务端不回 null）
    static func mapInteractionStat(
        _ dto: CommInteractionStatDTO,
        expectedBizId: String
    ) -> Result<CommunityInteractionStatViewState, CommunityFailure> {
        guard let bizId = nonEmpty(dto.bizId), bizId == expectedBizId else {
            return .failure(.invalidResponse)
        }
        return .success(CommunityInteractionStatViewState(
            bizType: nonEmpty(dto.bizType) ?? "",
            bizId: bizId,
            likeCount: nonNegative(dto.likeCount) ?? 0,
            commentCount: nonNegative(dto.commentCount) ?? 0,
            liked: dto.liked ?? false,
            commentable: dto.commentable,
            likeable: dto.likeable
        ))
    }

    // MARK: - 社群

    static func mapGroup(
        _ dto: CommGroupDTO,
        expectedGroupId: String
    ) -> Result<CommunityGroupViewState, CommunityFailure> {
        guard dto.isValid, dto.groupId == expectedGroupId else {
            return .failure(.invalidResponse)
        }
        return .success(CommunityGroupViewState(
            groupId: dto.groupId,
            name: nonEmpty(dto.name),
            groupType: nonEmpty(dto.groupType),
            vehicleSeriesName: nonEmpty(dto.vehicleSeriesName),
            description: nonEmpty(dto.description),
            avatarURL: validRemoteURL(dto.avatar),
            memberCount: nonNegative(dto.memberCount) ?? 0,
            joinMode: nonEmpty(dto.joinMode),
            relation: nonEmpty(dto.relation)
        ))
    }

    static func mapGroupPosts(
        _ dto: CommPageDTO<CommPostDTO>,
        groupId: String
    ) -> Result<CommunityGroupPostsViewState, CommunityFailure> {
        let items = dto.items.compactMap(mapPost)
        let total = nonNegative(dto.total) ?? 0
        return .success(CommunityGroupPostsViewState(
            groupId: groupId,
            items: items,
            total: total,
            page: dto.page,
            size: dto.size,
            hasMore: CommunityPagingRule.hasMore(total: total,
                                                 page: dto.page,
                                                 size: dto.size,
                                                 current: items.count)
        ))
    }

    // MARK: - 用户帖子分页（IOS-APP-DSN-CR-033）

    /// 用户发布帖子分页 → 视图状态。
    ///
    /// `hasMore` 按设计 / 需求口径 `(page + 1) * size < total`（本页专用；
    /// `CommunityPagingRule` 是 `page * size + current < total` 的按条数口径，二者不混用）。
    static func mapUserPosts(_ dto: CommPageDTO<CommPostDTO>,
                             userId: String) -> Result<CommunityUserPostsViewState, CommunityFailure> {
        let items = dto.items.compactMap(mapPost)
        let total = nonNegative(dto.total) ?? 0
        let page = max(dto.page, 0)
        let size = max(dto.size, 0)
        return .success(CommunityUserPostsViewState(userId: userId,
                                                    items: items,
                                                    total: total,
                                                    page: page,
                                                    size: size,
                                                    hasMore: hasMoreUserPosts(page: page, size: size, total: total)))
    }

    /// 用户帖子分页是否还有下一页：`(page + 1) * size < total`
    static func hasMoreUserPosts(page: Int, size: Int, total: Int) -> Bool {
        guard size > 0, page >= 0 else { return false }
        let (nextPage, addOverflow) = page.addingReportingOverflow(1)
        if addOverflow { return false }
        let (product, multiplyOverflow) = nextPage.multipliedReportingOverflow(by: size)
        if multiplyOverflow { return false }
        return product < total
    }

    // MARK: - 话题引用 / 话题帖子列表（IOS-APP-DSN-CR-041）

    /// 话题引用映射：保持服务端顺序与条目个数（空 topicId 条目保留以维持与 `topics` 的位置对应）；
    /// `name` 去空白 / 空串归一为 nil。
    static func mapTopicRefs(_ dtos: [CommTopicRefDTO]) -> [CommunityTopicRefViewState] {
        return dtos.map { dto in
            CommunityTopicRefViewState(topicId: dto.topicId.trimmingCharacters(in: .whitespacesAndNewlines),
                                       name: nonEmpty(dto.name))
        }
    }

    /// 话题帖子列表映射：复用帖子卡片映射；`hasMore` 口径同用户帖子 / 话题列表（带溢出保护）。
    static func mapTopicPosts(_ dto: CommPageDTO<CommPostDTO>,
                              topicId: String) -> CommunityTopicPostsViewState {
        let items = dto.items.compactMap(mapPost)
        let total = nonNegative(dto.total) ?? 0
        let page = max(dto.page, 0)
        let size = max(dto.size, 0)
        return CommunityTopicPostsViewState(topicId: topicId,
                                            items: items,
                                            total: total,
                                            page: page,
                                            size: size,
                                            hasMore: hasMoreUserPosts(page: page, size: size, total: total))
    }

    // MARK: - 话题列表（IOS-APP-DSN-CR-040 §48.2 / §48.4）

    /// 话题条目映射：缺 topicId / name 丢弃；icon 非法 URL 丢弃；postCount 负值按缺失（0 保留）。
    static func mapTopic(_ dto: CommTopicDTO) -> CommunityTopicViewState? {
        guard let topicId = nonEmpty(dto.topicId),
              let name = nonEmpty(dto.name) else {
            return nil
        }
        return CommunityTopicViewState(id: topicId,
                                       topicId: topicId,
                                       name: name,
                                       description: nonEmpty(dto.description),
                                       iconURL: validRemoteURL(dto.icon),
                                       postCount: nonNegative(dto.postCount),
                                       top: dto.top,
                                       status: nonEmpty(dto.status),
                                       createdAt: parseDate(dto.createdAt))
    }

    /// 话题列表分页映射：`hasMore = (page + 1) * size < total`（带溢出保护）
    static func mapTopicPage(_ dto: CommPageDTO<CommTopicDTO>) -> CommunityTopicPageViewState {
        let items = dto.items.compactMap(mapTopic)
        let total = nonNegative(dto.total) ?? 0
        let page = max(dto.page, 0)
        let size = max(dto.size, 0)
        return CommunityTopicPageViewState(items: items,
                                           total: total,
                                           page: page,
                                           size: size,
                                           hasMore: hasMoreUserPosts(page: page, size: size, total: total))
    }

    // MARK: - 关注 / 粉丝（IOS-APP-DSN-CR-034 §42.4）

    /// 关注 / 取关结果：`followed` 与 `followerCount` 一律取自服务端，负值归 0、溢出钳 `Int.max`
    static func mapFollowResult(_ dto: CommFollowDTO) -> CommunityFollowResultViewState {
        return CommunityFollowResultViewState(followed: dto.followed,
                                              followerCount: nonNegative(dto.followerCount) ?? 0)
    }

    /// 他人主页头部。
    ///
    /// - 回显 `userId` 非空且与请求不一致 → `.invalidResponse`（不得用错误对象的内容覆盖页面）；
    /// - 昵称 / 头像空白归一为 `nil`（不伪造占位串）；计数负值归 0、缺失按 0（契约保证恒返回）。
    static func mapUserProfile(_ dto: CommProfile,
                               expectedUserId: String) -> Result<CommunityUserProfileViewState, CommunityFailure> {
        let target = expectedUserId.trimmingCharacters(in: .whitespacesAndNewlines)
        if let echoed = nonEmpty(dto.userId), echoed != target {
            return .failure(.invalidResponse)
        }
        return .success(CommunityUserProfileViewState(userId: target,
                                                      nickname: nonEmpty(dto.nickname),
                                                      avatarURL: validRemoteURL(dto.avatarUrl),
                                                      followerCount: nonNegative(dto.followerCount) ?? 0,
                                                      followeeCount: nonNegative(dto.followeeCount) ?? 0,
                                                      postCount: nonNegative(dto.postCount) ?? 0,
                                                      followed: dto.followed,
                                                      isSelf: dto.isSelf,
                                                      profileVisible: true))
    }

    /// 用户引用条目：缺 `userId` 丢弃（不渲染空行）
    static func mapUserRef(_ dto: CommUserRefDTO) -> CommunityUserRefViewState? {
        guard let userId = nonEmpty(dto.userId) else { return nil }
        return CommunityUserRefViewState(userId: userId,
                                         nickname: nonEmpty(dto.nickname),
                                         avatarURL: validRemoteURL(dto.avatarUrl),
                                         followed: dto.followed)
    }

    /// 粉丝 / 关注列表分页
    static func mapUserRefPage(_ dto: CommPageDTO<CommUserRefDTO>,
                               userId: String) -> Result<CommunityFollowPageViewState, CommunityFailure> {
        let items = dto.items.compactMap(mapUserRef)
        let total = nonNegative(dto.total) ?? 0
        let page = max(dto.page, 0)
        let size = max(dto.size, 0)
        return .success(CommunityFollowPageViewState(userId: userId,
                                                     items: items,
                                                     total: total,
                                                     page: page,
                                                     size: size,
                                                     hasMore: hasMoreUserPosts(page: page, size: size, total: total)))
    }

    // MARK: - Helpers

    /// 图片 URL 列表：非法 / 非 http(s) 丢弃（不占位、不错位）
    static func mapImages(_ urls: [String]) -> [ExploreImageViewState] {
        var seen = Set<String>()
        var result: [ExploreImageViewState] = []
        for raw in urls {
            guard let url = validRemoteURL(raw), !seen.contains(url.absoluteString) else { continue }
            seen.insert(url.absoluteString)
            result.append(ExploreImageViewState(url: url,
                                                width: nil,
                                                height: nil,
                                                mime: nil,
                                                size: nil))
        }
        return result
    }

    /// 话题标签：去空白、去空串、去重且保持服务端顺序
    static func mapTopics(_ topics: [String]) -> [String] {
        var seen = Set<String>()
        var result: [String] = []
        for topic in topics {
            let value = topic.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !value.isEmpty, !seen.contains(value) else { continue }
            seen.insert(value)
            result.append(value)
        }
        return result
    }

    static func parseDate(_ text: String?) -> Date? {
        guard let text = nonEmpty(text) else { return nil }
        return TspManager.parseTimestamp(from: text)
    }

    static func validRemoteURL(_ text: String?) -> URL? {
        guard let raw = nonEmpty(text),
              let url = URL(string: raw),
              let scheme = url.scheme?.lowercased(),
              scheme == "https" || scheme == "http",
              let host = url.host,
              !host.isEmpty else {
            return nil
        }
        return url
    }

    static func nonNegative(_ value: Int64?) -> Int? {
        guard let value = value else { return nil }
        if value <= 0 { return value == 0 ? 0 : nil }
        if value > Int64(Int.max) { return Int.max }
        return Int(value)
    }

    static func nonNegative(_ value: Int?) -> Int? {
        guard let value = value, value >= 0 else { return nil }
        return value
    }

    /// 评论总数：服务端可能返回大数，负值按 0
    static func commentTotal(_ value: Int64?) -> Int {
        guard let value = value, value > 0 else { return 0 }
        if value > Int64(Int.max) { return Int.max }
        return Int(value)
    }

    static func nonEmpty(_ text: String?) -> String? {
        guard let text = text else { return nil }
        let value = text.trimmingCharacters(in: .whitespacesAndNewlines)
        return value.isEmpty ? nil : value
    }
}
