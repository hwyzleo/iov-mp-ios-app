//
//  ExploreSearchMapper.swift
//  iov
//
//  Created by CR IOS-APP-DSN-CR-031 on 2026/12/11.
//

import Foundation

/// 聚合搜索 DTO → UI 状态纯映射。
///
/// 契约事实（MKT-CMS-DSN-CR-011）：
/// - 条目**不返回 `target`**，客户端按各域标识合成跳转目标（帖子 / 群组 / 活动）；
/// - 帖子图片只有 URL，没有宽高元数据，布局按数量推导，非法 / 重复 URL 一律丢弃；
/// - 域 `unavailable=true` 时 `items=[]`，必须保留 `unavailable` 事实，不得渲染成「暂无内容」；
/// - 用户 / 话题本期只展示，不合成任何跳转目标（点击无动作）。
enum ExploreSearchMapper {

    // MARK: - 聚合

    static func mapSearch(_ dto: ExploreSearchDTO) -> ExploreSearchViewState {
        ExploreSearchViewState(keyword: ExploreViewStateMapper.nonEmpty(dto.keyword) ?? "",
                               domains: ExploreSearchDomainsViewState(
                                   posts: mapPosts(dto.posts),
                                   users: mapUsers(dto.users),
                                   topics: mapTopics(dto.topics),
                                   groups: mapGroups(dto.groups),
                                   activities: mapActivities(dto.activities)
                               ))
    }

    // MARK: - 分域

    static func mapPosts(_ dto: ExploreSearchDomainDTO<ExploreSearchPostDTO>?) -> ExploreSearchPostsViewState {
        mapDomain(dto) { mapPostItem($0) }
    }

    static func mapUsers(_ dto: ExploreSearchDomainDTO<ExploreSearchUserDTO>?) -> ExploreSearchUsersViewState {
        mapDomain(dto) { mapUserItem($0) }
    }

    static func mapTopics(_ dto: ExploreSearchDomainDTO<ExploreSearchTopicDTO>?) -> ExploreSearchTopicsViewState {
        mapDomain(dto) { mapTopicItem($0) }
    }

    static func mapGroups(_ dto: ExploreSearchDomainDTO<ExploreSearchGroupDTO>?) -> ExploreSearchGroupsViewState {
        mapDomain(dto) { mapGroupItem($0) }
    }

    static func mapActivities(_ dto: ExploreSearchDomainDTO<ExploreSearchActivityDTO>?) -> ExploreSearchActivitiesViewState {
        mapDomain(dto) { mapActivityItem($0) }
    }

    /// 单域通用映射：域缺失按「不可用」处理（不得伪装成真无结果）
    static func mapDomain<Item, ViewItem: Equatable>(_ dto: ExploreSearchDomainDTO<Item>?,
                                                    transform: (Item) -> ViewItem?) -> ExploreSearchDomainViewState<ViewItem> {
        guard let dto = dto else {
            return ExploreSearchDomainViewState(items: [],
                                                total: 0,
                                                page: 0,
                                                size: 0,
                                                hasMore: false,
                                                unavailable: true)
        }
        let unavailable = dto.unavailable ?? false
        let items = unavailable ? [] : (dto.items ?? []).compactMap(transform)
        return ExploreSearchDomainViewState(items: items,
                                            total: normalizedTotal(dto.total),
                                            page: max(dto.page ?? 0, 0),
                                            size: max(dto.size ?? 0, 0),
                                            hasMore: unavailable ? false : (dto.hasMore ?? false),
                                            unavailable: unavailable)
    }

    // MARK: - 条目

    /// 帖子条目：`id` 取 `postId`；缺标识则丢弃（不可点击）。
    /// 服务端不返回 `target`，按 `postId` 合成帖子详情目标。
    static func mapPostItem(_ dto: ExploreSearchPostDTO) -> ExplorePostItemViewState? {
        guard let postId = ExploreViewStateMapper.nonEmpty(dto.postId) else { return nil }
        let images = mapImageURLs(dto.images)
        let imageCount = images.count
        return ExplorePostItemViewState(
            id: postId,
            postId: postId,
            userId: dto.userId,
            authorName: dto.authorName,
            authorAvatarURL: ExploreViewStateMapper.validRemoteURL(dto.authorAvatarUrl),
            content: dto.content,
            cover: images.first,
            images: images,
            imageCount: imageCount,
            imageLayout: ExploreViewStateMapper.resolveImageLayout(declared: nil, count: imageCount),
            topics: ExploreViewStateMapper.mapTopics(dto.topics),
            topicRefs: CommunityViewStateMapper.mapTopicRefs(dto.topicRefs),
            groupId: dto.groupId,
            viewCount: ExploreViewStateMapper.nonNegative(dto.viewCount),
            likeCount: ExploreViewStateMapper.nonNegative(dto.likeCount),
            commentCount: ExploreViewStateMapper.nonNegative(dto.commentCount),
            createdAt: ExploreViewStateMapper.parseDate(dto.createdAt),
            target: .post(postId: postId),
            location: CommunityViewStateMapper.mapLocation(dto.location)
        )
    }

