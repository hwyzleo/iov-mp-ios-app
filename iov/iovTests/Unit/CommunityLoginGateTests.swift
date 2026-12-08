//
//  CommunityLoginGateTests.swift
//  iovTests
//
//  Created by CR IOS-APP-DSN-CR-026 on 2026/12/08.
//

import XCTest
@testable import iov

/// §34.8：写操作登录门禁（浏览免登录、登录成功一次性续跑、取消丢弃）。
final class CommunityLoginGateTests: XCTestCase {

    func testLoggedInRunsActionImmediately() {
        let gate = CommunityFakeLoginGate(isLoggedIn: true)
        let coordinator = CommunityLoginCoordinator(gate: gate)
        var runs = 0

        let handled = coordinator.requireLogin { runs += 1 }

        XCTAssertTrue(handled)
        XCTAssertEqual(runs, 1)
        XCTAssertFalse(coordinator.showLogin)
    }

    func testLoggedOutDefersAndResumesOnceAfterLogin() {
        let gate = CommunityFakeLoginGate(isLoggedIn: false)
        let coordinator = CommunityLoginCoordinator(gate: gate)
        var runs = 0

        let handled = coordinator.requireLogin { runs += 1 }

        XCTAssertFalse(handled)
        XCTAssertEqual(runs, 0)
        XCTAssertTrue(coordinator.showLogin)

        gate.completeLogin()

        XCTAssertEqual(runs, 1, "登录成功后只续跑一次")
        XCTAssertFalse(coordinator.showLogin)

        gate.completeLogin()
        XCTAssertEqual(runs, 1, "重复登录事件不得重复续跑")
    }

    func testDismissWithoutLoginDropsPendingAction() {
        let gate = CommunityFakeLoginGate(isLoggedIn: false)
        let coordinator = CommunityLoginCoordinator(gate: gate)
        var runs = 0

        coordinator.requireLogin { runs += 1 }
        coordinator.handleLoginDismissed()
        gate.completeLogin()

        XCTAssertEqual(runs, 0, "取消登录后不得续跑")
    }

    func testDismissAfterLoginKeepsPendingForResume() {
        let gate = CommunityFakeLoginGate(isLoggedIn: false)
        let coordinator = CommunityLoginCoordinator(gate: gate)
        var runs = 0

        coordinator.requireLogin { runs += 1 }
        // 登录页关闭时其实已登录（登录成功后由 publisher 续跑，dismiss 兜底不清空）
        gate.completeLogin()
        coordinator.handleLoginDismissed()

        XCTAssertEqual(runs, 1)
    }

    func testLatestActionWinsWhilePending() {
        let gate = CommunityFakeLoginGate(isLoggedIn: false)
        let coordinator = CommunityLoginCoordinator(gate: gate)
        var first = 0
        var second = 0

        coordinator.requireLogin { first += 1 }
        coordinator.requireLogin { second += 1 }
        gate.completeLogin()

        XCTAssertEqual(first, 0)
        XCTAssertEqual(second, 1)
    }
}
