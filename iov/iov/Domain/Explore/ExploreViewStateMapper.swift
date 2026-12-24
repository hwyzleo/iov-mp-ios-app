//
//  ExploreViewStateMapper.swift
//  iov
//
//  Created by CR IOS-APP-DSN-CR-012 on 2026/11/26.
//

import Foundation

/// DTO → UI 状态的纯映射层。
/// - 不依赖 SwiftUI，不访问网络
/// - 对未知枚举 / 缺失可选字段做前向兼容
/// - 不做任何 URL 强制解包
enum ExploreViewStateMapper {

    static let supportedSchemaVersion = 1

    // MARK: - 频道

    static func mapChannels(_ dtos: [ExploreChannelDTO]) -> [ExploreChannelViewState] {
        return dtos.compactMap { dto in
            let code = trimmed(dto.code)
            guard !code.isEmpty else { return nil }
            return ExploreChannelViewState(code: code,
                                           name: dto.name,
                                           sortNo: dto.sortNo ?? 0)
        }
    }

    // MARK: - 页面

    static func mapPage(_ dto: ExplorePageDTO) -> Result<ExplorePageViewState, ExploreFailure> {
        guard let schemaVersion = dto.schemaVersion else {
            return .failure(.invalidResponse)
        }
        guard schemaVersion == supportedSchemaVersion else {
            return .failure(.unsupportedSchemaVersion(schemaVersion))
        }
        let channelCode = trimmed(dto.channel?.code ?? "")
        let releaseId = trimmed(dto.releaseId ?? "")
        guard !channelCode.isEmpty, !releaseId.isEmpty else {
            return .failure(.invalidResponse)
        }

        let rawComponents = dto.components ?? []
        var mapped: [(sortNo: Int, index: Int, component: ExploreComponentViewState)] = []
        for (index, raw) in rawComponents.enumerated() {
            guard let componentId = nonEmpty(raw.componentId) else { continue }
            let sortNo = raw.sortNo ?? index
            let component = ExploreComponentViewState(
                id: componentId,
                sortNo: sortNo,
                title: nonEmpty(raw.title),
                content: mapComponentContent(raw)
            )
            mapped.append((sortNo, index, component))
        }
        mapped.sort { lhs, rhs in
            if lhs.sortNo == rhs.sortNo { return lhs.index < rhs.index }
            return lhs.sortNo < rhs.sortNo
        }

        return .success(ExplorePageViewState(
            schemaVersion: schemaVersion,
            channelCode: channelCode,
            channelName: dto.channel?.name ?? "",
            releaseId: releaseId,
            publishedAt: parseDate(dto.publishedAt),
            components: mapped.map(\.component)
        ))
    }

    // MARK: - 信息流

    static func mapFeedPage(
        _ dto: ExploreFeedPageDTO,
        expectedReleaseId: String,
        expectedComponentId: String
    ) -> Result<ExploreFeedPageViewState, ExploreFailure> {
        guard let releaseId = nonEmpty(dto.releaseId),
              let componentId = nonEmpty(dto.componentId) else {
            return .failure(.invalidResponse)
        }
        guard releaseId == expectedReleaseId else {
            return .failure(.releaseChanged)
        }
        guard componentId == expectedComponentId else {
            return .failure(.invalidArgument)
        }

        let items = (dto.items ?? []).compactMap(mapArticleItem)
        let nextCursor = nonEmpty(dto.nextCursor)
        let hasMore = (dto.hasMore ?? false) && nextCursor != nil
        return .success(ExploreFeedPageViewState(
            releaseId: releaseId,
            componentId: componentId,
            items: items,
            hasMore: hasMore,
            nextCursor: hasMore ? nextCursor : nil
        ))
    }

    // MARK: - 社区分页

    static func mapCommunityFeedPage(
        _ dto: ExploreCommunityFeedPageDTO,
        expectedReleaseId: String,
        expectedComponentId: String
    ) -> Result<ExploreCommunityFeedPageViewState, ExploreFailure> {
        guard let releaseId = nonEmpty(dto.releaseId),
              let componentId = nonEmpty(dto.componentId) else {
            return .failure(.invalidResponse)
        }
        guard releaseId == expectedReleaseId else {
            return .failure(.releaseChanged)
        }
        guard componentId == expectedComponentId else {
            return .failure(.invalidArgument)
        }

        let items = (dto.items ?? []).compactMap(mapPostItem)
        let nextCursor = nonEmpty(dto.nextCursor)
        let hasMore = (dto.hasMore ?? false) && nextCursor != nil
        return .success(ExploreCommunityFeedPageViewState(
            releaseId: releaseId,
            componentId: componentId,
            sort: nonEmpty(dto.sort)?.lowercased(),
            items: items,
            hasMore: hasMore,
            nextCursor: hasMore ? nextCursor : nil
        ))
    }

