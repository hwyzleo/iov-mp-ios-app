//
//  AppRouterTests.swift
//  iov
//
//  Created by iov on 2026/12/16.
//

import XCTest
@testable import iov

final class AppRouterTests: XCTestCase {

    private var router: AppRouter { AppRouter.shared }

    override func setUp() {
        super.setUp()
        router.popToRoot()
    }

    override func tearDown() {
        router.popToRoot()
        super.tearDown()
    }

    func testPushAppendsToStack() {
        router.push(.login)
        router.push(.mall(.cart))
        XCTAssertEqual(router.routeStack, [.login, .mall(.cart)])
        XCTAssertEqual(router.path.count, 2)
    }

    func testPopRemovesLast() {
        router.push(.login)
        router.push(.mall(.cart))
        router.pop()
        XCTAssertEqual(router.routeStack, [.login])
        XCTAssertEqual(router.path.count, 1)
    }

    func testPopToExistingRoutePopsToTarget() {
        router.push(.login)
        router.push(.mall(.cart))
        router.push(.my(.setting))
        router.popTo(.login)
        XCTAssertEqual(router.routeStack, [.login])
        XCTAssertEqual(router.path.count, 1)
    }

    func testPopToMissingRouteFallsBackToRoot() {
        router.push(.login)
        router.push(.mall(.cart))
        router.popTo(.marketing(.index))
        XCTAssertTrue(router.routeStack.isEmpty)
        XCTAssertTrue(router.path.isEmpty)
    }

    func testPopToRootClearsStack() {
        router.push(.login)
        router.push(.mall(.cart))
        router.popToRoot()
        XCTAssertTrue(router.routeStack.isEmpty)
        XCTAssertTrue(router.path.isEmpty)
    }

    func testSyncStackToPathTrimsOnExternalPop() {
        router.push(.login)
        router.push(.mall(.cart))
        // 模拟系统返回手势 / 导航栏返回键：直接改 path（不经 pop()）
        router.path.removeLast()
        router.syncStackToPath()
        XCTAssertEqual(router.routeStack, [.login])
    }

    func testSyncStackToPathNoOpWhenInSync() {
        router.push(.login)
        router.push(.mall(.cart))
        router.syncStackToPath()
        XCTAssertEqual(router.routeStack, [.login, .mall(.cart)])
    }
}
