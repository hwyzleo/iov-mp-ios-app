//
//  CommunityTopicPostsDecodingTests.swift
//  iovTests
//
//  Created by CR IOS-APP-DSN-CR-041 on 2026/12/24.
//

import XCTest
@testable import iov

/// §49.2 / §49.7：`topicRefs` DTO 解码容错（可空 / 元素级容错 / topicId 空串保留 / name null）
/// 与三类入口（帖子详情、探索页社区流、聚合搜索）的映射。
final class CommunityTopicPostsDecodingTests: XCTestCase {

    func testPostDecodesTopicRefsAndKeepsEmptyTopicIdAndNilName() throws {
        let json = """
        {
          "postId": "p-1",
          "content": "正文 #汽车#",
          "topics": ["汽车", "未绑定"],
          "topicRefs": [
            {"topicId": "t-1", "name": "汽车"},
            {"topicId": "", "name": null},
            {"name": "   "}
          ]
        }
        """.data(using: .utf8)!

        let dto = try JSONDecoder().decode(CommPostDTO.self, from: json)
        XCTAssertEqual(dto.topics, ["汽车", "未绑定"])
        XCTAssertEqual(dto.topicRefs.count, 3)
        XCTAssertEqual(dto.topicRefs[0], CommTopicRefDTO(topicId: "t-1", name: "汽车"))
        XCTAssertEqual(dto.topicRefs[1].topicId, "", "空串 topicId 保留，不丢弃条目")
        XCTAssertNil(dto.topicRefs[1].name)
        XCTAssertEqual(dto.topicRefs[2].topicId, "", "缺 topicId 归一为空串")
        XCTAssertNil(dto.topicRefs[2].name, "纯空白 name 归一为 nil")

        let state = try XCTUnwrap(CommunityViewStateMapper.mapPost(dto))
        XCTAssertEqual(state.topics, ["汽车", "未绑定"], "既有 topics 保持")
        XCTAssertEqual(state.topicRefs.map(\.topicId), ["t-1", "", ""])
        XCTAssertEqual(state.clickableTopicId(at: 0), "t-1")
        XCTAssertNil(state.clickableTopicId(at: 1), "空 topicId 不可点击")
        XCTAssertNil(state.clickableTopicId(at: 2))
        XCTAssertNil(state.clickableTopicId(at: 3), "越界不崩溃、不伪造")
        XCTAssertNil(state.clickableTopicId(at: -1))
    }

    func testPostMissingTopicRefsDecodesAsEmpty() throws {
        let json = """
        {"postId":"p-1","topics":["汽车"]}
        """.data(using: .utf8)!
        let dto = try JSONDecoder().decode(CommPostDTO.self, from: json)
        XCTAssertTrue(dto.topicRefs.isEmpty)
        let state = try XCTUnwrap(CommunityViewStateMapper.mapPost(dto))
        XCTAssertTrue(state.topicRefs.isEmpty)
        XCTAssertNil(state.clickableTopicId(at: 0), "topicRefs 缺失时 chip 仅展示、不可点击")
    }

    func testPostTopicRefsDropsNonObjectElements() throws {
        let json = """
        {
          "postId": "p-1",
          "topicRefs": [
            {"topicId": "t-1", "name": "汽车"},
            null,
            123,
            "bad",
            ["nested"],
            {"topicId": 456, "name": "数字 topicId"},
            {"topicId": "t-2"}
          ]
        }
        """.data(using: .utf8)!

        let dto = try JSONDecoder().decode(CommPostDTO.self, from: json)
        XCTAssertEqual(dto.topicRefs.count, 3, "非对象元素丢弃，对象条目保留")
        XCTAssertEqual(dto.topicRefs[0].topicId, "t-1")
        XCTAssertEqual(dto.topicRefs[1].topicId, "", "非字符串 topicId 容错为空串（保留位置）")
        XCTAssertEqual(dto.topicRefs[1].name, "数字 topicId")
        XCTAssertEqual(dto.topicRefs[2].topicId, "t-2")
        XCTAssertNil(dto.topicRefs[2].name)
    }

    func testPostTopicRefsNonArrayDecodesAsEmpty() throws {
        let json = """
        {"postId":"p-1","topicRefs":{"topicId":"t-1","name":"汽车"}}
        """.data(using: .utf8)!
        let dto = try JSONDecoder().decode(CommPostDTO.self, from: json)
        XCTAssertTrue(dto.topicRefs.isEmpty, "非数组按缺失处理，不崩溃")
    }

    func testExploreItemDecodesTopicRefsTolerantlyAndMapperMaps() throws {
        let json = """
        {
          "itemType": "POST",
          "postId": "p-1",
          "content": "社区流帖子",
          "topics": ["汽车"],
          "topicRefs": [
            {"topicId": "t-1", "name": "汽车"},
            null,
            {"topicId": "", "name": "退化"}
          ]
        }
        """.data(using: .utf8)!

        let dto = try JSONDecoder().decode(ExploreItemDTO.self, from: json)
        XCTAssertEqual(dto.topicRefs.map(\.topicId), ["t-1", ""])

        let state = try XCTUnwrap(ExploreViewStateMapper.mapPostItem(dto))
        XCTAssertEqual(state.topics, ["汽车"])
        XCTAssertEqual(state.topicRefs.map(\.topicId), ["t-1", ""])
        XCTAssertEqual(state.clickableTopicId(at: 0), "t-1")
        XCTAssertNil(state.clickableTopicId(at: 1))
    }

    func testExploreItemMissingTopicRefsMapsToEmpty() throws {
        let json = """
        {"itemType":"POST","postId":"p-1","topics":["汽车"]}
        """.data(using: .utf8)!
        let dto = try JSONDecoder().decode(ExploreItemDTO.self, from: json)
        XCTAssertTrue(dto.topicRefs.isEmpty)
        let state = try XCTUnwrap(ExploreViewStateMapper.mapPostItem(dto))
        XCTAssertTrue(state.topicRefs.isEmpty)
    }

    func testExploreSearchPostDecodesTopicRefsTolerantlyAndMapperMaps() throws {
        let json = """
        {
          "postId": "p-1",
          "content": "搜索结果帖子",
          "topics": ["汽车"],
          "topicRefs": [
            {"topicId": "t-1", "name": "汽车"},
            null,
            "bad"
          ]
        }
        """.data(using: .utf8)!

        let dto = try JSONDecoder().decode(ExploreSearchPostDTO.self, from: json)
        XCTAssertEqual(dto.topicRefs.map(\.topicId), ["t-1"])

        let state = try XCTUnwrap(ExploreSearchMapper.mapPostItem(dto))
        XCTAssertEqual(state.topics, ["汽车"])
        XCTAssertEqual(state.topicRefs.map(\.topicId), ["t-1"])
        XCTAssertEqual(state.clickableTopicId(at: 0), "t-1")
    }

    func testClickableTopicIdTrimsWhitespace() throws {
        let dto = try JSONDecoder().decode(CommPostDTO.self, from: """
        {"postId":"p-1","topics":["汽车"],"topicRefs":[{"topicId":"  t-1  ","name":"汽车"}]}
        """.data(using: .utf8)!)
        let state = try XCTUnwrap(CommunityViewStateMapper.mapPost(dto))
        XCTAssertEqual(state.topicRefs.first?.topicId, "t-1")
        XCTAssertEqual(state.clickableTopicId(at: 0), "t-1")
    }
}
