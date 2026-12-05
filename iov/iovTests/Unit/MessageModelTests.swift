//
//  MessageModelTests.swift
//  iovTests
//
//  Created by CR IOS-APP-DSN-CR-022 on 2026/12/05.
//

import Combine
import XCTest
@testable import iov

/// TC-022-2 / TC-022-3 / TC-022-5 / TC-022-6 / TC-022-9：MVI 行为（游标分页、去重、未读刷新、删除、登录门禁）。
final class MessageModelTests: XCTestCase {

    // MARK: - 登录门禁

    func testLoggedOutMakesZeroRequestsAndRoutesLogin() {
        let sut = makeMessageSUT(loggedIn: false)
        var screens: [MyMessageRouter.ScreenType] = []
        let cancellable = sut.model.routerSubject.screen.sink { screens.append($0) }
        defer { cancellable.cancel() }

        sut.intent.viewOnAppear()

        XCTAssertEqual(sut.service.categoriesCallCount, 0)
        XCTAssertEqual(sut.service.unreadCallCount, 0)
        XCTAssertTrue(sut.service.pageCalls.isEmpty)
        XCTAssertEqual(sut.model.contentState, .loginRequired)
        XCTAssertEqual(screens.count, 1)
        guard case .login? = screens.first else {
            return XCTFail("未登录应跳到登录页")
        }
    }

    func testRepeatedAppearWhileLoggedOutRoutesLoginOnce() {
        let sut = makeMessageSUT(loggedIn: false)
        var screens: [MyMessageRouter.ScreenType] = []
        let cancellable = sut.model.routerSubject.screen.sink { screens.append($0) }
        defer { cancellable.cancel() }

        sut.intent.viewOnAppear()
        // 取消登录返回后 onAppear 会再次触发：不得重复压栈
        sut.intent.viewOnAppear()

        XCTAssertEqual(screens.count, 1)
        XCTAssertTrue(sut.service.pageCalls.isEmpty)
    }

    func testConcurrentUnauthorizedRoutesLoginOnce() {
        let sut = makeMessageSUT()
        sut.service.categoriesHandler = { .failure(.unauthorized) }
        sut.service.unreadHandler = { .failure(.unauthorized) }
        sut.service.pageHandler = { _, _ in .failure(.unauthorized) }
        var screens: [MyMessageRouter.ScreenType] = []
        let cancellable = sut.model.routerSubject.screen.sink { screens.append($0) }
        defer { cancellable.cancel() }

        sut.intent.viewOnAppear()

        XCTAssertEqual(screens.count, 1)
        XCTAssertEqual(sut.model.contentState, .loginRequired)
    }

    func testLoggedOutRetryRoutesLoginWithoutRequests() {
        let sut = makeMessageSUT(loggedIn: false)
        var screens: [MyMessageRouter.ScreenType] = []
        let cancellable = sut.model.routerSubject.screen.sink { screens.append($0) }
        defer { cancellable.cancel() }

        sut.intent.onRetry()

        XCTAssertEqual(sut.model.contentState, .loginRequired)
        XCTAssertEqual(screens.count, 1)
        guard case .login = screens[0] else {
            return XCTFail("未登录应跳到登录页")
        }
        XCTAssertTrue(sut.service.pageCalls.isEmpty)
    }

    // MARK: - 首屏

    func testInitialLoadFiresCategoriesUnreadAndFirstPage() {
        let sut = makeMessageSUT()
        sut.service.pageHandler = { _, _ in .success(makeMessagePage([makeMessageItem(messageId: 1)], nextCursor: "c1")) }

        sut.intent.viewOnAppear()

        XCTAssertEqual(sut.service.categoriesCallCount, 1)
        XCTAssertEqual(sut.service.unreadCallCount, 1)
        XCTAssertEqual(sut.service.pageCalls.count, 1)
        XCTAssertNil(sut.service.pageCalls[0].cursor)
        XCTAssertNil(sut.service.pageCalls[0].categoryCode)
        XCTAssertEqual(sut.service.pageCalls[0].pageSize, 20)
        XCTAssertEqual(sut.model.contentState, .content)
        XCTAssertEqual(sut.model.messages.map(\.messageId), [1])
        XCTAssertTrue(sut.model.hasMore)
        XCTAssertEqual(sut.model.nextCursor, "c1")
    }

