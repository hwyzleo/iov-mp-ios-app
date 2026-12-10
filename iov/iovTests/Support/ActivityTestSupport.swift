//
//  ActivityTestSupport.swift
//  iovTests
//
//  Created by CR IOS-APP-DSN-CR-027 on 2026/12/09.
//

import Foundation
import XCTest
@testable import iov

// MARK: - 活动详情视图状态

func activityImage(_ url: String, width: Int? = 1080, height: Int? = 1440) -> ExploreImageViewState {
    ExploreImageViewState(url: URL(string: url), width: width, height: height, mime: "image/png", size: 1024)
}

func activityDetailState(_ activityId: String = "act-1",
                         revisionId: String = "actr-1",
                         phase: ExploreActivityPhase = .ongoing,
                         title: String? = "冬季车主开放日",
                         summary: String? = "车主聚会",
                         regionText: String? = "上海",
                         startAt: Date? = Date(timeIntervalSince1970: 1_797_000_000),
                         endAt: Date? = Date(timeIntervalSince1970: 1_797_007_200),
                         commentable: Bool? = true,
                         likeable: Bool? = true,
                         images: [ExploreImageViewState]? = nil,
                         imageCount: Int? = nil,
                         bodyHTML: String? = "<p>正文</p>",
                         likeCount: Int? = 3,
                         commentCount: Int? = 2,
                         interactionsUnavailable: Bool = false) -> ExploreActivityDetailViewState {
    let resolvedImages = images ?? [activityImage("https://assets.example/a.png")]
    let resolvedCount = imageCount ?? resolvedImages.count
    return ExploreActivityDetailViewState(
        activityId: activityId,
        revisionId: revisionId,
        revisionNo: 1,
        phase: phase,
        title: title,
        summary: summary,
        regionText: regionText,
        startAt: startAt,
        endAt: endAt,
        commentable: commentable,
        likeable: likeable,
        contentType: "text/html; charset=utf-8",
        contentHash: "hash",
        cover: resolvedImages.first,
        images: resolvedImages,
        imageCount: resolvedCount,
        imageLayout: resolvedImages.isEmpty ? nil : ExploreViewStateMapper.resolveImageLayout(declared: nil, count: resolvedCount),
        bodyHTML: bodyHTML,
        likeCount: likeCount,
        commentCount: commentCount,
        interactionsUnavailable: interactionsUnavailable
    )
}

// MARK: - 互动评论 / 计数

func activityCommentState(_ commentId: String,
                          userId: String = "u-1",
                          authorName: String? = "评论者",
                          content: String = "评论内容",
                          parentId: String? = nil,
                          replyCount: Int = 0,
                          status: String? = "VISIBLE") -> CommunityCommentViewState {
    CommunityCommentViewState(id: commentId,
                              postId: nil,
                              userId: userId,
                              authorName: authorName,
                              authorAvatarURL: nil,
                              content: content,
                              rootId: "0",
                              parentId: parentId,
                              replyToUserId: nil,
                              likeCount: 0,
                              replyCount: replyCount,
                              status: status,
                              createdAt: Date(timeIntervalSince1970: 1_797_000_000))
}

func activityCommentsPageState(_ bizId: String = "act-1",
                               page: Int,
                               items: [CommunityCommentViewState],
                               total: Int,
                               size: Int = 20,
                               hasMore: Bool? = nil) -> CommunityCommentPageViewState {
    CommunityCommentPageViewState(bizType: CommunityActivityConstants.bizType,
                                  bizId: bizId,
                                  items: items,
                                  total: total,
                                  page: page,
                                  size: size,
                                  hasMore: hasMore ?? CommunityPagingRule.hasMore(total: total,
                                                                                   page: page,
                                                                                   size: size,
                                                                                   current: items.count))
}

func activityStatState(_ bizId: String = "act-1",
                       likeCount: Int = 5,
                       commentCount: Int = 4,
                       liked: Bool = false,
                       commentable: Bool? = nil,
                       likeable: Bool? = nil) -> CommunityInteractionStatViewState {
    CommunityInteractionStatViewState(bizType: CommunityActivityConstants.bizType,
                                      bizId: bizId,
                                      likeCount: likeCount,
                                      commentCount: commentCount,
                                      liked: liked,
                                      commentable: commentable,
                                      likeable: likeable)
}

// MARK: - 活动评论 JSON（MKT-COMM 同构样例）

func activityCommentDTO(_ commentId: String,
                        bizType: String = "ACTIVITY",
                        bizId: String = "act-1",
                        userId: String = "u-1",
                        authorName: String? = "评论者",
                        content: String = "活动评论",
                        status: String = "VISIBLE",
                        replyCount: Int64 = 0,
                        createdAt: String = "2026-12-09T08:25:40.506Z") -> [String: Any] {
    var payload: [String: Any] = [
        "commentId": commentId,
        "bizType": bizType,
        "bizId": bizId,
        "userId": userId,
        "content": content,
        "status": status,
        "rootId": "0",
        "replyCount": replyCount,
        "likeCount": 0,
        "createdAt": createdAt
    ]
    if let authorName = authorName { payload["authorName"] = authorName }
    return payload
}

// MARK: - 活动详情 JSON（CMS 同构样例）

func activityPublishedJSON(revisionId: String = "actr-1",
                           revisionNo: Int = 1,
                           title: String = "冬季车主开放日",
                           summary: String? = "车主聚会",
                           regionText: String = "上海",
                           startAt: String = "2026-12-09T10:00:00Z",
                           endAt: String = "2026-12-09T12:00:00Z",
                           commentable: Bool = true,
                           likeable: Bool = true,
                           body: String? = "<p>正文</p>",
                           images: [Any] = [
                               ["url": "https://assets.example/a.png",
                                "width": 1080,
                                "height": 1440,
                                "mime": "image/png",
                                "size": 1024]
                           ],
                           imageLayout: String? = "SINGLE") -> [String: Any] {
    var payload: [String: Any] = [
        "revisionId": revisionId,
        "revisionNo": revisionNo,
        "title": title,
        "regionText": regionText,
        "startAt": startAt,
        "endAt": endAt,
        "commentable": commentable,
        "likeable": likeable,
        "contentType": "text/html; charset=utf-8",
        "contentHash": "hash",
        "images": images,
        "imageCount": images.count
    ]
    if let summary = summary { payload["summary"] = summary }
    if let body = body { payload["body"] = body }
    if let imageLayout = imageLayout { payload["imageLayout"] = imageLayout }
    return payload
}

func activityDetailJSON(activityId: String = "act-1",
                        phase: String = "ONGOING",
                        published: [String: Any]? = nil,
                        likeCount: Int? = 3,
                        commentCount: Int? = 2,
                        interactionsUnavailable: Bool = false) -> [String: Any] {
    var payload: [String: Any] = [
        "activityId": activityId,
        "phase": phase,
        "published": published ?? activityPublishedJSON(),
        "interactionsUnavailable": interactionsUnavailable
    ]
    if let likeCount = likeCount { payload["likeCount"] = likeCount }
    if let commentCount = commentCount { payload["commentCount"] = commentCount }
    return payload
}