    static func mapCommunityGroupPage(
        _ dto: ExploreCommunityGroupPageDTO,
        expectedReleaseId: String,
        expectedComponentId: String,
        expectedPage: Int
    ) -> Result<ExploreCommunityGroupPageViewState, ExploreFailure> {
        guard let releaseId = nonEmpty(dto.releaseId),
              let componentId = nonEmpty(dto.componentId) else {
            return .failure(.invalidResponse)
        }
        guard releaseId == expectedReleaseId else {
            return .failure(.releaseChanged)
        }
        guard componentId == expectedComponentId else {
            return .failure(.invalidArgument)
        }

        let items = (dto.items ?? []).compactMap(mapGroupItem)
        let total = nonNegative(dto.total) ?? 0
        let page = nonNegative(dto.page) ?? expectedPage
        let size = nonNegative(dto.size) ?? 0
        let hasMore = (dto.hasMore ?? false) && hasGroupNextPage(total: total,
                                                               page: page,
                                                               size: size,
                                                               current: items.count)
        return .success(ExploreCommunityGroupPageViewState(
            releaseId: releaseId,
            componentId: componentId,
            items: items,
            total: total,
            page: page,
            size: size,
            hasMore: hasMore
        ))
    }

    // MARK: - 活动列表分页（CR-030）

    /// 活动列表翻页映射：`releaseId` 变化即视为发布版本已变（需整页重载），
    /// `componentId` 错配不得把其他组件的数据写回当前组件。
    static func mapActivityFeedPage(
        _ dto: ExploreActivityFeedPageDTO,
        expectedReleaseId: String,
        expectedComponentId: String
    ) -> Result<ExploreActivityFeedPageViewState, ExploreFailure> {
        guard let releaseId = nonEmpty(dto.releaseId),
              let componentId = nonEmpty(dto.componentId) else {
            return .failure(.invalidResponse)
        }
        guard releaseId == expectedReleaseId else {
            return .failure(.releaseChanged)
        }
        guard componentId == expectedComponentId else {
            return .failure(.invalidArgument)
        }

        let items = (dto.items ?? []).compactMap(mapActivityItem)
        return .success(ExploreActivityFeedPageViewState(
            releaseId: releaseId,
            componentId: componentId,
            items: items,
            total: nonNegative(dto.total) ?? 0,
            page: nonNegative(dto.page) ?? 0,
            size: nonNegative(dto.size) ?? 0,
            // 页码物理分页的 hasMore 由服务端按 total/offset 计算，客户端不二次推算
            hasMore: dto.hasMore ?? false
        ))
    }

    // MARK: - 文章详情

    static func mapArticleDetail(
        _ dto: ExploreArticleDetailDTO,
        expectedArticleId: String,
        expectedRevisionId: String
    ) -> Result<ExploreArticleDetailViewState, ExploreFailure> {
        guard let articleId = nonEmpty(dto.articleId),
              let revisionId = nonEmpty(dto.revisionId) else {
            return .failure(.invalidResponse)
        }
        guard articleId == expectedArticleId, revisionId == expectedRevisionId else {
            return .failure(.invalidResponse)
        }

        let sourceType = (dto.sourceType ?? "").uppercased()
        let body: ExploreArticleBody
        switch sourceType {
        case "OFFICIAL":
            guard let html = nonEmpty(dto.body) else {
                return .failure(.contentUnavailable)
            }
            body = .officialHTML(html)
        case "UGC_REFERENCE":
            body = .ugcReference(sourceContentId: nonEmpty(dto.sourceContentId),
                                 nativeRouteCode: nonEmpty(dto.nativeRouteCode))
        default:
            // 未知来源不允许猜测为官方正文或回退到其他内容
            return .failure(.contentUnavailable)
        }

        let images = mapImages(dto.images)
        let imageCount = effectiveImageCount(declared: dto.imageCount, images: images)
        return .success(ExploreArticleDetailViewState(
            articleId: articleId,
            revisionId: revisionId,
            title: nonEmpty(dto.title),
            summary: nonEmpty(dto.summary),
            cover: mapImage(dto.cover),
            images: images,
            imageCount: imageCount,
            imageLayout: resolveImageLayout(declared: dto.imageLayout, count: imageCount),
            authorName: nonEmpty(dto.authorName),
            authorAvatarURL: validRemoteURL(dto.authorAvatarUrl),
            displayAt: parseDate(dto.displayAt),
            body: body
        ))
    }

