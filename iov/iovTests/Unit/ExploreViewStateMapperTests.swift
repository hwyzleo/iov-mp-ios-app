//
//  ExploreViewStateMapperTests.swift
//  iovTests
//
//  Created by CR IOS-APP-DSN-CR-012 on 2026/11/26.
//

import XCTest
@testable import iov

/// TC-012-1 / TC-012-2 / TC-012-3 / TC-012-4：排序、回退、媒体布局与可选字段。
final class ExploreViewStateMapperTests: XCTestCase {

    // MARK: - 排序与空态

    func testComponentsSortBySortNoAndKeepStableOrderForTies() throws {
        let payload = explorePage(channelCode: "recommend", components: [
            exploreFeedComponent("feed-b", sortNo: 2, items: []),
            exploreCardComponent("banner-a", sortNo: 1, style: "CAROUSEL", items: []),
            exploreFeedComponent("feed-c", sortNo: 2, items: [])
        ])
        let page = try mapExplorePage(payload)
        XCTAssertEqual(page.components.map(\.id), ["banner-a", "feed-b", "feed-c"])
    }

    func testMissingComponentIdIsSkipped() throws {
        let payload = explorePage(channelCode: "recommend", components: [
            ["type": "ARTICLE_FEED", "sortNo": 1, "items": []],
            exploreFeedComponent("feed-1", sortNo: 2, items: [])
        ])
        let page = try mapExplorePage(payload)
        XCTAssertEqual(page.components.map(\.id), ["feed-1"])
    }

    func testUnsupportedSchemaVersionAndMissingRequiredFieldsFail() throws {
        let dto = try decodeExplore(ExplorePageDTO.self,
                                    explorePage(channelCode: "recommend",
                                                schemaVersion: 2,
                                                components: []))
        guard case let .failure(failure) = ExploreViewStateMapper.mapPage(dto) else {
            return XCTFail("expected failure")
        }
        XCTAssertEqual(failure, .unsupportedSchemaVersion(2))

        let missing = try decodeExplore(ExplorePageDTO.self,
                                        ["schemaVersion": 1,
                                         "channel": ["code": "recommend"],
                                         "components": []])
        guard case let .failure(missingFailure) = ExploreViewStateMapper.mapPage(missing) else {
            return XCTFail("expected failure")
        }
        XCTAssertEqual(missingFailure, .invalidResponse)
    }

    // MARK: - 卡片轮播（CARD_GRID style=CAROUSEL）

    func testCarouselIntervalFallsBackToFiveSeconds() throws {
        func interval(_ raw: Int?) throws -> Int {
            let payload = explorePage(channelCode: "recommend",
                                      components: [exploreCardComponent("b1",
                                                                        style: "CAROUSEL",
                                                                        intervalSeconds: raw,
                                                                        items: [])])
            let page = try mapExplorePage(payload)
            guard case let .cardGrid(grid) = page.components[0].content else {
                throw ExploreFailure.invalidResponse
            }
            return grid.intervalSeconds
        }
        XCTAssertEqual(try interval(nil), 5)
        XCTAssertEqual(try interval(2), 5)
        XCTAssertEqual(try interval(11), 5)
        XCTAssertEqual(try interval(3), 3)
        XCTAssertEqual(try interval(10), 10)
    }

    func testEmptyCardItemsProduceEmptyComponentContent() throws {
        let payload = explorePage(channelCode: "recommend",
                                  components: [exploreCardComponent("b1", style: "CAROUSEL", items: [])])
        let page = try mapExplorePage(payload)
        guard case let .cardGrid(grid) = page.components[0].content else {
            return XCTFail("expected card grid")
        }
        XCTAssertTrue(grid.items.isEmpty)
    }

    // MARK: - 卡片名称摘要 / 卡片互动指标（CR-020）

