//
//  ActivityDecodingTests.swift
//  iovTests
//
//  Created by CR IOS-APP-DSN-CR-027 on 2026/12/09.
//

import XCTest
@testable import iov

/// §35.4 / §35.5：活动详情 DTO 解码、ACTIVITY 目标解析、详情映射与展示状态。
final class ActivityDecodingTests: XCTestCase {

    private let decoder = JSONDecoder()

    // MARK: - DTO 解码

    func testActivityDetailDecodesPublishedSnapshot() throws {
        let data = try JSONSerialization.data(withJSONObject: activityDetailJSON())
        let dto = try decoder.decode(ExploreActivityDetailDTO.self, from: data)

        XCTAssertEqual(dto.activityId, "act-1")
        XCTAssertEqual(dto.phase, "ONGOING")
        XCTAssertEqual(dto.published?.revisionId, "actr-1")
        XCTAssertEqual(dto.published?.revisionNo, 1)
        XCTAssertEqual(dto.published?.title, "冬季车主开放日")
        XCTAssertEqual(dto.published?.summary, "车主聚会")
        XCTAssertEqual(dto.published?.regionText, "上海")
        XCTAssertEqual(dto.published?.startAt, "2026-12-09T10:00:00Z")
        XCTAssertEqual(dto.published?.endAt, "2026-12-09T12:00:00Z")
        XCTAssertEqual(dto.published?.commentable, true)
        XCTAssertEqual(dto.published?.likeable, true)
        XCTAssertEqual(dto.published?.imageCount, 1)
        XCTAssertEqual(dto.published?.imageLayout, "SINGLE")
        XCTAssertEqual(dto.published?.body, "<p>正文</p>")
        XCTAssertEqual(dto.likeCount, 3)
        XCTAssertEqual(dto.commentCount, 2)
        XCTAssertEqual(dto.interactionsUnavailable, false)
    }

    func testActivityDetailToleratesMissingOptionalsAndUnavailableCounts() throws {
        var published: [String: Any] = [
            "revisionId": "actr-1",
            "title": "只有标题"
        ]
        published["images"] = []
        let payload = activityDetailJSON(published: published,
                                         likeCount: nil,
                                         commentCount: nil,
                                         interactionsUnavailable: true)
        let data = try JSONSerialization.data(withJSONObject: payload)
        let dto = try decoder.decode(ExploreActivityDetailDTO.self, from: data)

        XCTAssertNil(dto.published?.summary)
        XCTAssertNil(dto.published?.startAt)
        XCTAssertNil(dto.published?.body)
        XCTAssertEqual(dto.published?.images?.count, 0)
        XCTAssertNil(dto.likeCount)
        XCTAssertNil(dto.commentCount)
        XCTAssertEqual(dto.interactionsUnavailable, true)
    }

    func testActivityDetailToleratesMissingPublishedObject() throws {
        let data = try JSONSerialization.data(withJSONObject: [
            "activityId": "act-1",
            "phase": "ONGOING"
        ])
        let dto = try decoder.decode(ExploreActivityDetailDTO.self, from: data)
        XCTAssertNil(dto.published)

        let mapped = ExploreViewStateMapper.mapActivityDetail(dto, expectedActivityId: "act-1")
        guard case let .failure(failure) = mapped else {
            return XCTFail("缺少 published 必须不可读")
        }
        XCTAssertEqual(failure, .contentUnavailable)
    }

    // MARK: - 展示状态

    func testPhaseParsingKeepsUnknownValues() {
        XCTAssertEqual(ExploreActivityPhase.parse("UPCOMING"), .upcoming)
        XCTAssertEqual(ExploreActivityPhase.parse("ongoing"), .ongoing)
        XCTAssertEqual(ExploreActivityPhase.parse("ENDED"), .ended)
        XCTAssertEqual(ExploreActivityPhase.parse("PAUSED"), .unknown(raw: "PAUSED"))
        XCTAssertEqual(ExploreActivityPhase.parse(nil), .unknown(raw: "-"))
    }

    // MARK: - 目标