    func testChipsPreserveServerOrderWithAllFirst() {
        let sut = makeMessageSUT()
        sut.service.categoriesHandler = {
            .success([makeMessageCategory("VEHICLE", "车辆通知", sort: 30),
                      makeMessageCategory("SYSTEM", "系统通知", sort: 10)])
        }

        sut.intent.viewOnAppear()

        XCTAssertEqual(sut.model.chips.map(\.code), [nil, "VEHICLE", "SYSTEM"])
        XCTAssertEqual(sut.model.chips.first?.isAll, true)
        XCTAssertEqual(sut.model.chips.map(\.title), ["", "车辆通知", "系统通知"])
    }

    func testUnreadSnapshotOverridesCategoryFallback() {
        let sut = makeMessageSUT()
        sut.service.categoriesHandler = {
            .success([makeMessageCategory("VEHICLE", "车辆通知", unread: 9)])
        }
        sut.service.unreadHandler = {
            .success(makeMessageUnread(total: 2, categories: ["VEHICLE": 2]))
        }

        sut.intent.viewOnAppear()

        XCTAssertEqual(sut.model.unreadTotal, 2)
        XCTAssertEqual(sut.model.chips.first(where: { $0.code == "VEHICLE" })?.unreadCount, 2)
    }

    func testUnreadNeverDecrementsLocallyOnMarkRead() {
        let sut = makeMessageSUT()
        sut.service.pageHandler = { _, _ in .success(makeMessagePage([makeMessageItem(messageId: 1)])) }
        sut.service.unreadHandler = { .success(makeMessageUnread(total: 4, categories: ["SYSTEM": 4])) }
        sut.intent.viewOnAppear()

        sut.intent.onMarkRead(messageId: 1)

        XCTAssertEqual(sut.model.messages.first?.read, true)
        // 未读数仍是服务端返回值（未做本地 -1）
        XCTAssertEqual(sut.model.unreadTotal, 4)
        XCTAssertEqual(sut.service.unreadCallCount, 2)
        XCTAssertEqual(sut.model.toast, .read)
    }

    func testFirstPageFailureShowsErrorStateAndRetryRecovers() {
        let sut = makeMessageSUT()
        sut.service.pageHandler = { _, _ in .failure(.network) }

        sut.intent.viewOnAppear()
        XCTAssertEqual(sut.model.contentState, .error(.network))

        sut.service.pageHandler = { _, _ in .success(makeMessagePage([makeMessageItem(messageId: 1)])) }
        sut.intent.onRetry()

        XCTAssertEqual(sut.model.contentState, .content)
        XCTAssertEqual(sut.model.messages.count, 1)
    }

    func testRefreshFailureKeepsContentAsBanner() {
        let sut = makeMessageSUT()
        sut.service.pageHandler = { _, _ in .success(makeMessagePage([makeMessageItem(messageId: 1)])) }
        sut.intent.viewOnAppear()

        sut.service.pageHandler = { _, _ in .failure(.network) }
        sut.intent.onRefresh()

        XCTAssertEqual(sut.model.contentState, .content)
        XCTAssertEqual(sut.model.messages.count, 1)
        XCTAssertEqual(sut.model.bannerError, .network)
    }

    // MARK: - 分类 / 分页

    func testSelectingSameCategoryDoesNothing() {
        let sut = makeMessageSUT()
        sut.intent.viewOnAppear()
        let pageCalls = sut.service.pageCalls.count

        sut.intent.onSelectCategory(nil)
        sut.intent.onSelectCategory("")

        XCTAssertEqual(sut.service.pageCalls.count, pageCalls)
    }

    func testCategorySwitchResetsCursorAndReplacesList() {
        let sut = makeMessageSUT()
        sut.service.pageHandler = { cursor, category in
            if category == nil {
                return .success(makeMessagePage([makeMessageItem(messageId: 1)], nextCursor: "next"))
            }
            XCTAssertNil(cursor)
            return .success(makeMessagePage([makeMessageItem(messageId: 9, categoryCode: "VEHICLE")]))
        }
        sut.intent.viewOnAppear()

        sut.intent.onSelectCategory("VEHICLE")

        XCTAssertEqual(sut.model.selectedCategoryCode, "VEHICLE")
        XCTAssertEqual(sut.model.messages.map(\.messageId), [9])
        XCTAssertFalse(sut.model.hasMore)
        XCTAssertNil(sut.model.nextCursor)
        XCTAssertEqual(sut.service.pageCalls.last?.categoryCode, "VEHICLE")
    }