    // MARK: - 卡片详情

    static func mapCardDetail(
        _ dto: ExploreCardDetailDTO,
        expectedCardId: String,
        expectedRevisionId: String
    ) -> Result<ExploreCardDetailViewState, ExploreFailure> {
        guard let cardId = nonEmpty(dto.cardId),
              let revisionId = nonEmpty(dto.revisionId) else {
            return .failure(.invalidResponse)
        }
        guard cardId == expectedCardId, revisionId == expectedRevisionId else {
            return .failure(.invalidResponse)
        }

        let items = (dto.items ?? []).compactMap(mapArticleItem)
        let nextCursor = nonEmpty(dto.nextCursor)
        let hasMore = (dto.hasMore ?? false) && nextCursor != nil
        let cover = mapImage(dto.cover)
        let images = mapDetailImages(dto.images, cover: cover)
        let imageCount = effectiveImageCount(declared: dto.imageCount, images: images)
        return .success(ExploreCardDetailViewState(
            cardId: cardId,
            revisionId: revisionId,
            name: nonEmpty(dto.name),
            summary: nonEmpty(dto.summary),
            cover: cover,
            images: images,
            imageCount: imageCount,
            // 无可见图片时不建立媒体容器，避免声明数量凭空生成布局
            imageLayout: images.isEmpty ? nil : resolveImageLayout(declared: dto.imageLayout, count: imageCount),
            target: mapTarget(dto.target),
            items: items,
            hasMore: hasMore,
            nextCursor: hasMore ? nextCursor : nil
        ))
    }

    /// D-013-1 / D-013-3：新契约只消费 `images`；仅字段缺失时才以合法 `cover` 单图兼容。
    static func mapDetailImages(_ dtos: [ExploreImageDTO]?,
                                cover: ExploreImageViewState?) -> [ExploreImageViewState] {
        if let dtos = dtos {
            // 显式集合（含空数组）即事实，不插入、不前置 cover
            return mapImages(dtos)
        }
        guard let cover = cover, cover.isAvailable else { return [] }
        return [cover]
    }

    // MARK: - 条目

    static func mapArticleItem(_ dto: ExploreItemDTO) -> ExploreArticleCardViewState? {
        guard (dto.itemType ?? "").uppercased() == "ARTICLE",
              let itemId = nonEmpty(dto.itemId) else {
            return nil
        }
        let images = mapImages(dto.images)
        let imageCount = effectiveImageCount(declared: dto.imageCount, images: images)
        return ExploreArticleCardViewState(
            id: itemId,
            sortNo: dto.sortNo ?? 0,
            title: nonEmpty(dto.title),
            summary: nonEmpty(dto.summary),
            authorName: nonEmpty(dto.authorName),
            authorAvatarURL: validRemoteURL(dto.authorAvatarUrl),
            authorBadge: nonEmpty(dto.authorBadge),
            displayAt: parseDate(dto.displayAt),
            images: images,
            imageCount: imageCount,
            imageLayout: resolveImageLayout(declared: dto.imageLayout, count: imageCount),
            likeCount: nonNegative(dto.likeCount),
            commentCount: nonNegative(dto.commentCount),
            target: mapTarget(dto.target)
        )
    }

    static func mapCardItem(_ dto: ExploreItemDTO) -> ExploreCardItemViewState? {
        guard (dto.itemType ?? "").uppercased() == "CARD",
              let itemId = nonEmpty(dto.itemId) else {
            return nil
        }
        let cover = mapImage(dto.cover)
        let images = mapImages(dto.images)
        let imageCount = effectiveImageCount(declared: dto.imageCount, images: images)
        return ExploreCardItemViewState(
            id: itemId,
            cardId: nonEmpty(dto.cardId) ?? "",
            revisionId: nonEmpty(dto.revisionId) ?? "",
            name: nonEmpty(dto.name),
            summary: nonEmpty(dto.summary),
            cover: cover,
            images: images,
            imageCount: imageCount,
            imageLayout: images.isEmpty ? nil : resolveImageLayout(declared: dto.imageLayout, count: imageCount),
            target: mapTarget(dto.target)
        )
    }

