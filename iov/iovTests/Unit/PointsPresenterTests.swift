//
//  PointsPresenterTests.swift
//  iov
//
//  Created by CR IOS-APP-DSN-CR-024 on 2026/12/06.
//

import XCTest
@testable import iov

/// TC-024-3：展示口径（金额符号、方向/场景/状态文案、时间、分页合并）。
final class PointsPresenterTests: XCTestCase {

    // MARK: - 金额

    func testIncomingDirectionsUsePlusSign() {
        for direction in [PointsDirection.earn, .adjustGrant, .consumeRefund] {
            let ledger = makePointsLedger(direction: direction.rawValue, amount: 10)
            XCTAssertEqual(PointsPresenter.amountText(ledger), "+10")
        }
    }

    func testOutgoingDirectionsUseMinusSign() {
        for direction in [PointsDirection.consume, .expire, .adjustDeduct] {
            let ledger = makePointsLedger(direction: direction.rawValue, amount: 10)
            XCTAssertEqual(PointsPresenter.amountText(ledger), "-10")
        }
    }

    func testZeroAmountHasNoSign() {
        XCTAssertEqual(PointsPresenter.amountText(makePointsLedger(direction: "EARN", amount: 0)), "0")
        XCTAssertEqual(PointsPresenter.amountText(makePointsLedger(direction: "CONSUME", amount: 0)), "0")
    }

    func testUnknownDirectionKeepsRawAmountWithoutGuessing() {
        XCTAssertEqual(PointsPresenter.amountText(makePointsLedger(direction: "SOMETHING", amount: 7)), "7")
    }

    // MARK: - 方向 / 筛选文案

    func testFilterAndDirectionTitleKeys() {
        XCTAssertEqual(PointsPresenter.filterTitleKey(nil), "points_filter_all")
        XCTAssertEqual(PointsPresenter.filterTitleKey(.earn), "points_direction_earn")
        XCTAssertEqual(PointsPresenter.directionTitleKey(raw: "CONSUME"), "points_direction_consume")
        XCTAssertEqual(PointsPresenter.directionTitleKey(raw: "CONSUME_REFUND"), "points_direction_consume_refund")
        XCTAssertNil(PointsPresenter.directionTitleKey(raw: "UNKNOWN"))
    }

    func testStatusKeys() {
        XCTAssertEqual(PointsPresenter.statusKey("ENABLED"), "points_status_enabled")
        XCTAssertEqual(PointsPresenter.statusKey(" enabled "), "points_status_enabled")
        XCTAssertEqual(PointsPresenter.statusKey("FROZEN"), "points_status_frozen")
        XCTAssertNil(PointsPresenter.statusKey("UNKNOWN"))
        XCTAssertNil(PointsPresenter.statusKey(""))
    }

    // MARK: - 场景

    func testKnownScenesAreMapped() {
        XCTAssertEqual(PointsPresenter.sceneKey(sourceType: "COMMUNITY_POST", consumeType: nil),
                       "points_scene_community_post")
        XCTAssertEqual(PointsPresenter.sceneKey(sourceType: "DAILY_CHECK_IN", consumeType: nil),
                       "points_scene_daily_check_in")
        XCTAssertEqual(PointsPresenter.sceneKey(sourceType: nil, consumeType: "MALL_REDEEM"),
                       "points_scene_mall_redeem")
    }

    func testUnknownScenesAreHidden() {
        XCTAssertNil(PointsPresenter.sceneKey(sourceType: "ENGINEERING_VALUE", consumeType: nil))
        XCTAssertNil(PointsPresenter.sceneKey(sourceType: nil, consumeType: "UNKNOWN_CONSUME"))
        XCTAssertNil(PointsPresenter.sceneKey(sourceType: nil, consumeType: nil))
        XCTAssertNil(PointsPresenter.sceneKey(sourceType: "  ", consumeType: nil))
    }

    // MARK: - 时间

    func testTimeTextFormatsInGivenTimeZone() {
        let date = Date(timeIntervalSince1970: 1_765_094_400) // 2025-12-07T08:00:00Z
        let shanghai = TimeZone(identifier: "Asia/Shanghai")!
        XCTAssertEqual(PointsPresenter.timeText(date, timeZone: shanghai), "2025-12-07 16:00")
    }

    func testNilTimeIsEmptyString() {
        XCTAssertEqual(PointsPresenter.timeText(nil), "")
    }

    // MARK: - 分页合并

    func testMergeDeduplicatesByLedgerIdAndPreservesOrder() {
        let existing = [makePointsLedger(ledgerId: "a"),
                        makePointsLedger(ledgerId: "b")]
        let incoming = [makePointsLedger(ledgerId: "b"),
                        makePointsLedger(ledgerId: "c")]

        let merged = PointsPresenter.merge(existing: existing, incoming: incoming)

        XCTAssertEqual(merged.map(\.ledgerId), ["a", "b", "c"])
    }

    func testMergeDropsInvalidAndEmptyIncoming() {
        let existing = [makePointsLedger(ledgerId: "a")]
        XCTAssertEqual(PointsPresenter.merge(existing: existing, incoming: []).map(\.ledgerId), ["a"])

        let invalid = [makePointsLedger(ledgerId: ""), makePointsLedger(ledgerId: "b")]
        XCTAssertEqual(PointsPresenter.merge(existing: existing, incoming: invalid).map(\.ledgerId), ["a", "b"])
    }
}