    func testLoadMoreUsesNextCursorAndAppendsUnique() {
        let sut = makeMessageSUT()
        sut.service.pageHandler = { cursor, _ in
            if cursor == nil {
                return .success(makeMessagePage([makeMessageItem(messageId: 1)], nextCursor: "c1"))
            }
            // 服务端重复返回同一 messageId 时不得出现重复行
            return .success(makeMessagePage([makeMessageItem(messageId: 1), makeMessageItem(messageId: 2)],
                                            nextCursor: nil))
        }
        sut.intent.viewOnAppear()

        sut.intent.onLoadMore()

        XCTAssertEqual(sut.service.pageCalls.last?.cursor, "c1")
        XCTAssertEqual(sut.model.messages.map(\.messageId), [1, 2])
        XCTAssertFalse(sut.model.hasMore)

        sut.intent.onLoadMore()
        XCTAssertEqual(sut.service.pageCalls.count, 2, "无 nextCursor 时不得再请求")
    }

    func testLoadMoreWithoutCursorDoesNothing() {
        let sut = makeMessageSUT()
        sut.intent.viewOnAppear()

        sut.intent.onLoadMore()

        XCTAssertEqual(sut.service.pageCalls.count, 1)
    }

    func testLoadMoreInvalidCursorReloadsFirstPage() {
        let sut = makeMessageSUT()
        var firstPageCalls = 0
        sut.service.pageHandler = { cursor, _ in
            if cursor == nil {
                firstPageCalls += 1
                return .success(makeMessagePage([makeMessageItem(messageId: 1)], nextCursor: "stale"))
            }
            return .failure(.invalidArgument("cursor 非法"))
        }
        sut.intent.viewOnAppear()

        sut.intent.onLoadMore()

        XCTAssertEqual(firstPageCalls, 2, "游标失效后应重置并重载第一页一次")
        XCTAssertEqual(sut.model.bannerError, .invalidArgument("cursor 非法"))
        XCTAssertEqual(sut.model.messages.map(\.messageId), [1])
    }

    // MARK: - 已读 / 全部已读

    func testMarkAllReadPassesSelectedCategoryAndReloads() {
        let sut = makeMessageSUT()
        sut.service.pageHandler = { _, _ in .success(makeMessagePage([makeMessageItem(messageId: 1)])) }
        sut.service.markAllReadHandler = { _ in .success(3) }
        sut.intent.viewOnAppear()
        sut.intent.onSelectCategory("SYSTEM")
        let pageCalls = sut.service.pageCalls.count
        let unreadCalls = sut.service.unreadCallCount

        sut.intent.onMarkAllRead()

        XCTAssertEqual(sut.service.markAllReadCalls, ["SYSTEM"])
        XCTAssertEqual(sut.model.toast, .readAll(3))
        XCTAssertEqual(sut.service.pageCalls.count, pageCalls + 1)
        XCTAssertEqual(sut.service.unreadCallCount, unreadCalls + 1)
    }

    func testMarkReadFailureDoesNotChangeReadFlag() {
        let sut = makeMessageSUT()
        sut.service.pageHandler = { _, _ in .success(makeMessagePage([makeMessageItem(messageId: 1)])) }
        sut.service.markReadHandler = { _ in .failure(.notFound) }
        sut.intent.viewOnAppear()

        sut.intent.onMarkRead(messageId: 1)

        XCTAssertEqual(sut.model.messages.first?.read, false)
        XCTAssertEqual(sut.model.bannerError, .notFound)
    }

    // MARK: - 删除

    func testDeleteRemovesItemClosesDetailAndRefreshesUnread() {
        let sut = makeMessageSUT()
        sut.service.pageHandler = { _, _ in .success(makeMessagePage([makeMessageItem(messageId: 1)])) }
        sut.intent.viewOnAppear()
        sut.intent.onOpenDetail(messageId: 1)
        let unreadCalls = sut.service.unreadCallCount

        sut.intent.onDelete(messageId: 1)

        XCTAssertEqual(sut.model.messages, [])
        XCTAssertNil(sut.model.detailState)
        XCTAssertEqual(sut.service.unreadCallCount, unreadCalls + 1)
        XCTAssertEqual(sut.model.toast, .deleted)
    }