    func testCardNameAndSummaryComeFromSnapshot() throws {
        let payload = explorePage(channelCode: "recommend", components: [
            exploreCardComponent("b1", style: "CAROUSEL", items: [
                exploreCardItem("i1", name: "尽享雪地之美", summary: "全地形雪地模式深度体验"),
                exploreCardItem("i2", name: "无摘要", summary: "  ")
            ])
        ])
        let page = try mapExplorePage(payload)
        guard case let .cardGrid(grid) = page.components[0].content else {
            return XCTFail("expected card grid")
        }
        XCTAssertEqual(grid.items[0].name, "尽享雪地之美")
        XCTAssertEqual(grid.items[0].summary, "全地形雪地模式深度体验")
        XCTAssertEqual(grid.items[0].cardId, "i1")
        XCTAssertEqual(grid.items[0].revisionId, "rev-i1")
        XCTAssertEqual(grid.items[0].target, .card(CardRevisionRef(cardId: "i1", revisionId: "rev-i1")))
        // 空白摘要按缺失处理，焦点卡不再残留空行
        XCTAssertNil(grid.items[1].summary)
    }

    func testArticleCardMapsAuthorBadgeAndInteractionMetrics() throws {
        let payload = explorePage(channelCode: "recommend", components: [
            exploreFeedComponent("f1", items: [
                exploreArticleItem("a1",
                                   authorName: "hwyz_leo",
                                   authorBadge: "车主",
                                   likeCount: 128,
                                   commentCount: 34)
            ])
        ])
        let page = try mapExplorePage(payload)
        guard case let .articleFeed(feed) = page.components[0].content else {
            return XCTFail("expected feed")
        }
        XCTAssertEqual(feed.items[0].authorBadge, "车主")
        XCTAssertEqual(feed.items[0].likeCount, 128)
        XCTAssertEqual(feed.items[0].commentCount, 34)
        XCTAssertTrue(feed.items[0].hasInteractionMetrics)
    }

    func testArticleCardDropsNegativeCountsAndBadge() throws {
        let payload = explorePage(channelCode: "recommend", components: [
            exploreFeedComponent("f1", items: [
                exploreArticleItem("a1",
                                   authorBadge: "  ",
                                   likeCount: -1,
                                   commentCount: nil)
            ])
        ])
        let page = try mapExplorePage(payload)
        guard case let .articleFeed(feed) = page.components[0].content else {
            return XCTFail("expected feed")
        }
        // 负数是脏数据：按缺失处理，不得渲染出不可能的读数
        XCTAssertNil(feed.items[0].authorBadge)
        XCTAssertNil(feed.items[0].likeCount)
        XCTAssertNil(feed.items[0].commentCount)
        XCTAssertFalse(feed.items[0].hasInteractionMetrics)
    }

    func testArticleCardZeroCountsAreRenderedAsZero() throws {
        let payload = explorePage(channelCode: "recommend", components: [
            exploreFeedComponent("f1", items: [
                exploreArticleItem("a1", likeCount: 0, commentCount: 0)
            ])
        ])
        let page = try mapExplorePage(payload)
        guard case let .articleFeed(feed) = page.components[0].content else {
            return XCTFail("expected feed")
        }
        // 0 是 CMS 明确给出的读数，与「缺失」不同
        XCTAssertEqual(feed.items[0].likeCount, 0)
        XCTAssertEqual(feed.items[0].commentCount, 0)
        XCTAssertTrue(feed.items[0].hasInteractionMetrics)
    }

    // MARK: - 卡片样式

    func testCardGridStylesAndColumnFallbacks() throws {
        func grid(style: String?, columns: Int?) throws -> ExploreCardGridStyle {
            let payload = explorePage(channelCode: "recommend",
                                      components: [exploreCardComponent("t1",
                                                                        style: style,
                                                                        columns: columns,
                                                                        items: [])])
            let page = try mapExplorePage(payload)
            guard case let .cardGrid(grid) = page.components[0].content else {
                throw ExploreFailure.invalidResponse
            }
            return grid.style
        }

        XCTAssertEqual(try grid(style: nil, columns: nil), .adaptiveGrid(columns: 4))
        XCTAssertEqual(try grid(style: "ADAPTIVE_GRID", columns: 2), .adaptiveGrid(columns: 2))
        XCTAssertEqual(try grid(style: "ADAPTIVE_GRID", columns: 3), .adaptiveGrid(columns: 3))
        XCTAssertEqual(try grid(style: "ADAPTIVE_GRID", columns: 4), .adaptiveGrid(columns: 4))
        XCTAssertEqual(try grid(style: "ADAPTIVE_GRID", columns: 5), .adaptiveGrid(columns: 4))
        XCTAssertEqual(try grid(style: "CAROUSEL", columns: nil), .carousel)
        XCTAssertEqual(try grid(style: "HORIZONTAL_SCROLL", columns: 2), .horizontalScroll)
        XCTAssertEqual(try grid(style: "IMAGE_TEXT_LIST", columns: 3), .imageTextList)
        XCTAssertEqual(try grid(style: "FUTURE_STYLE", columns: 3), .adaptiveGrid(columns: 4))
    }

