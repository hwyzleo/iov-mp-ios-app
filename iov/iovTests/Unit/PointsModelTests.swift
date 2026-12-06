//
//  PointsModelTests.swift
//  iovTests
//
//  Created by CR IOS-APP-DSN-CR-024 on 2026/12/06.
//

import Combine
import XCTest
@testable import iov

/// TC-024-4：MVI 状态机（余额加载、107005 按 0 积分、分页、方向筛选、错误处理）。
final class PointsModelTests: XCTestCase {

    // MARK: - 我的积分

    func testInitialLoadDisplaysServerAccount() {
        let sut = makeMyPointsSUT()
        sut.service.accountHandler = {
            .success(makePointsAccount(balance: 88, totalEarned: 100, totalConsumed: 12))
        }

        sut.intent.viewOnAppear()

        XCTAssertEqual(sut.model.contentState, .content)
        XCTAssertEqual(sut.model.account?.balance, 88)
        XCTAssertEqual(sut.model.account?.totalEarned, 100)
        XCTAssertEqual(sut.model.account?.totalConsumed, 12)
        XCTAssertEqual(sut.service.accountCalls, 1)
    }

    func testRepeatedAppearLoadsOnce() {
        let sut = makeMyPointsSUT()

        sut.intent.viewOnAppear()
        sut.intent.viewOnAppear()

        XCTAssertEqual(sut.service.accountCalls, 1)
    }

    func testAccountNotFoundIsShownAsZeroNotError() {
        let sut = makeMyPointsSUT()
        sut.service.accountHandler = { .failure(.accountNotFound) }

        sut.intent.viewOnAppear()

        XCTAssertEqual(sut.model.contentState, .content)
        XCTAssertNil(sut.model.account, "107005 按 0 积分展示，不伪造账户")
        XCTAssertEqual(sut.expiry.count, 0)
    }

    func testNetworkFailureShowsRetryableError() {
        let sut = makeMyPointsSUT()
        sut.service.accountHandler = { .failure(.network) }

        sut.intent.viewOnAppear()

        XCTAssertEqual(sut.model.contentState, .error(.network))
        XCTAssertNil(sut.model.account)
    }

    func testRetryAfterFailureLoadsAgain() {
        let sut = makeMyPointsSUT()
        sut.service.accountHandler = { .failure(.temporarilyUnavailable) }
        sut.intent.viewOnAppear()
        XCTAssertEqual(sut.model.contentState, .error(.temporarilyUnavailable))

        sut.service.accountHandler = { .success(makePointsAccount(balance: 5)) }
        sut.intent.onRetry()

        XCTAssertEqual(sut.model.contentState, .content)
        XCTAssertEqual(sut.model.account?.balance, 5)
        XCTAssertEqual(sut.service.accountCalls, 2)
    }

    func testUnauthorizedTriggersSessionExpiry() {
        let sut = makeMyPointsSUT()
        sut.service.accountHandler = { .failure(.unauthorized) }

        sut.intent.viewOnAppear()

        XCTAssertEqual(sut.expiry.count, 1)
        XCTAssertEqual(sut.model.contentState, .error(.unauthorized))
    }

    func testRefreshFailureKeepsPreviousServerSnapshot() {
        let sut = makeMyPointsSUT()
        sut.service.accountHandler = { .success(makePointsAccount(balance: 42)) }
        sut.intent.viewOnAppear()

        sut.service.accountHandler = { .failure(.network) }
        sut.intent.onRefresh()

        XCTAssertEqual(sut.model.contentState, .content)
        XCTAssertEqual(sut.model.account?.balance, 42, "刷新失败不得清空上一次服务端快照")
        XCTAssertEqual(sut.service.accountCalls, 2)
    }

    func testOpenLedgerRoutesToLedgerScreen() {
        let sut = makeMyPointsSUT()
        var screens: [MyPointsRouter.ScreenType] = []
        let cancellable = sut.model.routerSubject.screen.sink { screens.append($0) }
        defer { cancellable.cancel() }

        sut.intent.onOpenLedger()

        XCTAssertEqual(screens.count, 1)
        guard case .ledger = screens[0] else {
            return XCTFail("应进入积分明细")
        }
    }

    // MARK: - 积分明细

    func testLedgerFilterOptionsFollowServerEnumOrder() {
        let sut = makeMyPointsLedgerSUT()

        XCTAssertEqual(sut.model.filters.map(\.id),
                       ["__all__", "EARN", "CONSUME", "EXPIRE", "ADJUST_GRANT", "ADJUST_DEDUCT", "CONSUME_REFUND"])
        XCTAssertEqual(sut.model.filters.map(\.titleKey).first, "points_filter_all")
    }

    func testLedgerInitialLoadUsesPageZeroAndAllDirection() {
        let sut = makeMyPointsLedgerSUT()
        sut.service.ledgersHandler = { _, _, _ in
            .success(makePointsPage([makePointsLedger(ledgerId: "a"),
                                     makePointsLedger(ledgerId: "b")],
                                    total: 25,
                                    page: 0,
                                    size: 10))
        }

        sut.intent.viewOnAppear()

        XCTAssertEqual(sut.model.contentState, .content)
        XCTAssertEqual(sut.model.items.map(\.ledgerId), ["a", "b"])
        XCTAssertEqual(sut.model.currentPage, 0)
        XCTAssertTrue(sut.model.hasMore)
        XCTAssertEqual(sut.service.ledgerCalls.count, 1)
        XCTAssertNil(sut.service.ledgerCalls[0].direction)
        XCTAssertEqual(sut.service.ledgerCalls[0].page, 0)
        XCTAssertEqual(sut.service.ledgerCalls[0].size, 10)
    }

