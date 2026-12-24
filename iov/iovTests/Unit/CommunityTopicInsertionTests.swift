//
//  CommunityTopicInsertionTests.swift
//  iovTests
//
//  Created by CR IOS-APP-DSN-CR-040 on 2026/12/23.
//

import XCTest
@testable import iov

/// §48.5 / §48.6：`#话题名#` 解析、已添加判定、光标插入（含选区替换与超限拦截）。
final class CommunityTopicInsertionTests: XCTestCase {

    // MARK: - 解析

    func testTopicNamesParsesAndDeduplicatesInOrder() {
        let text = "今天#汽车#自驾，聊聊#自驾#，还有#汽车#，#孤#"
        XCTAssertEqual(CommunityTopicInsertion.topicNames(in: text), ["汽车", "自驾", "孤"])
    }

    func testTopicNamesIgnoresEmptyAndOverlongTokens() {
        let long = String(repeating: "长", count: 33)
        let text = "## # \(long)# #ok#"
        XCTAssertEqual(CommunityTopicInsertion.topicNames(in: text), ["ok"])
    }

    func testTopicNamesRejectsWhitespaceInside() {
        XCTAssertEqual(CommunityTopicInsertion.topicNames(in: "#a b# #tab\t# #ok#"), ["ok"])
    }

    // MARK: - 已添加判定

    func testContainsTopicMatchesExactToken() {
        XCTAssertTrue(CommunityTopicInsertion.containsTopic("汽车", in: "正文 #汽车# 结尾"))
        XCTAssertTrue(CommunityTopicInsertion.containsTopic("  汽车  ", in: "正文 #汽车#"))
        XCTAssertFalse(CommunityTopicInsertion.containsTopic("汽车", in: "正文汽车没有井号"))
        XCTAssertFalse(CommunityTopicInsertion.containsTopic("汽车", in: "#汽车之家#"))
        XCTAssertFalse(CommunityTopicInsertion.containsTopic("", in: "#汽车#"))
    }

    func testTopicTokenNormalizesAndValidates() {
        XCTAssertEqual(CommunityTopicInsertion.topicToken("  汽车  "), "#汽车#")
        XCTAssertNil(CommunityTopicInsertion.topicToken("   "))
        XCTAssertNil(CommunityTopicInsertion.topicToken("a b"))
        XCTAssertNil(CommunityTopicInsertion.topicToken("a#b"))
        XCTAssertNil(CommunityTopicInsertion.topicToken(String(repeating: "x", count: 33)))
    }

    // MARK: - 光标插入

    func testInsertAtMiddleCursor() {
        let result = CommunityTopicInsertion.insert(topicName: "汽车", into: "今天聊聊", selection: NSRange(location: 2, length: 0))
        switch result {
        case let .success(value):
            XCTAssertEqual(value.text, "今天#汽车#聊聊")
            XCTAssertEqual(value.cursor, 2 + "#汽车#".utf16.count)
        case let .failure(failure):
            XCTFail("不应失败：\(failure)")
        }
    }

    func testInsertAtStartAndEnd() {
        let start = CommunityTopicInsertion.insert(topicName: "汽车", into: "正文", selection: NSRange(location: 0, length: 0))
        if case let .success(value) = start {
            XCTAssertEqual(value.text, "#汽车#正文")
            XCTAssertEqual(value.cursor, "#汽车#".utf16.count)
        } else { XCTFail("插入起点失败") }

        let end = CommunityTopicInsertion.insert(topicName: "汽车", into: "正文", selection: NSRange(location: 2, length: 0))
        if case let .success(value) = end {
            XCTAssertEqual(value.text, "正文#汽车#")
            XCTAssertEqual(value.cursor, "正文#汽车#".utf16.count)
        } else { XCTFail("插入末尾失败") }
    }

    func testInsertReplacesSelectedRange() {
        let result = CommunityTopicInsertion.insert(topicName: "汽车", into: "今天聊聊车", selection: NSRange(location: 2, length: 2))
        if case let .success(value) = result {
            XCTAssertEqual(value.text, "今天#汽车#车", "有选区时替换选区")
            XCTAssertEqual(value.cursor, 2 + "#汽车#".utf16.count)
        } else { XCTFail("替换选区失败") }
    }

    func testInsertOutOfRangeCursorFallsBackToEnd() {
        let overflow = CommunityTopicInsertion.insert(topicName: "汽车", into: "正文", selection: NSRange(location: 99, length: 0))
        if case let .success(value) = overflow {
            XCTAssertEqual(value.text, "正文#汽车#")
        } else { XCTFail("越界光标应兜底追加") }

        let notFound = CommunityTopicInsertion.insert(topicName: "汽车", into: "正文", selection: NSRange(location: NSNotFound, length: 0))
        if case let .success(value) = notFound {
            XCTAssertEqual(value.text, "正文#汽车#")
        } else { XCTFail("NSNotFound 应兜底追加") }
    }

    func testInsertUsesUTF16OffsetsForEmoji() {
        let result = CommunityTopicInsertion.insert(topicName: "汽车", into: "😀好", selection: NSRange(location: 2, length: 0))
        if case let .success(value) = result {
            XCTAssertEqual(value.text, "😀#汽车#好")
            XCTAssertEqual(value.cursor, 2 + "#汽车#".utf16.count, "光标为 UTF-16 偏移")
        } else { XCTFail("emoji 场景失败") }
    }

    // MARK: - 失败拦截

    func testInsertRejectsAlreadyAddedTopic() {
        let result = CommunityTopicInsertion.insert(topicName: "汽车", into: "正文 #汽车#", selection: NSRange(location: 0, length: 0))
        XCTAssertEqual(result, .failure(.alreadyAdded))
    }

    func testInsertRejectsTooLongResult() {
        let base = String(repeating: "字", count: 497)
        let result = CommunityTopicInsertion.insert(topicName: "汽车", into: base, selection: NSRange(location: 0, length: 0))
        XCTAssertEqual(result, .failure(.tooLong), "插入后 501 字超限本地拦截")

        let exact = String(repeating: "字", count: 496)
        let ok = CommunityTopicInsertion.insert(topicName: "汽车", into: exact, selection: NSRange(location: 0, length: 0))
        if case let .success(value) = ok {
            XCTAssertEqual(value.text.count, CommunityComposeRules.maxContentLength, "恰好 500 字合法")
        } else { XCTFail("恰好 500 字应允许插入") }
    }

    func testInsertRejectsInvalidNames() {
        XCTAssertEqual(CommunityTopicInsertion.insert(topicName: "  ", into: "正文"), .failure(.invalidName))
        XCTAssertEqual(CommunityTopicInsertion.insert(topicName: "a b", into: "正文"), .failure(.invalidName))
        XCTAssertEqual(CommunityTopicInsertion.insert(topicName: "a#b", into: "正文"), .failure(.invalidName))
        XCTAssertEqual(CommunityTopicInsertion.insert(topicName: String(repeating: "x", count: 33), into: "正文"),
                       .failure(.invalidName))
    }

    func testFailureMessageKeysExist() {
        XCTAssertEqual(CommunityTopicInsertionFailure.invalidName.messageKey, "community_topic_insert_invalid_name")
        XCTAssertEqual(CommunityTopicInsertionFailure.alreadyAdded.messageKey, "community_topic_insert_already_added")
        XCTAssertEqual(CommunityTopicInsertionFailure.tooLong.messageKey, "community_topic_insert_too_long")
    }
}