    func testActivityTargetMappingRequiresActivityId() throws {
        let valid = try decoder.decode(ExploreTargetDTO.self,
                                       from: JSONSerialization.data(withJSONObject: ["type": "ACTIVITY", "activityId": "act-1"]))
        XCTAssertEqual(ExploreViewStateMapper.mapTarget(valid), .activity(activityId: "act-1"))

        let missing = try decoder.decode(ExploreTargetDTO.self,
                                         from: JSONSerialization.data(withJSONObject: ["type": "ACTIVITY", "activityId": "   "]))
        XCTAssertEqual(ExploreViewStateMapper.mapTarget(missing), .invalid)

        let resolved = ExploreTargetResolver().resolve(.activity(activityId: "act-1"))
        XCTAssertEqual(resolved, .success(.activity(activityId: "act-1")))

        let empty = ExploreTargetResolver().resolve(.activity(activityId: "  "))
        guard case .failure = empty else {
            return XCTFail("空 activityId 必须拒绝")
        }
    }

    func testActivityTargetDecodesWithoutRevisionId() throws {
        let data = try JSONSerialization.data(withJSONObject: ["type": "ACTIVITY", "activityId": "act-9"])
        let target = try decoder.decode(ExploreTargetDTO.self, from: data)
        XCTAssertEqual(ExploreViewStateMapper.mapTarget(target), .activity(activityId: "act-9"))
    }

    // MARK: - 详情映射

    func testActivityDetailMappingFullPayload() throws {
        let data = try JSONSerialization.data(withJSONObject: activityDetailJSON())
        let dto = try decoder.decode(ExploreActivityDetailDTO.self, from: data)

        guard case let .success(detail) = ExploreViewStateMapper.mapActivityDetail(dto, expectedActivityId: "act-1") else {
            return XCTFail("详情应映射成功")
        }
        XCTAssertEqual(detail.activityId, "act-1")
        XCTAssertEqual(detail.revisionId, "actr-1")
        XCTAssertEqual(detail.phase, .ongoing)
        XCTAssertEqual(detail.title, "冬季车主开放日")
        XCTAssertEqual(detail.summary, "车主聚会")
        XCTAssertEqual(detail.regionText, "上海")
        XCTAssertNotNil(detail.startAt)
        XCTAssertNotNil(detail.endAt)
        XCTAssertEqual(detail.commentable, true)
        XCTAssertEqual(detail.likeable, true)
        XCTAssertEqual(detail.images.count, 1)
        XCTAssertEqual(detail.galleryImages.count, 1)
        XCTAssertEqual(detail.imageLayout, .single)
        XCTAssertEqual(detail.bodyHTML, "<p>正文</p>")
        XCTAssertEqual(detail.likeCount, 3)
        XCTAssertEqual(detail.commentCount, 2)
        XCTAssertFalse(detail.interactionsUnavailable)
        XCTAssertTrue(detail.hasInteractionMetrics)
    }

    func testActivityDetailMappingRejectsMismatchedActivityId() throws {
        let data = try JSONSerialization.data(withJSONObject: activityDetailJSON(activityId: "act-2"))
        let dto = try decoder.decode(ExploreActivityDetailDTO.self, from: data)

        guard case let .failure(failure) = ExploreViewStateMapper.mapActivityDetail(dto, expectedActivityId: "act-1") else {
            return XCTFail("错配活动不得覆盖页面")
        }
        XCTAssertEqual(failure, .invalidResponse)
    }

    func testActivityDetailMappingTreatsExplicitEmptyImagesAsFact() throws {
        var published = activityPublishedJSON()
        published["images"] = []
        published["imageCount"] = 0
        let data = try JSONSerialization.data(withJSONObject: activityDetailJSON(published: published))
        let dto = try decoder.decode(ExploreActivityDetailDTO.self, from: data)

        guard case let .success(detail) = ExploreViewStateMapper.mapActivityDetail(dto, expectedActivityId: "act-1") else {
            return XCTFail("详情应映射成功")
        }
        XCTAssertTrue(detail.images.isEmpty)
        XCTAssertTrue(detail.galleryImages.isEmpty)
        XCTAssertNil(detail.imageLayout, "无图片不建立媒体容器")
    }

    func testActivityDetailMappingDropsInvalidImageURL() throws {
        var published = activityPublishedJSON(images: [
            ["url": "ftp://assets.example/a.png", "width": 100, "height": 100, "mime": "image/png", "size": 1],
            ["url": "https://assets.example/b.png", "width": 100, "height": 100, "mime": "image/png", "size": 1]
        ])
        published["imageLayout"] = "TWO_COLUMNS"
        let data = try JSONSerialization.data(withJSONObject: activityDetailJSON(published: published))
        let dto = try decoder.decode(ExploreActivityDetailDTO.self, from: data)

        guard case let .success(detail) = ExploreViewStateMapper.mapActivityDetail(dto, expectedActivityId: "act-1") else {
            return XCTFail("详情应映射成功")
        }
        XCTAssertEqual(detail.galleryImages.count, 1, "非法 URL 丢弃，不占位")
    }

