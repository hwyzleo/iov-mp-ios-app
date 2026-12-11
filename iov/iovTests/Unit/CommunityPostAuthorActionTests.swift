//
//  CommunityPostAuthorActionTests.swift
//  iovTests
//
//  Created by CR IOS-APP-DSN-CR-032 on 2026/12/11.
//

import XCTest
import Combine
@testable import iov

/// §40.5 / §40.7 / §40.9：作者本人判定、详情页编辑 / 删除 / 转发入口与返回后刷新。
final class CommunityPostAuthorActionTests: XCTestCase {

    private var cancellables: Set<AnyCancellable> = []

    override func tearDown() {
        cancellables.removeAll()
        super.tearDown()
    }

    // MARK: - 作者本人判定

    func testAuthorRuleMatrix() {
        XCTAssertTrue(CommunityAuthorRule.isAuthor(postUserId: "u-1", currentUserId: "u-1"))
        XCTAssertTrue(CommunityAuthorRule.isAuthor(postUserId: "  u-1  ", currentUserId: " u-1 "), "去空白后相等即本人")
        XCTAssertFalse(CommunityAuthorRule.isAuthor(postUserId: "u-1", currentUserId: "u-2"))
        XCTAssertFalse(CommunityAuthorRule.isAuthor(postUserId: nil, currentUserId: "u-1"), "作者缺失不回退")
        XCTAssertFalse(CommunityAuthorRule.isAuthor(postUserId: "u-1", currentUserId: nil), "未登录不得判为本人")
        XCTAssertFalse(CommunityAuthorRule.isAuthor(postUserId: "", currentUserId: ""))
        XCTAssertFalse(CommunityAuthorRule.isAuthor(postUserId: "   ", currentUserId: "u-1"))
    }

    // MARK: - 详情页入口

    func testTapEditRoutesAndMarksRefresh() {
        let service = FakeCommunityService()
        service.detailResults = [.success(communityDetailState("post-1"))]
        let (intent, model) = makeSUT(service: service)
        intent.viewOnAppear()
        XCTAssertEqual(service.detailCalls.count, 1)

        let expectation = expectation(description: "edit route")
        var screen: CommunityPostRouter.ScreenType?
        model.routerSubject.screen
            .sink { screen = $0; expectation.fulfill() }
            .store(in: &cancellables)

        intent.onTapEdit()

        wait(for: [expectation], timeout: 2)
        XCTAssertEqual(screen, .edit(postId: "post-1"))
        XCTAssertTrue(model.needsRefreshAfterCompose)
    }

    func testTapRepostRoutesAndMarksRefresh() {
        let service = FakeCommunityService()
        service.detailResults = [.success(communityDetailState("post-1"))]
        let (intent, model) = makeSUT(service: service)
        intent.viewOnAppear()

        let expectation = expectation(description: "repost route")
        var screen: CommunityPostRouter.ScreenType?
        model.routerSubject.screen
            .sink { screen = $0; expectation.fulfill() }
            .store(in: &cancellables)

        intent.onTapRepost()

        wait(for: [expectation], timeout: 2)
        XCTAssertEqual(screen, .repost(postId: "post-1"))
        XCTAssertTrue(model.needsRefreshAfterCompose)
    }

    func testReturningFromComposeReloadsDetailOnce() {
        let service = FakeCommunityService()
        service.detailResults = [.success(communityDetailState("post-1")),
                                 .success(communityDetailState("post-1"))]
        let (intent, model) = makeSUT(service: service)
        intent.viewOnAppear()
        intent.onTapEdit()

        // 返回详情页：onAppear 再次触发
        intent.viewOnAppear()

        XCTAssertEqual(service.detailCalls.count, 2, "编辑 / 转发返回后必须重载一次（帖子重新进入待审核）")
        XCTAssertFalse(model.needsRefreshAfterCompose)

        // 再次出现不应重复请求
        intent.viewOnAppear()
        XCTAssertEqual(service.detailCalls.count, 2)
    }

    // MARK: - 删除

    func testDeletePostSuccessMarksDeleted() {
        let service = FakeCommunityService()
        service.detailResults = [.success(communityDetailState("post-1"))]
        service.deletePostResults = [.success(())]
        let (intent, model) = makeSUT(service: service)
        intent.viewOnAppear()

        intent.deletePost()

        XCTAssertEqual(service.deletePostCalls, ["post-1"])
        XCTAssertTrue(model.didDeletePost)
        XCTAssertFalse(model.isDeletingPost)
    }

    func testDeletePostFailureKeepsPageAndShowsError() {
        let service = FakeCommunityService()
        service.detailResults = [.success(communityDetailState("post-1"))]
        service.deletePostResults = [.failure(.forbidden)]
        let (intent, model) = makeSUT(service: service)
        intent.viewOnAppear()

        intent.deletePost()

        XCTAssertFalse(model.didDeletePost)
        XCTAssertFalse(model.isDeletingPost)
        XCTAssertEqual(model.presentationError, .forbidden)
        XCTAssertNotNil(model.detail, "失败保留详情")
    }

    func testDeletePostIsNotDuplicatedWhileDeleting() {
        let service = FakeCommunityService()
        service.detailResults = [.success(communityDetailState("post-1"))]
        let (intent, model) = makeSUT(service: service)
        intent.viewOnAppear()
        model.beginDeletePost()

        intent.deletePost()

        XCTAssertTrue(service.deletePostCalls.isEmpty, "删除中不得重复提交")
    }

    // MARK: - 路由登记

    func testPostRouterRegistersComposeScreens() throws {
        let source = try String(contentsOfFile: sourcePath("iov/Module/Community/Sub/Post/Router/CommunityPostRouter.swift"),
                                encoding: .utf8)
        XCTAssertTrue(source.contains("case edit(postId: String)"))
        XCTAssertTrue(source.contains("case repost(postId: String)"))
        XCTAssertTrue(source.contains("CommunityComposeView.build(mode: .edit(postId: postId))"))
        XCTAssertTrue(source.contains("CommunityComposeView.build(mode: .repost(postId: postId))"))
    }

    func testCommunityRouterRegistersComposeScreen() throws {
        let source = try String(contentsOfFile: sourcePath("iov/Module/Community/Router/CommunityRouter.swift"),
                                encoding: .utf8)
        XCTAssertTrue(source.contains("case compose"))
        XCTAssertTrue(source.contains("CommunityComposeView.build(mode: .create)"))
    }

    // MARK: - Helpers

    private func makeSUT(service: FakeCommunityService) -> (CommunityPostIntent, CommunityPostModel) {
        let model = CommunityPostModel()
        let intent = CommunityPostIntent(model: model, postId: "post-1", service: service)
        return (intent, model)
    }

    private func sourcePath(_ relative: String) -> String {
        let root = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent() // iovTests/Unit
            .deletingLastPathComponent() // iovTests
            .deletingLastPathComponent() // repo root
        return root.appendingPathComponent(relative).path
    }
}
