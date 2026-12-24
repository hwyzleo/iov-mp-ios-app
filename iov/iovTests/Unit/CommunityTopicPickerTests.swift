//
//  CommunityTopicPickerTests.swift
//  iovTests
//
//  Created by CR IOS-APP-DSN-CR-040 on 2026/12/23.
//

import XCTest
import Combine
@testable import iov

/// §48.4 / §48.6 / §48.7：Compose MVI 的话题选择状态机（分页、去重、空态 / 错误态、迟到响应、光标插入、模式显隐）。
final class CommunityTopicPickerTests: XCTestCase {

    private var cancellables: Set<AnyCancellable> = []

    override func tearDown() {
        cancellables.removeAll()
        super.tearDown()
    }

    // MARK: - 入口与首屏

    func testOpenPickerLoadsFirstPageWithDefaultPageSize() {
        let service = FakeCommunityService()
        service.topicsResults = [.success(communityTopicPage([
            communityTopicViewState("t-1", name: "汽车", postCount: 12, top: true),
            communityTopicViewState("t-2", name: "自驾", postCount: 0)
        ], total: 2, page: 0, size: 20, hasMore: false))]
        let (intent, model) = makeSUT(mode: .create, service: service)

        intent.onOpenTopicPicker()

        XCTAssertTrue(model.showsTopicPicker)
        XCTAssertEqual(service.topicsCalls, [.init(page: 0, size: 20)])
        XCTAssertEqual(model.topicsState, .content)
        XCTAssertEqual(model.topics.map { $0.topicId }, ["t-1", "t-2"])
        XCTAssertEqual(model.topics.first?.top, true)
        XCTAssertFalse(model.topicsHasMore)
        XCTAssertNil(model.topicsLoadMoreError)
    }

    func testOpenPickerEmptyState() {
        let service = FakeCommunityService()
        service.topicsResults = [.success(communityTopicPage([], total: 0, page: 0, size: 20, hasMore: false))]
        let (intent, model) = makeSUT(mode: .create, service: service)

        intent.onOpenTopicPicker()

        XCTAssertEqual(model.topicsState, .empty)
        XCTAssertTrue(model.topics.isEmpty)
    }

    func testOpenPickerErrorStateAndRetry() {
        let service = FakeCommunityService()
        service.topicsResults = [
            .failure(.network),
            .success(communityTopicPage([communityTopicViewState("t-1", name: "汽车")], total: 1, page: 0, size: 20, hasMore: false))
        ]
        let (intent, model) = makeSUT(mode: .create, service: service)

        intent.onOpenTopicPicker()
        XCTAssertEqual(model.topicsState, .error(.network))
        XCTAssertTrue(model.showsTopicPicker, "选择器保持展示，可重试")

        intent.onRetryTopics()
        XCTAssertEqual(service.topicsCalls.count, 2)
        XCTAssertEqual(service.topicsCalls.last, .init(page: 0, size: 20))
        XCTAssertEqual(model.topicsState, .content)
        XCTAssertEqual(model.topics.map { $0.name }, ["汽车"])
    }

    // MARK: - 分页

    func testLoadMoreAppendsDeduplicatedAndFollowsHasMore() {
        let service = FakeCommunityService()
        let firstPage = (0..<20).map { communityTopicViewState("t-\($0)", name: "话题\($0)") }
        service.topicsResults = [
            .success(communityTopicPage(firstPage, total: 25, page: 0, size: 20, hasMore: true)),
            .success(communityTopicPage([
                communityTopicViewState("t-19", name: "话题19"),
                communityTopicViewState("t-20", name: "话题20")
            ], total: 25, page: 1, size: 20, hasMore: false))
        ]
        let (intent, model) = makeSUT(mode: .create, service: service)

        intent.onOpenTopicPicker()
        XCTAssertTrue(model.topicsHasMore)
        intent.onLoadMoreTopics()

        XCTAssertEqual(service.topicsCalls, [.init(page: 0, size: 20), .init(page: 1, size: 20)])
        XCTAssertEqual(model.topics.count, 21, "按 topicId 去重（t-19 不重复）")
        XCTAssertEqual(model.topics.last?.topicId, "t-20")
        XCTAssertFalse(model.topicsHasMore)

        intent.onLoadMoreTopics()
        XCTAssertEqual(service.topicsCalls.count, 2, "hasMore=false 时零请求")
    }

    func testLoadMoreDoesNothingWhenNotOpened() {
        let service = FakeCommunityService()
        let (intent, _) = makeSUT(mode: .create, service: service)

        intent.onLoadMoreTopics()

        XCTAssertTrue(service.topicsCalls.isEmpty)
    }