    func testActivityDetailWithoutBodyStillReadable() throws {
        var published = activityPublishedJSON()
        published.removeValue(forKey: "body")
        let data = try JSONSerialization.data(withJSONObject: activityDetailJSON(published: published))
        let dto = try decoder.decode(ExploreActivityDetailDTO.self, from: data)

        guard case let .success(detail) = ExploreViewStateMapper.mapActivityDetail(dto, expectedActivityId: "act-1") else {
            return XCTFail("正文缺失只隐藏正文区")
        }
        XCTAssertNil(detail.bodyHTML)
    }

    // MARK: - 互动 DTO

    func testCommentDTOMapsBizTargetAndStatus() throws {
        let data = try JSONSerialization.data(withJSONObject: [
            "commentId": "c-1",
            "bizType": "ACTIVITY",
            "bizId": "act-1",
            "content": "活动评论",
            "status": "PENDING",
            "rootId": "0",
            "replyCount": 0
        ])
        let dto = try decoder.decode(CommCommentDTO.self, from: data)
        XCTAssertEqual(dto.bizType, "ACTIVITY")
        XCTAssertEqual(dto.bizId, "act-1")
        XCTAssertNil(dto.postId, "活动评论 postId 必须为 nil，不得折叠为空串")

        guard let comment = CommunityViewStateMapper.mapComment(dto) else {
            return XCTFail("评论应映射成功")
        }
        XCTAssertEqual(comment.status, "PENDING")
        XCTAssertEqual(comment.postId, nil)
    }

    func testInteractionStatDecodesNullableSwitches() throws {
        let data = try JSONSerialization.data(withJSONObject: [
            "bizType": "ACTIVITY",
            "bizId": "act-1",
            "likeCount": 7,
            "commentCount": 3,
            "liked": true,
            "commentable": NSNull(),
            "likeable": true
        ])
        let dto = try decoder.decode(CommInteractionStatDTO.self, from: data)
        XCTAssertEqual(dto.likeCount, 7)
        XCTAssertEqual(dto.commentCount, 3)
        XCTAssertEqual(dto.liked, true)
        XCTAssertNil(dto.commentable)
        XCTAssertEqual(dto.likeable, true)

        guard case let .success(stat) = CommunityViewStateMapper.mapInteractionStat(dto, expectedBizId: "act-1") else {
            return XCTFail("计数应映射成功")
        }
        XCTAssertEqual(stat.likeCount, 7)
        XCTAssertEqual(stat.commentCount, 3)
        XCTAssertTrue(stat.liked)
        XCTAssertNil(stat.commentable, "读路径不调 CMS，开关可能为 nil")
        XCTAssertEqual(stat.likeable, true)
    }

    func testInteractionStatRejectsMismatchedBizId() throws {
        let data = try JSONSerialization.data(withJSONObject: [
            "bizId": "act-2",
            "likeCount": 1,
            "commentCount": 1
        ])
        let dto = try decoder.decode(CommInteractionStatDTO.self, from: data)
        guard case let .failure(failure) = CommunityViewStateMapper.mapInteractionStat(dto, expectedBizId: "act-1") else {
            return XCTFail("错配 bizId 必须拒绝")
        }
        XCTAssertEqual(failure, .invalidResponse)
    }

    func testCommentsPageHasMoreUsesServerTotal() throws {
        let data = try JSONSerialization.data(withJSONObject: [
            "items": [
                ["commentId": "c-1", "bizType": "ACTIVITY", "bizId": "act-1", "status": "VISIBLE"]
            ],
            "total": 25,
            "page": 0,
            "size": 20
        ])
        let dto = try decoder.decode(CommPageDTO<CommCommentDTO>.self, from: data)
        guard case let .success(page) = CommunityViewStateMapper.mapCommentsPage(dto, bizType: "ACTIVITY", bizId: "act-1") else {
            return XCTFail("评论分页应映射成功")
        }
        XCTAssertEqual(page.items.map(\.id), ["c-1"])
        XCTAssertEqual(page.total, 25)
        XCTAssertTrue(page.hasMore)
    }
}