    func testUnknownItemTypesAreSkippedInsideKnownComponents() throws {
        let unknownItem: [String: Any] = [
            "schemaVersion": 1,
            "itemType": "FUTURE_ITEM",
            "itemId": "x"
        ]
        let payload = explorePage(channelCode: "recommend", components: [
            exploreCardComponent("b1", style: "CAROUSEL", items: [unknownItem, exploreCardItem("b1")]),
            exploreFeedComponent("f1", items: [unknownItem, exploreArticleItem("a1")])
        ])
        let page = try mapExplorePage(payload)
        for component in page.components {
            switch component.content {
            case let .cardGrid(grid):
                XCTAssertEqual(grid.items.map(\.id), ["b1"])
            case let .articleFeed(feed):
                XCTAssertEqual(feed.items.map(\.id), ["a1"])
            case .communityFeed:
                XCTFail("unexpected community feed")
            case .communityGroup:
                XCTFail("unexpected community group")
            case .activityFeed:
                XCTFail("unexpected activity feed")
            case .unknown:
                XCTFail("unexpected unknown")
            }
        }
    }

    // MARK: - 图片布局

    func testResolveImageLayoutUsesDeclaredOnlyWhenCompatible() {
        XCTAssertEqual(ExploreViewStateMapper.resolveImageLayout(declared: "SINGLE", count: 1), .single)
        XCTAssertEqual(ExploreViewStateMapper.resolveImageLayout(declared: "TWO_COLUMNS", count: 2), .twoColumns)
        XCTAssertEqual(ExploreViewStateMapper.resolveImageLayout(declared: "ONE_LARGE_TWO_SMALL", count: 3), .oneLargeTwoSmall)
        XCTAssertEqual(ExploreViewStateMapper.resolveImageLayout(declared: "TWO_BY_TWO", count: 4), .twoByTwo)
        XCTAssertEqual(ExploreViewStateMapper.resolveImageLayout(declared: "THREE_COLUMNS", count: 6), .threeColumns)
        XCTAssertEqual(ExploreViewStateMapper.resolveImageLayout(declared: "NINE_GRID_WITH_COUNT", count: 12), .nineGridWithCount)
        XCTAssertEqual(ExploreViewStateMapper.resolveImageLayout(declared: "NINE_GRID_WITH_COUNT", count: 9), .nineGridWithCount)
        XCTAssertEqual(ExploreViewStateMapper.resolveImageLayout(declared: "SINGLE", count: 4), .twoByTwo)
        XCTAssertEqual(ExploreViewStateMapper.resolveImageLayout(declared: "FUTURE", count: 4), .twoByTwo)
        XCTAssertNil(ExploreViewStateMapper.resolveImageLayout(declared: "SINGLE", count: 0))
    }

    func testResolveImageLayoutCoversAllCounts() {
        let expected: [Int: ExploreImageLayout] = [
            1: .single,
            2: .twoColumns,
            3: .oneLargeTwoSmall,
            4: .twoByTwo,
            5: .threeColumns,
            6: .threeColumns,
            7: .threeColumns,
            8: .threeColumns,
            9: .threeColumns,
            10: .nineGridWithCount,
            12: .nineGridWithCount
        ]
        for (count, layout) in expected {
            XCTAssertEqual(ExploreViewStateMapper.resolveImageLayout(declared: nil, count: count), layout, "count=\(count)")
        }
    }