    // MARK: - 社区帖子 / 社群条目（CR-026）

    /// 社区帖子卡片：`id` 取 `postId`（CMS 不输出 `itemId`），缺标识则丢弃（不可点击）。
    static func mapPostItem(_ dto: ExploreItemDTO) -> ExplorePostItemViewState? {
        guard (dto.itemType ?? "").uppercased() == "POST" else { return nil }
        guard let postId = nonEmpty(dto.postId) ?? nonEmpty(dto.itemId) else { return nil }
        let cover = mapImage(dto.cover)
        let images = mapImages(dto.images)
        let imageCount = effectiveImageCount(declared: dto.imageCount, images: images)
        return ExplorePostItemViewState(
            id: postId,
            postId: postId,
            userId: nonEmpty(dto.userId),
            authorName: nonEmpty(dto.authorName),
            authorAvatarURL: validRemoteURL(dto.authorAvatarUrl),
            content: nonEmpty(dto.content),
            cover: cover,
            images: images,
            imageCount: imageCount,
            imageLayout: images.isEmpty ? nil : resolveImageLayout(declared: dto.imageLayout, count: imageCount),
            topics: mapTopics(dto.topics),
            topicRefs: CommunityViewStateMapper.mapTopicRefs(dto.topicRefs),
            groupId: nonEmpty(dto.groupId),
            viewCount: nonNegative(dto.viewCount),
            likeCount: nonNegative(dto.likeCount),
            commentCount: nonNegative(dto.commentCount),
            createdAt: parseDate(dto.createdAt),
            target: mapTarget(dto.target),
            followed: dto.followed,
            location: CommunityViewStateMapper.mapLocation(dto.location)
        )
    }

    /// 社群条目：`id` 取 `groupId`，缺失则丢弃（不可点击）。
    static func mapGroupItem(_ dto: ExploreItemDTO) -> ExploreGroupItemViewState? {
        guard (dto.itemType ?? "").uppercased() == "GROUP" else { return nil }
        guard let groupId = nonEmpty(dto.groupId) ?? nonEmpty(dto.itemId) else { return nil }
        return ExploreGroupItemViewState(
            id: groupId,
            groupId: groupId,
            name: nonEmpty(dto.name),
            groupType: nonEmpty(dto.groupType),
            avatarURL: validRemoteURL(dto.avatar),
            description: nonEmpty(dto.description),
            memberCount: nonNegative(dto.memberCount),
            vehicleSeriesName: nonEmpty(dto.vehicleSeriesName),
            target: mapTarget(dto.target)
        )
    }

    /// 活动条目：CMS 读取时实时生成，**不带 `itemType` / `itemId`**，唯一必填为 `activityId`。
    /// 互动计数不可用（`interactionsUnavailable`）时计数字段一律置 nil，由视图展示「-」。
    static func mapActivityItem(_ dto: ExploreItemDTO) -> ExploreActivityItemViewState? {
        guard let activityId = nonEmpty(dto.activityId) else { return nil }
        let interactionsUnavailable = dto.interactionsUnavailable ?? false
        return ExploreActivityItemViewState(
            id: activityId,
            activityId: activityId,
            title: nonEmpty(dto.title),
            summary: nonEmpty(dto.summary),
            cover: mapImage(dto.cover),
            regionText: nonEmpty(dto.regionText),
            startAt: parseDate(dto.startAt),
            endAt: parseDate(dto.endAt),
            phase: ExploreActivityPhase.parse(dto.phase),
            likeCount: interactionsUnavailable ? nil : nonNegative(dto.likeCount),
            commentCount: interactionsUnavailable ? nil : nonNegative(dto.commentCount),
            interactionsUnavailable: interactionsUnavailable,
            target: mapTarget(dto.target)
        )
    }

