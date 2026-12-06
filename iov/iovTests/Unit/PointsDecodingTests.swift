//
//  PointsDecodingTests.swift
//  iovTests
//
//  Created by CR IOS-APP-DSN-CR-024 on 2026/12/06.
//

import XCTest
@testable import iov

/// TC-024-1：DTO 解码（字段缺失 / null / 数字字符串 / 时间解析 / 分页包络）。
final class PointsDecodingTests: XCTestCase {

    // MARK: - 账户

    func testAccountFullPayload() throws {
        let account = try decodePointsAccount(pointsAccountJSON())

        XCTAssertEqual(account.userId, "user-1")
        XCTAssertEqual(account.pointsType, "POINTS")
        XCTAssertEqual(account.balance, 120)
        XCTAssertEqual(account.totalEarned, 150)
        XCTAssertEqual(account.totalConsumed, 30)
        XCTAssertEqual(account.status, "ENABLED")
        XCTAssertEqual(account.lockVersion, 3)
        XCTAssertNotNil(account.updatedAt)
    }

    func testAccountToleratesNumericStringsAndMissingFields() throws {
        let account = try decodePointsAccount([
            "userId": "user-2",
            "balance": "88",
            "totalEarned": "100",
            "totalConsumed": "12"
        ])

        XCTAssertEqual(account.userId, "user-2")
        XCTAssertEqual(account.balance, 88)
        XCTAssertEqual(account.totalEarned, 100)
        XCTAssertEqual(account.totalConsumed, 12)
        XCTAssertEqual(account.status, "")
        XCTAssertEqual(account.lockVersion, 0)
        XCTAssertNil(account.updatedAt)
    }

    func testAccountToleratesNulls() throws {
        let account = try decodePointsAccount([
            "userId": NSNull(),
            "balance": NSNull(),
            "totalEarned": NSNull(),
            "totalConsumed": NSNull(),
            "status": NSNull(),
            "updatedAt": NSNull()
        ])

        XCTAssertEqual(account.balance, 0)
        XCTAssertEqual(account.totalEarned, 0)
        XCTAssertEqual(account.totalConsumed, 0)
        XCTAssertEqual(account.status, "")
        XCTAssertNil(account.updatedAt)
    }

    func testAccountParsesFractionalISOAndEpochTimestamps() throws {
        let iso = try decodePointsAccount(pointsAccountJSON(updatedAt: "2026-12-06T08:00:00.123456789Z"))
        XCTAssertNotNil(iso.updatedAt)

        let epoch = try decodePointsAccount(pointsAccountJSON(updatedAt: 1_765_094_400_000))
        XCTAssertNotNil(epoch.updatedAt)

        let invalid = try decodePointsAccount(pointsAccountJSON(updatedAt: "not-a-date"))
        XCTAssertNil(invalid.updatedAt, "非法时间不得退化为“此刻”")
    }

    // MARK: - 流水

    func testLedgerFullPayload() throws {
        let ledger = try decodePointsLedger(pointsLedgerJSON(remark: "社区发帖奖励"))

        XCTAssertEqual(ledger.ledgerId, "ledger-1")
        XCTAssertEqual(ledger.direction, "EARN")
        XCTAssertEqual(ledger.directionValue, .earn)
        XCTAssertEqual(ledger.amount, 10)
        XCTAssertEqual(ledger.balanceAfter, 120)
        XCTAssertEqual(ledger.sourceType, "COMMUNITY_POST")
        XCTAssertNil(ledger.consumeType)
        XCTAssertEqual(ledger.remark, "社区发帖奖励")
        XCTAssertTrue(ledger.isValid)
        XCTAssertNotNil(ledger.occurredAt)
    }

    func testLedgerToleratesMissingOptionalFields() throws {
        let ledger = try decodePointsLedger([
            "ledgerId": "ledger-2",
            "direction": "CONSUME",
            "amount": "5",
            "balanceAfter": "95"
        ])

        XCTAssertEqual(ledger.amount, 5)
        XCTAssertEqual(ledger.balanceAfter, 95)
        XCTAssertNil(ledger.sourceType)
        XCTAssertNil(ledger.consumeType)
        XCTAssertNil(ledger.occurredAtText)
        XCTAssertNil(ledger.occurredAt)
        XCTAssertTrue(ledger.isValid)
    }

    func testEmptyLedgerIdIsInvalid() throws {
        let ledger = try decodePointsLedger(pointsLedgerJSON(ledgerId: "   "))
        XCTAssertFalse(ledger.isValid, "缺 ledgerId 的记录无法分页去重")
    }

    func testUnknownDirectionIsPreservedButNotGuessed() throws {
        let ledger = try decodePointsLedger(pointsLedgerJSON(direction: "UNKNOWN_DIRECTION"))
        XCTAssertEqual(ledger.direction, "UNKNOWN_DIRECTION")
        XCTAssertNil(ledger.directionValue)
    }

    // MARK: - 分页

    func testPageDecodingAndHasMore() throws {
        let page = try decodePointsPage(pointsPagePayload(items: [pointsLedgerJSON()],
                                                           total: 25,
                                                           page: 0,
                                                           size: 10))
        XCTAssertEqual(page.items.count, 1)
        XCTAssertEqual(page.total, 25)
        XCTAssertEqual(page.page, 0)
        XCTAssertEqual(page.size, 10)
        XCTAssertTrue(page.hasMore)

        let last = try decodePointsPage(pointsPagePayload(items: [], total: 25, page: 2, size: 10))
        XCTAssertFalse(last.hasMore)
    }

    func testPageToleratesMissingFields() throws {
        let page = try decodePointsPage(["items": NSNull(), "total": NSNull()])

        XCTAssertTrue(page.items.isEmpty)
        XCTAssertEqual(page.total, 0)
        XCTAssertEqual(page.page, 0)
        XCTAssertEqual(page.size, 0)
        XCTAssertFalse(page.hasMore, "size=0 时不得推导出还有下一页")
    }

    func testPageToleratesNumericStrings() throws {
        let page = try decodePointsPage(["items": [pointsLedgerJSON()],
                                        "total": "11",
                                        "page": "1",
                                        "size": "10"])

        XCTAssertEqual(page.total, 11)
        XCTAssertEqual(page.page, 1)
        XCTAssertEqual(page.size, 10)
        XCTAssertFalse(page.hasMore)
    }

    // MARK: - 方向枚举

    func testDirectionRawValuesMatchServerContract() {
        XCTAssertEqual(PointsDirection.allCases.map(\.rawValue),
                       ["EARN", "CONSUME", "EXPIRE", "ADJUST_GRANT", "ADJUST_DEDUCT", "CONSUME_REFUND"])
    }

    func testDirectionSignSemantics() {
        XCTAssertTrue(PointsDirection.earn.isIncoming)
        XCTAssertTrue(PointsDirection.adjustGrant.isIncoming)
        XCTAssertTrue(PointsDirection.consumeRefund.isIncoming)
        XCTAssertFalse(PointsDirection.consume.isIncoming)
        XCTAssertFalse(PointsDirection.expire.isIncoming)
        XCTAssertFalse(PointsDirection.adjustDeduct.isIncoming)
    }
}