    func testInvalidImageURLAndDimensionsBecomeUnavailable() throws {
        let payload = explorePage(channelCode: "recommend", components: [
            exploreFeedComponent("f1", items: [
                exploreArticleItem("a1",
                                   images: [exploreImage("not a url", width: 0, height: -1)],
                                   imageCount: 1)
            ])
        ])
        let page = try mapExplorePage(payload)
        guard case let .articleFeed(feed) = page.components[0].content else {
            return XCTFail("expected feed")
        }
        let image = try XCTUnwrap(feed.items[0].images.first)
        XCTAssertNil(image.url)
        XCTAssertNil(image.width)
        XCTAssertNil(image.height)
        XCTAssertFalse(image.isAvailable)
        XCTAssertEqual(feed.items[0].imageLayout, .single)
    }

    func testOverNineImagesKeepCountAndNineGridLayout() throws {
        let images = (1...12).map { exploreImage("https://example.com/\($0).png") }
        let payload = explorePage(channelCode: "recommend", components: [
            exploreFeedComponent("f1", items: [
                exploreArticleItem("a1", images: images, imageCount: 12)
            ])
        ])
        let page = try mapExplorePage(payload)
        guard case let .articleFeed(feed) = page.components[0].content else {
            return XCTFail("expected feed")
        }
        XCTAssertEqual(feed.items[0].imageCount, 12)
        XCTAssertEqual(feed.items[0].imageLayout, .nineGridWithCount)
        XCTAssertEqual(feed.items[0].images.count, 12)
    }

    func testZeroImagesOmitLayoutAndOptionalFieldsAreNil() throws {
        let payload = explorePage(channelCode: "recommend", components: [
            exploreFeedComponent("f1", items: [
                exploreArticleItem("a1",
                                   title: " ",
                                   summary: nil,
                                   images: [],
                                   imageCount: 0,
                                   authorName: nil,
                                   displayAt: nil)
            ])
        ])
        let page = try mapExplorePage(payload)
        guard case let .articleFeed(feed) = page.components[0].content else {
            return XCTFail("expected feed")
        }
        XCTAssertNil(feed.items[0].title)
        XCTAssertNil(feed.items[0].summary)
        XCTAssertNil(feed.items[0].authorName)
        XCTAssertNil(feed.items[0].displayAt)
        XCTAssertNil(feed.items[0].imageLayout)
    }

    // MARK: - 详情

    func testArticleDetailOfficialAndUGCMapping() throws {
        let officialDTO = try decodeExplore(ExploreArticleDetailDTO.self,
                                            exploreArticleDetail(articleId: "a1",
                                                                 revisionId: "r1",
                                                                 sourceType: "OFFICIAL",
                                                                 body: "<p>hello</p>"))
        let official = try XCTUnwrap(try? ExploreViewStateMapper.mapArticleDetail(officialDTO,
                                                                                 expectedArticleId: "a1",
                                                                                 expectedRevisionId: "r1").get())
        XCTAssertEqual(official.body, .officialHTML("<p>hello</p>"))

        let ugcDTO = try decodeExplore(ExploreArticleDetailDTO.self,
                                       exploreArticleDetail(articleId: "a2",
                                                            revisionId: "r2",
                                                            sourceType: "UGC_REFERENCE",
                                                            body: nil,
                                                            nativeRouteCode: "community.article"))
        let ugc = try XCTUnwrap(try? ExploreViewStateMapper.mapArticleDetail(ugcDTO,
                                                                            expectedArticleId: "a2",
                                                                            expectedRevisionId: "r2").get())
        XCTAssertEqual(ugc.body, .ugcReference(sourceContentId: nil, nativeRouteCode: "community.article"))

        let unknownDTO = try decodeExplore(ExploreArticleDetailDTO.self,
                                           exploreArticleDetail(articleId: "a3",
                                                                revisionId: "r3",
                                                                sourceType: "FUTURE"))
        if case let .failure(failure) = ExploreViewStateMapper.mapArticleDetail(unknownDTO,
                                                                                expectedArticleId: "a3",
                                                                                expectedRevisionId: "r3") {
            XCTAssertEqual(failure, .contentUnavailable)
        } else {
            XCTFail("unknown sourceType must not be guessed")
        }
    }