    /// 话题标签：去空白、去空串、去重且保持服务端顺序
    static func mapTopics(_ topics: [String]?) -> [String] {
        var seen = Set<String>()
        var result: [String] = []
        for topic in topics ?? [] {
            let value = topic.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !value.isEmpty, !seen.contains(value) else { continue }
            seen.insert(value)
            result.append(value)
        }
        return result
    }

    // MARK: - 组件内容

    static func mapComponentContent(_ dto: ExploreComponentDTO) -> ExploreComponentContentViewState {
        switch (dto.type ?? "").uppercased() {
        case "CARD_GRID":
            return .cardGrid(mapCardGridComponent(dto))
        case "ARTICLE_FEED":
            return .articleFeed(makeArticleFeed(dto))
        case "COMMUNITY_FEED":
            return .communityFeed(makeCommunityFeed(dto))
        case "COMMUNITY_GROUP":
            return .communityGroup(makeCommunityGroup(dto))
        case "ACTIVITY_FEED":
            return .activityFeed(makeActivityFeed(dto))
        default:
            return .unknown
        }
    }

    /// 活动列表首屏：样式只接受 ADAPTIVE_GRID / HORIZONTAL_SCROLL / IMAGE_TEXT_LIST，
    /// 非法或缺失回退 `ADAPTIVE_GRID`；列数仅 2/3/4 有效，否则回退 2 列。
    /// `maxItems` 为服务端首屏约束，客户端只透传不校验。
    static func makeActivityFeed(_ dto: ExploreComponentDTO) -> ExploreActivityFeedComponentViewState {
        let style: ExploreActivityFeedStyle
        var columns: Int?
        switch (dto.style ?? "ADAPTIVE_GRID").uppercased() {
        case "HORIZONTAL_SCROLL":
            style = .horizontalScroll
        case "IMAGE_TEXT_LIST":
            style = .imageTextList
        case "ADAPTIVE_GRID":
            let normalized = normalizedActivityColumns(dto.columns)
            columns = normalized
            style = .adaptiveGrid(columns: normalized)
        default:
            let normalized = normalizedActivityColumns(dto.columns)
            columns = normalized
            style = .adaptiveGrid(columns: normalized)
        }
        let items = (dto.items ?? []).compactMap(mapActivityItem)
        return ExploreActivityFeedComponentViewState(style: style,
                                                     columns: columns,
                                                     items: items,
                                                     total: nonNegative(dto.total) ?? 0,
                                                     page: nonNegative(dto.page) ?? 0,
                                                     size: nonNegative(dto.size) ?? 0,
                                                     hasMore: dto.hasMore ?? false)
    }

    /// 活动列表网格列数：仅 2/3/4 有效（缺失 / 非法回退 2 列，与社群宫格同口径）
    static func normalizedActivityColumns(_ columns: Int?) -> Int {
        guard let columns = columns, [2, 3, 4].contains(columns) else { return 2 }
        return columns
    }

    /// 社区流首屏：游标由服务端不透明下发，客户端不改写
    static func makeCommunityFeed(_ dto: ExploreComponentDTO) -> ExploreCommunityFeedComponentViewState {
        let items = (dto.items ?? []).compactMap(mapPostItem)
        let nextCursor = nonEmpty(dto.nextCursor)
        let hasMore = (dto.hasMore ?? false) && nextCursor != nil
        return ExploreCommunityFeedComponentViewState(sort: nonEmpty(dto.sort)?.lowercased(),
                                                      items: items,
                                                      hasMore: hasMore,
                                                      nextCursor: hasMore ? nextCursor : nil)
    }

    /// 社群宫格首屏：物理分页；`columns` 仅接受 2/3/4，否则回退 2 列
    static func makeCommunityGroup(_ dto: ExploreComponentDTO) -> ExploreCommunityGroupComponentViewState {
        let items = (dto.items ?? []).compactMap(mapGroupItem)
        let total = nonNegative(dto.total) ?? 0
        let page = nonNegative(dto.page) ?? 0
        let size = nonNegative(dto.size) ?? 0
        let hasMore = (dto.hasMore ?? false) && hasGroupNextPage(total: total, page: page, size: size, current: items.count)
        return ExploreCommunityGroupComponentViewState(groupType: nonEmpty(dto.groupType),
                                                       columns: normalizedGroupColumns(dto.columns),
                                                       items: items,
                                                       total: total,
                                                       page: page,
                                                       size: size,
                                                       hasMore: hasMore)
    }