    func testDeleteNotFoundShowsBannerAndReloads() {
        let sut = makeMessageSUT()
        sut.service.pageHandler = { _, _ in .success(makeMessagePage([makeMessageItem(messageId: 1)])) }
        sut.service.deleteHandler = { _ in .failure(.notFound) }
        sut.intent.viewOnAppear()
        let pageCalls = sut.service.pageCalls.count

        sut.intent.onDelete(messageId: 1)

        XCTAssertEqual(sut.model.bannerError, .notFound)
        XCTAssertEqual(sut.service.pageCalls.count, pageCalls + 1)
    }

    // MARK: - 详情

    func testDetailLoadsServerItemAndSyncsList() {
        let sut = makeMessageSUT()
        sut.service.pageHandler = { _, _ in .success(makeMessagePage([makeMessageItem(messageId: 1)])) }
        sut.service.detailHandler = { id in
            .success(makeMessageItem(messageId: id, title: "服务端标题", read: true))
        }
        sut.intent.viewOnAppear()

        sut.intent.onOpenDetail(messageId: 1)

        XCTAssertEqual(sut.service.detailCalls, [1])
        guard case let .content(item)? = sut.model.detailState else {
            return XCTFail("详情应为内容态")
        }
        XCTAssertEqual(item.title, "服务端标题")
        XCTAssertEqual(sut.model.messages.first?.title, "服务端标题")
        XCTAssertEqual(sut.model.messages.first?.read, true)
    }

    func testDetailErrorAndRetry() {
        let sut = makeMessageSUT()
        sut.service.pageHandler = { _, _ in .success(makeMessagePage([makeMessageItem(messageId: 1)])) }
        sut.service.detailHandler = { _ in .failure(.network) }
        sut.intent.viewOnAppear()
        sut.intent.onOpenDetail(messageId: 1)

        XCTAssertEqual(sut.model.detailState, .error(.network))

        sut.service.detailHandler = { id in .success(makeMessageItem(messageId: id)) }
        sut.intent.onRetryDetail()

        XCTAssertEqual(sut.service.detailCalls, [1, 1])
        guard case .content? = sut.model.detailState else {
            return XCTFail("重试后应为内容态")
        }
    }

    // MARK: - deepLink

    func testDeepLinkOnlyOpensWhitelistedURLs() {
        var opened: [URL] = []
        let sut = makeMessageSUT(openURL: { opened.append($0) })

        sut.intent.onOpenDeepLink("http://example.com/a")
        sut.intent.onOpenDeepLink(nil)
        sut.intent.onOpenDeepLink("javascript:alert(1)")
        XCTAssertTrue(opened.isEmpty)

        sut.intent.onOpenDeepLink("https://example.com/a")
        sut.intent.onOpenDeepLink("iovapp://message/detail")
        XCTAssertEqual(opened.map(\.scheme), ["https", "iovapp"])
    }

    // MARK: - 会话失效

    func testUnauthorizedDuringRefreshRoutesLoginAndKeepsContent() {
        let sut = makeMessageSUT()
        sut.service.pageHandler = { _, _ in .success(makeMessagePage([makeMessageItem(messageId: 1)])) }
        sut.intent.viewOnAppear()
        var screens: [MyMessageRouter.ScreenType] = []
        let cancellable = sut.model.routerSubject.screen.sink { screens.append($0) }
        defer { cancellable.cancel() }

        sut.service.pageHandler = { _, _ in .failure(.unauthorized) }
        sut.intent.onRefresh()

        XCTAssertEqual(screens.count, 1)
        guard case .login = screens[0] else {
            return XCTFail("401 应跳登录页")
        }
        XCTAssertEqual(sut.model.contentState, .content)
        XCTAssertEqual(sut.model.messages.count, 1)
    }

    // MARK: - 并发 / 迟到响应（用可挂起替身）