    func testArticleDetailOfficialWithoutBodyIsUnavailable() throws {
        let dto = try decodeExplore(ExploreArticleDetailDTO.self,
                                    exploreArticleDetail(articleId: "a1",
                                                         revisionId: "r1",
                                                         body: " "))
        if case let .failure(failure) = ExploreViewStateMapper.mapArticleDetail(dto,
                                                                                expectedArticleId: "a1",
                                                                                expectedRevisionId: "r1") {
            XCTAssertEqual(failure, .contentUnavailable)
        } else {
            XCTFail("empty body must be unavailable")
        }
    }

    func testCardDetailHasMoreRequiresCursorAndIdsMatch() throws {
        let dto = try decodeExplore(ExploreCardDetailDTO.self,
                                    exploreCardDetail(items: [exploreArticleItem("a1")],
                                                      hasMore: true,
                                                      nextCursor: nil))
        let card = try XCTUnwrap(try? ExploreViewStateMapper.mapCardDetail(dto,
                                                                           expectedCardId: "c1",
                                                                           expectedRevisionId: "rev-c1").get())
        XCTAssertFalse(card.hasMore, "hasMore 无游标时必须停止")
        XCTAssertNil(card.nextCursor)

        if case let .failure(failure) = ExploreViewStateMapper.mapCardDetail(dto,
                                                                            expectedCardId: "other",
                                                                            expectedRevisionId: "rev-c1") {
            XCTAssertEqual(failure, .invalidResponse)
        } else {
            XCTFail("card id mismatch must fail")
        }
    }

    // MARK: - 卡片详情图集（TC-013-1 / TC-013-2 / TC-013-3）

    func testCardDetailMapsOrderAndAllLayouts() throws {
        let cases: [(declared: String, count: Int, layout: ExploreImageLayout)] = [
            ("SINGLE", 1, .single),
            ("TWO_COLUMNS", 2, .twoColumns),
            ("ONE_LARGE_TWO_SMALL", 3, .oneLargeTwoSmall),
            ("TWO_BY_TWO", 4, .twoByTwo),
            ("THREE_COLUMNS", 6, .threeColumns),
            ("NINE_GRID_WITH_COUNT", 12, .nineGridWithCount)
        ]
        for item in cases {
            let images = (1...item.count).map { exploreImage("https://example.com/\($0).png") }
            let card = try mapCard(exploreCardDetail(cover: exploreImage("https://example.com/card.png"),
                                                        images: images,
                                                        imageCount: item.count,
                                                        imageLayout: item.declared,
                                                        items: [exploreArticleItem("a1")]))
            XCTAssertEqual(card.images.map(\.url?.lastPathComponent),
                           (1...item.count).map { "\($0).png" },
                           "order must follow server: \(item.declared)")
            XCTAssertEqual(card.imageCount, item.count)
            XCTAssertEqual(card.imageLayout, item.layout, item.declared)
            XCTAssertEqual(card.items.map(\.id), ["a1"], "图集不得影响文章列表")
        }
    }

    func testCardDetailExplicitEmptyImagesNeverFallsBackToCover() throws {
        let card = try mapCard(exploreCardDetail(cover: exploreImage("https://example.com/card.png"),
                                                    images: [],
                                                    imageCount: 0,
                                                    imageLayout: "SINGLE",
                                                    items: [exploreArticleItem("a1")]))
        XCTAssertEqual(card.cover?.url?.absoluteString, "https://example.com/card.png",
                       "cover 保留为兼容元数据")
        XCTAssertTrue(card.images.isEmpty, "显式空数组不得回退 cover")
        XCTAssertEqual(card.imageCount, 0)
        XCTAssertNil(card.imageLayout)
        XCTAssertEqual(card.name, "卡片")
        XCTAssertEqual(card.summary, "概要")
        XCTAssertEqual(card.items.map(\.id), ["a1"])
    }

    func testCardDetailMissingImagesUsesUsableCoverOnly() throws {
        let card = try mapCard(exploreCardDetail(cover: exploreImage("https://example.com/card.png"),
                                                    items: [exploreArticleItem("a1")]))
        XCTAssertEqual(card.images.map(\.url?.absoluteString),
                       ["https://example.com/card.png"])
        XCTAssertEqual(card.imageCount, 1)
        XCTAssertEqual(card.imageLayout, .single)
    }

