//
//  CommunityTopicDecodingTests.swift
//  iovTests
//
//  Created by CR IOS-APP-DSN-CR-040 on 2026/12/23.
//

import XCTest
@testable import iov

/// §48.2 / §48.7：话题 DTO 解码、容错与映射（字段缺失不补 0、非法 icon 丢弃、置顶布尔容错）。
final class CommunityTopicDecodingTests: XCTestCase {

    func testTopicPageDecodesFullPayload() throws {
        let json = """
        {
          "items": [
            {"topicId":"t-1","name":"汽车","description":"聊聊车","icon":"https://cdn.example.com/i.png",
             "postCount":12,"top":true,"status":"NORMAL","createdAt":"2026-12-23T06:25:40.506Z"},
            {"topicId":"t-2","name":"自驾","postCount":0,"top":false,"status":"NORMAL"}
          ],
          "total": 2,
          "page": 0,
          "size": 20
        }
        """.data(using: .utf8)!

        let dto = try JSONDecoder().decode(CommPageDTO<CommTopicDTO>.self, from: json)
        XCTAssertEqual(dto.total, 2)
        XCTAssertEqual(dto.page, 0)
        XCTAssertEqual(dto.size, 20)
        XCTAssertEqual(dto.items.count, 2)

        let first = dto.items[0]
        XCTAssertEqual(first.topicId, "t-1")
        XCTAssertEqual(first.name, "汽车")
        XCTAssertEqual(first.description, "聊聊车")
        XCTAssertEqual(first.icon, "https://cdn.example.com/i.png")
        XCTAssertEqual(first.postCount, 12)
        XCTAssertTrue(first.top)
        XCTAssertEqual(first.status, "NORMAL")
        XCTAssertEqual(first.createdAt, "2026-12-23T06:25:40.506Z")
        XCTAssertTrue(first.isValid)

        // 可选字段缺失不报错、不补默认值；0 是明确读数
        let second = dto.items[1]
        XCTAssertNil(second.description)
        XCTAssertNil(second.icon)
        XCTAssertNil(second.createdAt)
        XCTAssertEqual(second.postCount, 0)
        XCTAssertFalse(second.top)
        XCTAssertTrue(second.isValid)
    }

    func testTopicDecodesTolerantNumbersAndBooleans() throws {
        let json = """
        {"topicId":"  t-1  ","name":"  汽车  ","postCount":"42","top":"true","createdAt":1766471140506}
        """.data(using: .utf8)!
        let dto = try JSONDecoder().decode(CommTopicDTO.self, from: json)

        XCTAssertEqual(dto.topicId, "t-1")
        XCTAssertEqual(dto.name, "汽车")
        XCTAssertEqual(dto.postCount, 42)
        XCTAssertTrue(dto.top)
        XCTAssertEqual(dto.createdAt, "1766471140506")
        XCTAssertTrue(dto.isValid)
    }

    func testTopicTopAcceptsIntAndStringFalse() throws {
        let one = try JSONDecoder().decode(CommTopicDTO.self,
                                           from: "{\"topicId\":\"t\",\"name\":\"n\",\"top\":1}".data(using: .utf8)!)
        XCTAssertTrue(one.top)

        let zero = try JSONDecoder().decode(CommTopicDTO.self,
                                            from: "{\"topicId\":\"t\",\"name\":\"n\",\"top\":\"0\"}".data(using: .utf8)!)
        XCTAssertFalse(zero.top)

        // 非法值不崩溃，按 false（非置顶）
        let invalid = try JSONDecoder().decode(CommTopicDTO.self,
                                               from: "{\"topicId\":\"t\",\"name\":\"n\",\"top\":\"yes\"}".data(using: .utf8)!)
        XCTAssertFalse(invalid.top)
    }

    func testTopicMissingIdentityIsInvalid() throws {
        let missingTopicId = try JSONDecoder().decode(CommTopicDTO.self,
                                                      from: "{\"name\":\"汽车\"}".data(using: .utf8)!)
        XCTAssertFalse(missingTopicId.isValid)

        let blankName = try JSONDecoder().decode(CommTopicDTO.self,
                                                 from: "{\"topicId\":\"t-1\",\"name\":\"   \"}".data(using: .utf8)!)
        XCTAssertNil(blankName.name)
        XCTAssertFalse(blankName.isValid)
    }

    // MARK: - 映射

    func testMapperDropsInvalidIconAndKeepsZeroPostCount() {
        let dto = CommTopicDTO(topicId: "t-1", name: "汽车", description: "  ",
                               icon: "ftp://cdn/i.png", postCount: 0, top: true,
                               status: "NORMAL", createdAt: "2026-12-23T06:25:40.506Z")
        let state = CommunityViewStateMapper.mapTopic(dto)
        XCTAssertEqual(state?.topicId, "t-1")
        XCTAssertNil(state?.iconURL, "非 http(s) icon 丢弃")
        XCTAssertNil(state?.description, "空白描述归一 nil")
        XCTAssertEqual(state?.postCount, 0, "0 是明确读数，照常保留")
        XCTAssertTrue(state?.top ?? false)
        XCTAssertNotNil(state?.createdAt)
    }

    func testMapperNegativePostCountBecomesNil() {
        let dto = CommTopicDTO(topicId: "t-1", name: "汽车", postCount: -5, top: false)
        let state = CommunityViewStateMapper.mapTopic(dto)
        XCTAssertNil(state?.postCount, "负值按缺失处理，不展示负数")
    }

    func testMapperFiltersInvalidTopicsAndComputesHasMore() {
        let page = CommPageDTO<CommTopicDTO>(items: [
            CommTopicDTO(topicId: "t-1", name: "汽车", postCount: 1),
            CommTopicDTO(topicId: "", name: "缺 ID"),
            CommTopicDTO(topicId: "t-3", name: "  "),
            CommTopicDTO(topicId: "t-4", name: "自驾", postCount: 2)
        ], total: 45, page: 0, size: 20)
        let mapped = CommunityViewStateMapper.mapTopicPage(page)
        XCTAssertEqual(mapped.items.map { $0.topicId }, ["t-1", "t-4"], "缺 topicId / name 的条目丢弃")
        XCTAssertEqual(mapped.total, 45)
        XCTAssertEqual(mapped.page, 0)
        XCTAssertEqual(mapped.size, 20)
        XCTAssertTrue(mapped.hasMore, "(0+1)*20 < 45")
    }

    func testMapperHasMoreFalseOnLastPageAndOverflowSafe() {
        let last = CommPageDTO<CommTopicDTO>(items: [], total: 45, page: 2, size: 20)
        XCTAssertFalse(CommunityViewStateMapper.mapTopicPage(last).hasMore)

        let overflow = CommPageDTO<CommTopicDTO>(items: [], total: Int64.max, page: Int.max, size: 20)
        XCTAssertFalse(CommunityViewStateMapper.mapTopicPage(overflow).hasMore, "page + 1 / 乘法溢出不得崩溃")
    }

    func testMapperKeepsServerOrderTopFirst() {
        let page = CommPageDTO<CommTopicDTO>(items: [
            CommTopicDTO(topicId: "t-1", name: "置顶话题", top: true),
            CommTopicDTO(topicId: "t-2", name: "普通话题", top: false)
        ], total: 2, page: 0, size: 20)
        let mapped = CommunityViewStateMapper.mapTopicPage(page)
        XCTAssertEqual(mapped.items.map { $0.name }, ["置顶话题", "普通话题"], "保持服务端顺序（置顶优先）")
        XCTAssertTrue(mapped.items.first?.top ?? false)
    }
}