    /// 群组条目：`id` 取 `groupId`；缺标识则丢弃；按 `groupId` 合成群详情目标。
    static func mapGroupItem(_ dto: ExploreSearchGroupDTO) -> ExploreGroupItemViewState? {
        guard let groupId = ExploreViewStateMapper.nonEmpty(dto.groupId) else { return nil }
        return ExploreGroupItemViewState(
            id: groupId,
            groupId: groupId,
            name: dto.name,
            groupType: dto.groupType,
            avatarURL: ExploreViewStateMapper.validRemoteURL(dto.avatar),
            description: dto.description,
            memberCount: ExploreViewStateMapper.nonNegative(dto.memberCount),
            vehicleSeriesName: dto.vehicleSeriesName,
            target: .group(groupId: groupId)
        )
    }

    /// 活动条目：缺 `activityId` 丢弃；按 `activityId` 合成活动详情目标。
    /// `interactionsUnavailable` 时计数一律置 nil，由视图展示「-」。
    static func mapActivityItem(_ dto: ExploreSearchActivityDTO) -> ExploreActivityItemViewState? {
        guard let activityId = ExploreViewStateMapper.nonEmpty(dto.activityId) else { return nil }
        let interactionsUnavailable = dto.interactionsUnavailable ?? false
        return ExploreActivityItemViewState(
            id: activityId,
            activityId: activityId,
            title: dto.title,
            summary: dto.summary,
            cover: ExploreViewStateMapper.mapImage(dto.cover),
            regionText: dto.regionText,
            startAt: ExploreViewStateMapper.parseDate(dto.startAt),
            endAt: ExploreViewStateMapper.parseDate(dto.endAt),
            phase: ExploreActivityPhase.parse(dto.phase),
            likeCount: interactionsUnavailable ? nil : ExploreViewStateMapper.nonNegative(dto.likeCount),
            commentCount: interactionsUnavailable ? nil : ExploreViewStateMapper.nonNegative(dto.commentCount),
            interactionsUnavailable: interactionsUnavailable,
            target: .activity(activityId: activityId)
        )
    }

    /// 用户条目：缺 `userId` 丢弃；本期仅展示（不合成跳转目标）。
    static func mapUserItem(_ dto: ExploreSearchUserDTO) -> ExploreSearchUserItemViewState? {
        guard let userId = ExploreViewStateMapper.nonEmpty(dto.userId) else { return nil }
        return ExploreSearchUserItemViewState(userId: userId,
                                              nickname: dto.nickname,
                                              avatarURL: ExploreViewStateMapper.validRemoteURL(dto.avatarUrl))
    }

    /// 话题条目：缺 `topicId` 丢弃；`postCount` 缺失 / 负数按 nil（不渲染 0）。
    static func mapTopicItem(_ dto: ExploreSearchTopicDTO) -> ExploreSearchTopicItemViewState? {
        guard let topicId = ExploreViewStateMapper.nonEmpty(dto.topicId) else { return nil }
        return ExploreSearchTopicItemViewState(topicId: topicId,
                                               name: dto.name,
                                               postCount: ExploreViewStateMapper.nonNegative(dto.postCount))
    }

    // MARK: - Helpers

    /// 图片 URL 列表 → 视图图片：非法协议 / 空串 / 重复 URL 丢弃，保持服务端顺序
    static func mapImageURLs(_ urls: [String]) -> [ExploreImageViewState] {
        var seen = Set<String>()
        var result: [ExploreImageViewState] = []
        for raw in urls {
            guard let url = ExploreViewStateMapper.validRemoteURL(raw) else { continue }
            let absolute = url.absoluteString
            guard !seen.contains(absolute) else { continue }
            seen.insert(absolute)
            result.append(ExploreImageViewState(url: url,
                                                width: nil,
                                                height: nil,
                                                mime: nil,
                                                size: nil))
        }
        return result
    }

    /// 服务端 `long` 总数：负数按 0，溢出钳制
    static func normalizedTotal(_ value: Int64?) -> Int {
        guard let value = value, value > 0 else { return 0 }
        return value > Int64(Int.max) ? Int.max : Int(value)
    }
}