    func testLoadMoreIsNotDuplicatedWhileInFlight() {
        let service = FakeCommunityService()
        let firstPage = [communityTopicViewState("t-1", name: "汽车")]
        service.topicsResults = [
            .success(communityTopicPage(firstPage, total: 2, page: 0, size: 20, hasMore: true))
        ]
        let (intent, model) = makeSUT(mode: .create, service: service)
        intent.onOpenTopicPicker()

        service.defersTopicsCompletion = true
        service.topicsResults = [.success(communityTopicPage([communityTopicViewState("t-2", name: "自驾")],
                                                             total: 2, page: 1, size: 20, hasMore: false))]
        intent.onLoadMoreTopics()
        XCTAssertTrue(model.isLoadingMoreTopics)
        intent.onLoadMoreTopics()
        intent.onLoadMoreTopics()
        XCTAssertEqual(service.topicsCalls.count, 2, "加载中重复触发零请求")

        service.flushTopics()
        XCTAssertFalse(model.isLoadingMoreTopics)
        XCTAssertEqual(model.topics.map { $0.topicId }, ["t-1", "t-2"])
    }

    func testLoadMoreFailureIsNonBlockingAndRetryable() {
        let service = FakeCommunityService()
        service.topicsResults = [
            .success(communityTopicPage([communityTopicViewState("t-1", name: "汽车")], total: 2, page: 0, size: 20, hasMore: true)),
            .failure(.serviceUnavailable),
            .success(communityTopicPage([communityTopicViewState("t-2", name: "自驾")], total: 2, page: 1, size: 20, hasMore: false))
        ]
        let (intent, model) = makeSUT(mode: .create, service: service)

        intent.onOpenTopicPicker()
        intent.onLoadMoreTopics()
        XCTAssertEqual(model.topicsLoadMoreError, .serviceUnavailable)
        XCTAssertEqual(model.topics.map { $0.topicId }, ["t-1"], "失败保留已加载条目")
        XCTAssertEqual(model.topicsState, .content)

        intent.onLoadMoreTopics()
        XCTAssertNil(model.topicsLoadMoreError)
        XCTAssertEqual(model.topics.map { $0.topicId }, ["t-1", "t-2"])
    }

    // MARK: - 迟到响应

    func testStaleTopicsResponseIsDiscardedByGeneration() {
        let service = FakeCommunityService()
        service.defersTopicsCompletion = true
        service.topicsResults = [
            .success(communityTopicPage([communityTopicViewState("old", name: "旧话题")], total: 1, page: 0, size: 20, hasMore: false)),
            .success(communityTopicPage([communityTopicViewState("new", name: "新话题")], total: 1, page: 0, size: 20, hasMore: false))
        ]
        let (intent, model) = makeSUT(mode: .create, service: service)

        intent.onOpenTopicPicker()
        intent.onDismissTopicPicker()
        intent.onOpenTopicPicker()
        XCTAssertEqual(service.pendingTopics.count, 2)

        service.flushTopics(at: 0)
        XCTAssertEqual(model.topicsState, .loading, "旧代次响应被丢弃，不覆盖新请求")
        XCTAssertTrue(model.topics.isEmpty)

        service.flushTopics(at: 0)
        XCTAssertEqual(model.topicsState, .content)
        XCTAssertEqual(model.topics.map { $0.topicId }, ["new"])
    }

    func testLateResponseAfterDismissIsDiscarded() {
        let service = FakeCommunityService()
        service.defersTopicsCompletion = true
        service.topicsResults = [
            .success(communityTopicPage([communityTopicViewState("t-1", name: "汽车")], total: 1, page: 0, size: 20, hasMore: false))
        ]
        let (intent, model) = makeSUT(mode: .create, service: service)

        intent.onOpenTopicPicker()
        intent.onDismissTopicPicker()
        service.flushTopics()

        XCTAssertFalse(model.showsTopicPicker)
        XCTAssertTrue(model.topics.isEmpty, "关闭后的迟到响应不得写入")
    }

    // MARK: - 选择话题与光标插入

    func testSelectTopicInsertsAtCursorAndClosesPicker() {
        let service = FakeCommunityService()
        service.topicsResults = [.success(communityTopicPage([communityTopicViewState("t-1", name: "汽车")],
                                                             total: 1, page: 0, size: 20, hasMore: false))]
        let (intent, model) = makeSUT(mode: .create, service: service)

        intent.updateText("今天聊聊")
        intent.onUpdateCursorOffset(2)
        intent.onOpenTopicPicker()
        intent.onSelectTopic(communityTopicViewState("t-1", name: "汽车"))

        XCTAssertEqual(model.text, "今天#汽车#聊聊")
        XCTAssertEqual(model.cursorOffset, 2 + "#汽车#".utf16.count, "光标移到插入内容之后")
        XCTAssertFalse(model.showsTopicPicker, "选中后关闭选择器")
        XCTAssertNil(model.topicInsertionFailure)
    }

    func testInsertedTopicMakesTopicMarkedAdded() {
        let (intent, model) = makeSUT(mode: .create, service: FakeCommunityService())

        intent.updateText("正文")
        intent.onUpdateCursorOffset(2)
        intent.onSelectTopic(communityTopicViewState("t-1", name: "汽车"))

        XCTAssertTrue(model.isTopicAdded("汽车"))
        XCTAssertFalse(model.isTopicAdded("自驾"))

        // 再次选择同名话题：已添加本地拦截，正文不变
        intent.onSelectTopic(communityTopicViewState("t-1", name: "汽车"))
        XCTAssertEqual(model.text, "正文#汽车#")
        XCTAssertEqual(model.topicInsertionFailure, .alreadyAdded)
    }