    func testCardDetailMissingImagesWithUnusableCoverHasNoMedia() throws {
        let card = try mapCard(exploreCardDetail(cover: exploreImage("not a url"), items: []))
        XCTAssertTrue(card.images.isEmpty)
        XCTAssertEqual(card.imageCount, 0)
        XCTAssertNil(card.imageLayout)
    }

    func testCardDetailOnlyUsesRemainingImagesWhenFirstIsHidden() throws {
        let card = try mapCard(exploreCardDetail(cover: exploreImage("https://example.com/card.png"),
                                                    images: [exploreImage("https://example.com/2.png"),
                                                             exploreImage("https://example.com/3.png")],
                                                    imageCount: 2,
                                                    imageLayout: "TWO_COLUMNS",
                                                    items: []))
        XCTAssertEqual(card.images.map(\.url?.lastPathComponent), ["2.png", "3.png"])
        XCTAssertFalse(card.images.contains { $0.url?.lastPathComponent == "card.png" })
        XCTAssertEqual(card.imageCount, 2)
        XCTAssertEqual(card.imageLayout, .twoColumns)
    }

    func testCardDetailInvalidImagesAndUnknownLayoutFallBackSafely() throws {
        let card = try mapCard(exploreCardDetail(images: [exploreImage("not a url", width: 0, height: -1),
                                                             exploreImage("https://example.com/2.png"),
                                                             exploreImage("https://example.com/3.png")],
                                                    imageCount: 3,
                                                    imageLayout: "FUTURE_LAYOUT",
                                                    items: [exploreArticleItem("a1")]))
        XCTAssertEqual(card.images.count, 3)
        XCTAssertFalse(card.images[0].isAvailable)
        XCTAssertNil(card.images[0].width)
        XCTAssertNil(card.images[0].height)
        XCTAssertEqual(card.imageLayout, .oneLargeTwoSmall, "未知布局按数量回退")
        XCTAssertEqual(card.items.map(\.id), ["a1"], "媒体失败不得丢文章列表")
        XCTAssertEqual(card.summary, "概要")
    }

    func testCardDetailDeclaredCountAloneDoesNotCreateMedia() throws {
        let card = try mapCard(exploreCardDetail(cover: exploreImage("https://example.com/card.png"),
                                                    images: [],
                                                    imageCount: 5,
                                                    imageLayout: "THREE_COLUMNS",
                                                    items: []))
        XCTAssertTrue(card.images.isEmpty, "不得凭 imageCount 构造图片")
        XCTAssertNil(card.imageLayout)
        XCTAssertEqual(card.imageCount, 5)
    }

    func testCardGalleryImagesFilterInvalidURLs() throws {
        let card = try mapCard(exploreCardDetail(images: [exploreImage("not a url"),
                                                             exploreImage("https://example.com/2.png")],
                                                    imageCount: 2,
                                                    imageLayout: "TWO_COLUMNS",
                                                    items: []))
        XCTAssertEqual(card.images.count, 2, "映射层保留原数组，布局判定不变")
        XCTAssertEqual(card.galleryImages.map(\.url?.absoluteString), ["https://example.com/2.png"],
                       "轮播只使用可用图，不展示占位空图")
    }

    func testCardDetailIncompatibleDeclaredLayoutFallsBackByCount() throws {
        let card = try mapCard(exploreCardDetail(images: [exploreImage("https://example.com/1.png"),
                                                             exploreImage("https://example.com/2.png")],
                                                    imageCount: 2,
                                                    imageLayout: "THREE_COLUMNS",
                                                    items: []))
        XCTAssertEqual(card.imageLayout, .twoColumns)
    }

    // MARK: - 卡片详情文章行（CR-013 追加）

    func testCardArticleRowThumbnailUsesFirstAvailableImageOnly() {
        let firstInvalid = ExploreCardArticleRowModel(item: makeRowCard(images: [rowImage(nil),
                                                                                 rowImage("https://example.com/2.png")]))
        XCTAssertNil(firstInvalid.thumbnail, "首图不可用时不拿后续图顶替")
        XCTAssertFalse(firstInvalid.showsThumbnail)

        let valid = ExploreCardArticleRowModel(item: makeRowCard(images: [rowImage("https://example.com/1.png"),
                                                                           rowImage("https://example.com/2.png")]))
        XCTAssertEqual(valid.thumbnail?.url?.absoluteString, "https://example.com/1.png")
        XCTAssertTrue(valid.showsThumbnail)
    }

