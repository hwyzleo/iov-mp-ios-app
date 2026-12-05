//
//  MessageDecodingTests.swift
//  iovTests
//
//  Created by CR IOS-APP-DSN-CR-022 on 2026/12/05.
//

import XCTest
@testable import iov

/// TC-022-1 / TC-022-3 / TC-022-4：DTO 解码、可选字段、服务端顺序与时间解析。
final class MessageDecodingTests: XCTestCase {

    private let decoder = JSONDecoder()

    // MARK: - 分类

    func testCategoryDecodingKeepsServerOrderAndUnread() throws {
        let payload = [
            messageCategoryJSON("VEHICLE", "车辆通知", sort: 10, unreadCount: 3),
            messageCategoryJSON("SYSTEM", "系统通知", sort: 20, unreadCount: 0),
            messageCategoryJSON("ANNOUNCEMENT", "服务公告", sort: 30, unreadCount: 7)
        ]
        let categories = try decoder.decode([MessageCategoryItem].self, from: messageJSON(payload))

        XCTAssertEqual(categories.map(\.code), ["VEHICLE", "SYSTEM", "ANNOUNCEMENT"])
        XCTAssertEqual(categories.map(\.sort), [10, 20, 30])
        XCTAssertEqual(categories.map(\.unreadCount), [3, 0, 7])
        XCTAssertEqual(categories.map(\.name), ["车辆通知", "系统通知", "服务公告"])
    }

    func testCategoryWithoutCodeIsInvalid() throws {
        let payload = [messageCategoryJSON("", "脏数据", sort: 10, unreadCount: 9)]
        let categories = try decoder.decode([MessageCategoryItem].self, from: messageJSON(payload))

        XCTAssertEqual(categories.count, 1)
        XCTAssertFalse(categories[0].isValid)
    }

    // MARK: - 未读数

    func testUnreadCountDecoding() throws {
        let payload = messageUnreadPayload(total: 10, categories: [("VEHICLE", 3), ("SYSTEM", 7)])
        let unread = try decoder.decode(MessageUnreadCount.self, from: messageJSON(payload))

        XCTAssertEqual(unread.total, 10)
        XCTAssertEqual(unread.categories.count, 2)
        XCTAssertEqual(unread.categories.first?.code, "VEHICLE")
        XCTAssertEqual(unread.categories.first?.count, 3)
    }

    func testUnreadCountToleratesMissingCategories() throws {
        let unread = try decoder.decode(MessageUnreadCount.self, from: messageJSON(["total": 4]))

        XCTAssertEqual(unread.total, 4)
        XCTAssertTrue(unread.categories.isEmpty)
    }

    // MARK: - 列表项

    func testMessageItemDecodingFullContract() throws {
        let payload = messageItemJSON(1001,
                                      id: 88,
                                      categoryCode: "VEHICLE",
                                      categoryName: "车辆通知",
                                      title: "远程锁车完成",
                                      content: "第一行\n第二行",
                                      publishTime: "2026-12-05T08:30:00.123Z",
                                      read: false,
                                      deepLink: "iovapp://message/detail",
                                      bizParams: ["messageId": 1001, "flag": true])
        let item = try decoder.decode(MessageItem.self, from: messageJSON(payload))

        XCTAssertEqual(item.id, 88)
        XCTAssertEqual(item.messageId, 1001)
        XCTAssertEqual(item.categoryCode, "VEHICLE")
        XCTAssertEqual(item.categoryName, "车辆通知")
        XCTAssertEqual(item.title, "远程锁车完成")
        XCTAssertEqual(item.content, "第一行\n第二行")
        XCTAssertFalse(item.read)
        XCTAssertEqual(item.deepLink, "iovapp://message/detail")
        XCTAssertNotNil(item.bizParams?["messageId"])
        XCTAssertNotNil(item.publishDate)
        XCTAssertTrue(item.isValid)
    }