    func testSelectAlreadyAddedTopicIsBlocked() {
        let (intent, model) = makeSUT(mode: .create, service: FakeCommunityService())
        intent.updateText("正文 #汽车#")

        intent.onSelectTopic(communityTopicViewState("t-1", name: "汽车"))

        XCTAssertEqual(model.text, "正文 #汽车#")
        XCTAssertEqual(model.topicInsertionFailure, .alreadyAdded)
    }

    func testSelectTopicOverLimitIsBlockedLocally() {
        let (intent, model) = makeSUT(mode: .create, service: FakeCommunityService())
        intent.updateText(String(repeating: "字", count: 497))
        intent.onUpdateCursorOffset(0)

        intent.onSelectTopic(communityTopicViewState("t-1", name: "汽车"))

        XCTAssertEqual(model.text.count, 497, "超限时正文不变")
        XCTAssertEqual(model.topicInsertionFailure, .tooLong)

        intent.onDismissTopicInsertionFailure()
        XCTAssertNil(model.topicInsertionFailure)
    }

    func testCursorOffsetIsClampedToTextLength() {
        let (intent, model) = makeSUT(mode: .create, service: FakeCommunityService())
        intent.updateText("正文")
        intent.onUpdateCursorOffset(99)
        XCTAssertEqual(model.cursorOffset, 2)

        intent.onUpdateCursorOffset(-5)
        XCTAssertEqual(model.cursorOffset, 0)

        intent.updateText("")
        XCTAssertEqual(model.cursorOffset, 0, "正文变短时光标不悬空")
    }

    // MARK: - 提交透传

    func testSubmittedContentCarriesInsertedTopic() {
        let service = FakeCommunityService()
        service.createPostResults = [.success(communityPostState("post-1"))]
        let (intent, model) = makeSUT(mode: .create, service: service)

        intent.updateText("今天聊聊")
        intent.onUpdateCursorOffset(2)
        intent.onSelectTopic(communityTopicViewState("t-1", name: "汽车"))
        intent.submit()

        XCTAssertEqual(service.createPostCalls.count, 1)
        XCTAssertEqual(service.createPostCalls.first?.content, "今天#汽车#聊聊")
        XCTAssertEqual(model.toast, .submittedPending)
    }

    func testEditModeUsesPrefilledTextAndInsertsTopic() {
        let service = FakeCommunityService()
        let post = CommunityViewStateMapper.mapPost(CommPostDTO(postId: "post-1", userId: "u-1", content: "原文#已有#"))!
        service.detailResults = [.success(CommunityPostDetailViewState(post: post, comments: [],
                                                                       commentTotal: 0, commentPage: 0, commentSize: 20))]
        service.updatePostResults = [.success(communityPostState("post-1"))]
        let (intent, model) = makeSUT(mode: .edit(postId: "post-1"), service: service)

        intent.viewOnAppear()
        XCTAssertEqual(model.text, "原文#已有#")
        XCTAssertTrue(model.isTopicAdded("已有"))
        XCTAssertTrue(model.mode.allowsTopics)

        intent.onUpdateCursorOffset(0)
        intent.onSelectTopic(communityTopicViewState("t-2", name: "新话题"))
        XCTAssertEqual(model.text, "#新话题#原文#已有#")

        intent.submit()
        XCTAssertEqual(service.updatePostCalls.first?.content, "#新话题#原文#已有#")
    }

    // MARK: - 模式显隐

    func testCreateAndEditAllowTopicsButRepostDoesNot() {
        XCTAssertTrue(CommunityComposeMode.create.allowsTopics)
        XCTAssertTrue(CommunityComposeMode.edit(postId: "p").allowsTopics)
        XCTAssertFalse(CommunityComposeMode.repost(postId: "p").allowsTopics)
        XCTAssertFalse(CommunityComposeMode.repost(postId: "p").allowsLocation, "对齐位置能力")
    }

    func testRepostModeDoesNotOpenPickerOrRequestTopics() {
        let service = FakeCommunityService()
        service.detailResults = [.success(communityDetailState("post-1"))]
        let (intent, model) = makeSUT(mode: .repost(postId: "post-1"), service: service)
        intent.viewOnAppear()

        intent.onOpenTopicPicker()
        intent.onSelectTopic(communityTopicViewState("t-1", name: "汽车"))

        XCTAssertFalse(model.showsTopicPicker)
        XCTAssertTrue(service.topicsCalls.isEmpty, "转发模式零话题请求")
        XCTAssertEqual(model.text, "")
        XCTAssertNil(model.topicInsertionFailure, "转发不响应话题选择")
    }

    // MARK: - Helpers

    private func makeSUT(mode: CommunityComposeMode,
                         service: FakeCommunityService) -> (CommunityComposeIntent, CommunityComposeModel) {
        let model = CommunityComposeModel(mode: mode)
        let intent = CommunityComposeIntent(model: model, mode: mode, service: service)
        return (intent, model)
    }
}