    func testCardArticleRowWithoutImagesLeavesTextFullWidth() {
        let row = ExploreCardArticleRowModel(item: makeRowCard(images: []))
        XCTAssertNil(row.thumbnail)
        XCTAssertFalse(row.showsThumbnail)
    }

    func testCardArticleRowTreatsBlankTextAsMissing() {
        let row = ExploreCardArticleRowModel(item: makeRowCard(title: "  ",
                                                                summary: "\n",
                                                                authorName: "  ",
                                                                avatar: nil))
        XCTAssertNil(row.title)
        XCTAssertNil(row.summary)
        XCTAssertNil(row.authorName)
        XCTAssertFalse(row.showsAuthorRow)
    }

    func testCardArticleRowAuthorRowAppearsForNameOrAvatar() {
        let nameOnly = ExploreCardArticleRowModel(item: makeRowCard(authorName: "hwyz_leo"))
        XCTAssertTrue(nameOnly.showsAuthorRow)
        XCTAssertNil(nameOnly.authorAvatarURL)

        let avatarOnly = ExploreCardArticleRowModel(item: makeRowCard(authorName: nil,
                                                                       avatar: URL(string: "https://example.com/avatar.png")))
        XCTAssertTrue(avatarOnly.showsAuthorRow)
        XCTAssertNil(avatarOnly.authorName)

        let none = ExploreCardArticleRowModel(item: makeRowCard(authorName: nil, avatar: nil))
        XCTAssertFalse(none.showsAuthorRow)
    }

    private func makeRowCard(title: String? = "标题",
                             summary: String? = "摘要",
                             authorName: String? = nil,
                             avatar: URL? = nil,
                             images: [ExploreImageViewState] = []) -> ExploreArticleCardViewState {
        return ExploreArticleCardViewState(id: "a1",
                                           sortNo: 0,
                                           title: title,
                                           summary: summary,
                                           authorName: authorName,
                                           authorAvatarURL: avatar,
                                           authorBadge: nil,
                                           displayAt: Date(timeIntervalSince1970: 0),
                                           images: images,
                                           imageCount: images.count,
                                           imageLayout: images.isEmpty ? nil : .single,
                                           likeCount: nil,
                                           commentCount: nil,
                                           target: .invalid)
    }

    private func rowImage(_ url: String?) -> ExploreImageViewState {
        return ExploreImageViewState(url: url.flatMap { URL(string: $0) },
                                     width: 640,
                                     height: 480,
                                     mime: nil,
                                     size: nil)
    }

    private func mapCard(_ payload: [String: Any]) throws -> ExploreCardDetailViewState {
        let dto = try decodeExplore(ExploreCardDetailDTO.self, payload)
        return try ExploreViewStateMapper.mapCardDetail(dto,
                                                         expectedCardId: "c1",
                                                         expectedRevisionId: "rev-c1").get()
    }

    func testFeedPageRejectsReleaseAndComponentMismatch() throws {
        let dto = try decodeExplore(ExploreFeedPageDTO.self,
                                    exploreFeedPage(releaseId: "release-2",
                                                    componentId: "feed-1",
                                                    items: []))
        if case let .failure(failure) = ExploreViewStateMapper.mapFeedPage(dto,
                                                                           expectedReleaseId: "release-1",
                                                                           expectedComponentId: "feed-1") {
            XCTAssertEqual(failure, .releaseChanged)
        } else {
            XCTFail("release mismatch must fail")
        }

        let dto2 = try decodeExplore(ExploreFeedPageDTO.self,
                                     exploreFeedPage(releaseId: "release-1",
                                                     componentId: "feed-2",
                                                     items: []))
        if case let .failure(failure) = ExploreViewStateMapper.mapFeedPage(dto2,
                                                                           expectedReleaseId: "release-1",
                                                                           expectedComponentId: "feed-1") {
            XCTAssertEqual(failure, .invalidArgument)
        } else {
            XCTFail("component mismatch must fail")
        }
    }
}