    func testMessageItemOptionalFieldsStayNil() throws {
        var payload = messageItemJSON(1)
        payload.removeValue(forKey: "deepLink")
        payload.removeValue(forKey: "bizParams")
        payload.removeValue(forKey: "publishTime")

        let item = try decoder.decode(MessageItem.self, from: messageJSON(payload))

        XCTAssertNil(item.deepLink)
        XCTAssertNil(item.bizParams)
        XCTAssertNil(item.publishTime)
        XCTAssertNil(item.publishDate)
    }

    func testMessageItemToleratesStringNumbersAndNumericRead() throws {
        let payload: [String: Any] = [
            "id": "88",
            "messageId": "1001",
            "categoryCode": "SYSTEM",
            "categoryName": "系统通知",
            "title": "标题",
            "content": "正文",
            "publishTime": 1_765_000_000_000,
            "read": 1
        ]
        let item = try decoder.decode(MessageItem.self, from: messageJSON(payload))

        XCTAssertEqual(item.id, 88)
        XCTAssertEqual(item.messageId, 1001)
        XCTAssertTrue(item.read)
        XCTAssertNotNil(item.publishDate)
    }

    func testMessageItemWithZeroMessageIdIsNotValid() throws {
        let item = try decoder.decode(MessageItem.self, from: messageJSON(messageItemJSON(0)))

        XCTAssertFalse(item.isValid)
    }

    func testPublishTimeParsesFractionalNanoseconds() {
        // 后端 Instant 会带 0~9 位小数秒（IOS-APP-DSN-CR-005）
        let item = makeMessageItem(messageId: 1, publishTime: "2026-12-05T08:30:00.506874710Z")

        XCTAssertNotNil(item.publishDate)
    }

    func testPublishTimeInvalidIsNilNotNow() {
        let item = makeMessageItem(messageId: 1, publishTime: "not-a-date")

        XCTAssertNil(item.publishDate)
    }

    // MARK: - 分页

    func testMessagePageDecoding() throws {
        let payload = messagePagePayload(items: [messageItemJSON(1), messageItemJSON(2)],
                                         nextCursor: "cursor-2")
        let page = try decoder.decode(MessagePage.self, from: messageJSON(payload))

        XCTAssertEqual(page.items.map(\.messageId), [1, 2])
        XCTAssertEqual(page.nextCursor, "cursor-2")
    }

    func testEmptyNextCursorMeansNoMore() throws {
        let payload = messagePagePayload(items: [], nextCursor: "")
        let page = try decoder.decode(MessagePage.self, from: messageJSON(payload))

        XCTAssertNil(page.nextCursor)
    }

    func testMessagePageThroughTspEnvelope() throws {
        let data = messageEnvelope(data: messagePagePayload(items: [messageItemJSON(7)], nextCursor: nil))
        let result: Result<TspResponse<MessagePage>, Error> = TspManager.parseData(data, logResponseBody: false)

        let page = try result.get().data
        XCTAssertEqual(page?.items.first?.messageId, 7)
        XCTAssertNil(page?.nextCursor)
    }

    // MARK: - 等值与派生

    func testWithReadOnlyChangesReadFlag() {
        let item = makeMessageItem(messageId: 9, title: "标题", content: "正文", read: false)
        let updated = item.withRead(true)

        XCTAssertTrue(updated.read)
        XCTAssertEqual(updated.messageId, item.messageId)
        XCTAssertEqual(updated.title, item.title)
        XCTAssertEqual(updated.content, item.content)
        XCTAssertEqual(updated.publishTime, item.publishTime)
    }

    func testEqualityIgnoresBizParams() {
        let lhs = MessageItem(id: 1, messageId: 2, categoryCode: "SYSTEM", categoryName: "系统通知",
                              title: "t", content: "c", publishTime: "2026-12-05T08:00:00Z", read: false,
                              deepLink: nil, bizParams: ["a": AnyCodable(value: 1)])
        let rhs = MessageItem(id: 1, messageId: 2, categoryCode: "SYSTEM", categoryName: "系统通知",
                              title: "t", content: "c", publishTime: "2026-12-05T08:00:00Z", read: false,
                              deepLink: nil, bizParams: nil)

        XCTAssertEqual(lhs, rhs)
    }
}