    func testLedgerSelectDirectionResetsAndQueriesPageZero() {
        let sut = makeMyPointsLedgerSUT()
        sut.service.ledgersHandler = { _, _, _ in
            .success(makePointsPage([makePointsLedger(ledgerId: "a")], total: 1))
        }
        sut.intent.viewOnAppear()

        sut.service.ledgersHandler = { _, _, _ in
            .success(makePointsPage([makePointsLedger(ledgerId: "c", direction: "CONSUME")], total: 1))
        }
        sut.intent.onSelectDirection(.consume)

        XCTAssertEqual(sut.model.selectedDirection, .consume)
        XCTAssertEqual(sut.model.items.map(\.ledgerId), ["c"])
        XCTAssertEqual(sut.model.currentPage, 0)
        XCTAssertEqual(sut.service.ledgerCalls.count, 2)
        XCTAssertEqual(sut.service.ledgerCalls[1].direction, .consume)
        XCTAssertEqual(sut.service.ledgerCalls[1].page, 0)
        XCTAssertFalse(sut.model.hasMore)
    }

    func testLedgerLoadMoreAppendsAndDeduplicates() {
        let sut = makeMyPointsLedgerSUT()
        sut.service.ledgersHandler = { _, _, _ in
            .success(makePointsPage([makePointsLedger(ledgerId: "a"),
                                     makePointsLedger(ledgerId: "b")],
                                    total: 25,
                                    page: 0,
                                    size: 10))
        }
        sut.intent.viewOnAppear()

        sut.service.ledgersHandler = { _, page, _ in
            .success(makePointsPage([makePointsLedger(ledgerId: "b"),
                                     makePointsLedger(ledgerId: "c")],
                                    total: 25,
                                    page: page,
                                    size: 10))
        }
        sut.intent.onLoadMore()

        XCTAssertEqual(sut.model.items.map(\.ledgerId), ["a", "b", "c"])
        XCTAssertEqual(sut.model.currentPage, 1)
        XCTAssertEqual(sut.service.ledgerCalls.last?.page, 1)
    }

    func testLedgerLoadMoreStopsWhenNoMore() {
        let sut = makeMyPointsLedgerSUT()
        sut.service.ledgersHandler = { _, _, _ in
            .success(makePointsPage([makePointsLedger(ledgerId: "a")], total: 1, page: 0, size: 10))
        }
        sut.intent.viewOnAppear()

        sut.intent.onLoadMore()

        XCTAssertEqual(sut.service.ledgerCalls.count, 1)
    }

    func testLedgerLoadMoreFailureKeepsItemsAndShowsBanner() {
        let sut = makeMyPointsLedgerSUT()
        sut.service.ledgersHandler = { _, _, _ in
            .success(makePointsPage([makePointsLedger(ledgerId: "a")], total: 25, page: 0, size: 10))
        }
        sut.intent.viewOnAppear()

        sut.service.ledgersHandler = { _, _, _ in .failure(.network) }
        sut.intent.onLoadMore()

        XCTAssertEqual(sut.model.items.map(\.ledgerId), ["a"])
        XCTAssertEqual(sut.model.contentState, .content)
        XCTAssertEqual(sut.model.bannerError, .network)

        sut.intent.onDismissBanner()
        XCTAssertNil(sut.model.bannerError)
    }

    func testLedgerFirstPageFailureShowsError() {
        let sut = makeMyPointsLedgerSUT()
        sut.service.ledgersHandler = { _, _, _ in .failure(.temporarilyUnavailable) }

        sut.intent.viewOnAppear()

        XCTAssertEqual(sut.model.contentState, .error(.temporarilyUnavailable))
        XCTAssertTrue(sut.model.items.isEmpty)
    }

    func testLedgerRetryAfterFailureLoadsAgain() {
        let sut = makeMyPointsLedgerSUT()
        sut.service.ledgersHandler = { _, _, _ in .failure(.network) }
        sut.intent.viewOnAppear()

        sut.service.ledgersHandler = { _, _, _ in
            .success(makePointsPage([makePointsLedger(ledgerId: "a")], total: 1))
        }
        sut.intent.onRetry()

        XCTAssertEqual(sut.model.contentState, .content)
        XCTAssertEqual(sut.model.items.map(\.ledgerId), ["a"])
        XCTAssertEqual(sut.service.ledgerCalls.count, 2)
    }

    func testLedgerRefreshFailureKeepsContentAndShowsBanner() {
        let sut = makeMyPointsLedgerSUT()
        sut.service.ledgersHandler = { _, _, _ in
            .success(makePointsPage([makePointsLedger(ledgerId: "a")], total: 1))
        }
        sut.intent.viewOnAppear()

        sut.service.ledgersHandler = { _, _, _ in .failure(.network) }
        sut.intent.onRefresh()

        XCTAssertEqual(sut.model.contentState, .content)
        XCTAssertEqual(sut.model.items.map(\.ledgerId), ["a"])
        XCTAssertEqual(sut.model.bannerError, .network)
    }

    func testLedgerUnauthorizedTriggersSessionExpiry() {
        let sut = makeMyPointsLedgerSUT()
        sut.service.ledgersHandler = { _, _, _ in .failure(.unauthorized) }

        sut.intent.viewOnAppear()

        XCTAssertEqual(sut.expiry.count, 1)
        XCTAssertEqual(sut.model.contentState, .error(.unauthorized))
    }

    func testLedgerEmptyPageIsContentNotError() {
        let sut = makeMyPointsLedgerSUT()
        sut.service.ledgersHandler = { _, _, _ in .success(makePointsPage([], total: 0)) }

        sut.intent.viewOnAppear()

        XCTAssertEqual(sut.model.contentState, .content)
        XCTAssertTrue(sut.model.items.isEmpty)
        XCTAssertFalse(sut.model.hasMore)
    }
}