    func testStaleResponseAfterCategorySwitchIsDiscarded() {
        let service = DeferredMessageService()
        let model = MyMessageModel()
        let intent = MyMessageIntent(model: model, service: service, loginGate: FakeMessageLoginGate(isLoggedIn: true))

        intent.viewOnAppear()
        XCTAssertEqual(service.pendingPages.count, 1)

        intent.onSelectCategory("VEHICLE")
        XCTAssertEqual(service.pendingPages.count, 2)

        // 旧分类响应迟到：不得覆盖新分类
        service.completePage(at: 0,
                             with: .success(makeMessagePage([makeMessageItem(messageId: 1)],
                                                            nextCursor: "old")))
        XCTAssertTrue(model.messages.isEmpty)

        service.completePage(at: 1,
                             with: .success(makeMessagePage([makeMessageItem(messageId: 2, categoryCode: "VEHICLE")])))
        XCTAssertEqual(model.messages.map(\.messageId), [2])
    }

    func testMarkReadGuardsDuplicateSubmitWhileBusy() {
        let service = DeferredMessageService()
        let model = MyMessageModel()
        let intent = MyMessageIntent(model: model, service: service, loginGate: FakeMessageLoginGate(isLoggedIn: true))

        intent.onMarkRead(messageId: 5)
        intent.onMarkRead(messageId: 5)

        XCTAssertEqual(service.pendingMarkRead.count, 1, "同一消息已读在途时不得重复提交")
        XCTAssertTrue(model.isBusy(5))

        service.completeMarkRead(at: 0, with: .success(()))
        XCTAssertFalse(model.isBusy(5))
    }

    func testMarkAllReadGuardsDuplicateSubmitWhileBusy() {
        let service = DeferredMessageService()
        let model = MyMessageModel()
        let intent = MyMessageIntent(model: model, service: service, loginGate: FakeMessageLoginGate(isLoggedIn: true))

        intent.onMarkAllRead()
        intent.onMarkAllRead()

        XCTAssertEqual(service.pendingMarkAllRead.count, 1)
        XCTAssertTrue(model.isMarkingAllRead)

        service.completeMarkAllRead(at: 0, with: .success(2))
        XCTAssertFalse(model.isMarkingAllRead)
    }
}

// MARK: - 可挂起替身（验证并发 / 迟到响应）

private final class DeferredMessageService: MessageServiceProtocol {

    private(set) var pendingPages: [(cursor: String?, completion: (Result<MessagePage, MessageError>) -> Void)] = []
    private(set) var pendingMarkRead: [(Int64, (Result<Void, MessageError>) -> Void)] = []
    private(set) var pendingMarkAllRead: [(String?, (Result<Int, MessageError>) -> Void)] = []

    func categories(completion: @escaping (Result<[MessageCategoryItem], MessageError>) -> Void) {
        completion(.success([]))
    }

    func page(cursor: String?,
              pageSize: Int,
              categoryCode: String?,
              completion: @escaping (Result<MessagePage, MessageError>) -> Void) {
        pendingPages.append((cursor, completion))
    }

    func unreadCount(completion: @escaping (Result<MessageUnreadCount, MessageError>) -> Void) {
        completion(.success(makeMessageUnread(total: 0, categories: [:])))
    }

    func detail(messageId: Int64, completion: @escaping (Result<MessageItem, MessageError>) -> Void) {
        completion(.success(makeMessageItem(messageId: messageId)))
    }

    func markRead(messageId: Int64, completion: @escaping (Result<Void, MessageError>) -> Void) {
        pendingMarkRead.append((messageId, completion))
    }

    func markAllRead(categoryCode: String?, completion: @escaping (Result<Int, MessageError>) -> Void) {
        pendingMarkAllRead.append((categoryCode, completion))
    }

    func delete(messageId: Int64, completion: @escaping (Result<Void, MessageError>) -> Void) {
        completion(.success(()))
    }

    func completePage(at index: Int, with result: Result<MessagePage, MessageError>) {
        pendingPages[index].completion(result)
    }

    func completeMarkRead(at index: Int, with result: Result<Void, MessageError>) {
        pendingMarkRead[index].1(result)
    }

    func completeMarkAllRead(at index: Int, with result: Result<Int, MessageError>) {
        pendingMarkAllRead[index].1(result)
    }
}