    /// 社群列数：仅 2/3/4 有效（CMS 缺省时回退 2 列）
    static func normalizedGroupColumns(_ columns: Int?) -> Int {
        guard let columns = columns, [2, 3, 4].contains(columns) else { return 2 }
        return columns
    }

    /// 社群是否有下一页：服务端 `hasMore` 与 `total/page/size` 双校验
    static func hasGroupNextPage(total: Int, page: Int, size: Int, current: Int) -> Bool {
        guard size > 0 else { return false }
        return page * size + current < total
    }

    static func mapCardGridComponent(_ dto: ExploreComponentDTO) -> ExploreCardGridComponentViewState {
        let style: ExploreCardGridStyle
        switch (dto.style ?? "ADAPTIVE_GRID").uppercased() {
        case "CAROUSEL":
            style = .carousel
        case "HORIZONTAL_SCROLL":
            style = .horizontalScroll
        case "IMAGE_TEXT_LIST":
            style = .imageTextList
        case "ADAPTIVE_GRID":
            let columns = [2, 3, 4].contains(dto.columns ?? 4) ? (dto.columns ?? 4) : 4
            style = .adaptiveGrid(columns: columns)
        default:
            style = .adaptiveGrid(columns: 4)
        }

        let interval = dto.intervalSeconds ?? 5
        let safeInterval = (3...10).contains(interval) ? interval : 5
        let items = (dto.items ?? []).compactMap(mapCardItem)
        return ExploreCardGridComponentViewState(style: style,
                                                 intervalSeconds: safeInterval,
                                                 items: items)
    }

    static func makeArticleFeed(_ dto: ExploreComponentDTO) -> ExploreArticleFeedComponentViewState {
        let items = (dto.items ?? []).compactMap(mapArticleItem)
        let nextCursor = nonEmpty(dto.nextCursor)
        let hasMore = (dto.hasMore ?? false) && nextCursor != nil
        return ExploreArticleFeedComponentViewState(items: items,
                                                    hasMore: hasMore,
                                                    nextCursor: hasMore ? nextCursor : nil)
    }

    // MARK: - 目标

    static func mapTarget(_ dto: ExploreTargetDTO?) -> ExploreTargetViewState {
        guard let dto = dto else { return .invalid }
        switch (dto.type ?? "").uppercased() {
        case "ARTICLE":
            guard let articleId = nonEmpty(dto.articleId),
                  let revisionId = nonEmpty(dto.revisionId) else {
                return .invalid
            }
            return .article(ArticleRevisionRef(articleId: articleId, revisionId: revisionId))
        case "CARD":
            guard let cardId = nonEmpty(dto.cardId),
                  let revisionId = nonEmpty(dto.revisionId) else {
                return .invalid
            }
            return .card(CardRevisionRef(cardId: cardId, revisionId: revisionId))
        case "POST":
            guard let postId = nonEmpty(dto.postId) else { return .invalid }
            return .post(postId: postId)
        case "GROUP":
            guard let groupId = nonEmpty(dto.groupId) else { return .invalid }
            return .group(groupId: groupId)
        case "ACTIVITY":
            // 活动目标不带 revisionId（MKT-CMS-DSN-CR-008 §7.1）
            guard let activityId = nonEmpty(dto.activityId) else { return .invalid }
            return .activity(activityId: activityId)
        case "H5":
            guard let raw = nonEmpty(dto.url), let url = URL(string: raw) else {
                return .invalid
            }
            return .h5(url)
        case "NATIVE":
            guard let routeCode = nonEmpty(dto.routeCode) else {
                return .invalid
            }
            return .native(routeCode: routeCode, params: dto.params ?? [:])
        default:
            return .invalid
        }
    }

    // MARK: - 活动详情（CR-027）

    /// 活动详情映射：`activityId` 必须与请求一致；`published` 缺失即不可读。
    /// 正文缺失只隐藏正文区（标题/图集仍可展示），不虚构内容。
    static func mapActivityDetail(
        _ dto: ExploreActivityDetailDTO,
        expectedActivityId: String
    ) -> Result<ExploreActivityDetailViewState, ExploreFailure> {
        guard let activityId = nonEmpty(dto.activityId) else {
            return .failure(.invalidResponse)
        }
        guard activityId == expectedActivityId else {
            // 服务端返回了不属于本次请求的活动：不得用错误内容覆盖页面
            return .failure(.invalidResponse)
        }
        guard let published = dto.published,
              let revisionId = nonEmpty(published.revisionId) else {
            return .failure(.contentUnavailable)
        }

        let cover = mapImage(published.cover)
        let images = mapDetailImages(published.images, cover: cover)
        let imageCount = effectiveImageCount(declared: published.imageCount, images: images)
        return .success(ExploreActivityDetailViewState(
            activityId: activityId,
            revisionId: revisionId,
            revisionNo: published.revisionNo,
            phase: ExploreActivityPhase.parse(dto.phase),
            title: nonEmpty(published.title),
            summary: nonEmpty(published.summary),
            regionText: nonEmpty(published.regionText),
            startAt: parseDate(published.startAt),
            endAt: parseDate(published.endAt),
            commentable: published.commentable,
            likeable: published.likeable,
            contentType: nonEmpty(published.contentType),
            contentHash: nonEmpty(published.contentHash),
            cover: cover,
            images: images,
            imageCount: imageCount,
            imageLayout: images.isEmpty ? nil : resolveImageLayout(declared: published.imageLayout, count: imageCount),
            bodyHTML: nonEmpty(published.body),
            likeCount: nonNegative(dto.likeCount),
            commentCount: nonNegative(dto.commentCount),
            interactionsUnavailable: dto.interactionsUnavailable ?? false
        ))
    }

    // MARK: - 图片与布局

    static func mapImage(_ dto: ExploreImageDTO?) -> ExploreImageViewState? {
        guard let dto = dto else { return nil }
        let width = (dto.width ?? 0) > 0 ? dto.width : nil
        let height = (dto.height ?? 0) > 0 ? dto.height : nil
        let size = (dto.size ?? 0) > 0 ? dto.size : nil
        return ExploreImageViewState(
            url: validRemoteURL(dto.url),
            width: width,
            height: height,
            mime: nonEmpty(dto.mime),
            size: size
        )
    }

    static func mapImages(_ dtos: [ExploreImageDTO]?) -> [ExploreImageViewState] {
        return (dtos ?? []).map { mapImage($0) ?? ExploreImageViewState(url: nil,
                                                                      width: nil,
                                                                      height: nil,
                                                                      mime: nil,
                                                                      size: nil) }
    }

    static func effectiveImageCount(declared: Int?, images: [ExploreImageViewState]) -> Int {
        return max(max(declared ?? 0, images.count), 0)
    }

    /// 服务端布局仅在可识别且与数量兼容时采用，否则按数量推导
    static func resolveImageLayout(declared: String?, count: Int) -> ExploreImageLayout? {
        guard count > 0 else { return nil }
        if let declared = declared,
           let layout = ExploreImageLayout(rawValue: declared.uppercased()),
           isCompatible(layout, count: count) {
            return layout
        }
        switch count {
        case 1: return .single
        case 2: return .twoColumns
        case 3: return .oneLargeTwoSmall
        case 4: return .twoByTwo
        case 5...9: return .threeColumns
        default: return .nineGridWithCount
        }
    }

    static func isCompatible(_ layout: ExploreImageLayout, count: Int) -> Bool {
        switch layout {
        case .single: return count == 1
        case .twoColumns: return count == 2
        case .oneLargeTwoSmall: return count == 3
        case .twoByTwo: return count == 4
        case .threeColumns: return (5...9).contains(count)
        case .nineGridWithCount: return count >= 9
        }
    }

    // MARK: - Helpers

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

    /// 计数只接受非负值：负数视为脏数据，按缺失处理，避免渲染出不可能的读数
    static func nonNegative(_ value: Int?) -> Int? {
        guard let value = value, value >= 0 else { return nil }
        return value
    }

    /// 服务端 Long 计数（活动互动）：负值按缺失，溢出钳制
    static func nonNegative(_ value: Int64?) -> Int? {
        guard let value = value, value >= 0 else { return nil }
        if value > Int64(Int.max) { return Int.max }
        return Int(value)
    }

    static func nonEmpty(_ text: String?) -> String? {
        guard let text = text else { return nil }
        let value = text.trimmingCharacters(in: .whitespacesAndNewlines)
        return value.isEmpty ? nil : value
    }

    private static func trimmed(_ text: String) -> String {
        return text.trimmingCharacters(in: .whitespacesAndNewlines)
    }
}
