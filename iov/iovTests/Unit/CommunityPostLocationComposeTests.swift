//
//  CommunityPostLocationComposeTests.swift
//  iovTests
//
//  Created by CR IOS-APP-DSN-CR-039 on 2026/12/23.
//

import XCTest
import Combine
@testable import iov

/// §47.6：发帖 / 编辑页地点状态（添加、清除、编辑预填、提交透传、转发不适用）。
final class CommunityPostLocationComposeTests: XCTestCase {

    private var cancellables: Set<AnyCancellable> = []

    override func tearDown() {
        cancellables.removeAll()
        super.tearDown()
    }

    // MARK: - 发帖

    func testSelectLocationUpdatesStateAndSubmitsWithLocation() {
        let service = FakeCommunityService()
        service.createPostResults = [.success(postState("post-1"))]
        let (intent, model) = makeSUT(mode: .create, service: service)

        intent.updateText("带定位正文")
        let location = sampleLocation(name: "星巴克", address: "建国路 88 号")
        intent.onSelectLocation(location)

        XCTAssertEqual(model.location, location)

        intent.submit()

        XCTAssertEqual(service.createPostCalls.count, 1)
        XCTAssertEqual(service.createPostCalls.first?.content, "带定位正文")
        XCTAssertEqual(service.createPostCalls.first?.location, location)
    }

    func testSubmitWithoutLocationSendsNil() {
        let service = FakeCommunityService()
        service.createPostResults = [.success(postState("post-1"))]
        let (intent, model) = makeSUT(mode: .create, service: service)

        intent.updateText("无定位正文")
        intent.submit()

        XCTAssertNil(model.location)
        XCTAssertEqual(service.createPostCalls.count, 1)
        XCTAssertNil(service.createPostCalls.first?.location)
    }

    func testClearLocationRemovesLocationBeforeSubmit() {
        let service = FakeCommunityService()
        service.createPostResults = [.success(postState("post-1"))]
        let (intent, model) = makeSUT(mode: .create, service: service)

        intent.updateText("正文")
        intent.onSelectLocation(sampleLocation(name: "地点", address: "地址"))
        XCTAssertNotNil(model.location)

        intent.onClearLocation()
        XCTAssertNil(model.location)

        intent.submit()
        XCTAssertNil(service.createPostCalls.first?.location, "清除后提交不得携带位置")
    }

    func testSelectInvalidLocationShowsInvalidArgumentWithoutChangingState() {
        let service = FakeCommunityService()
        let (intent, model) = makeSUT(mode: .create, service: service)
        let invalid = CommunityPostLocation(poiId: "", name: "地点", address: "地址",
                                            longitude: 200, latitude: 39.9, coordType: "GCJ-02")

        intent.onSelectLocation(invalid)

        XCTAssertNil(model.location, "无效地点不得写入状态")
        XCTAssertEqual(model.presentationError, .invalidArgument)
        XCTAssertTrue(service.createPostCalls.isEmpty, "选点阶段本地拦截，尚未提交")
    }

    func testLocationDoesNotMakeEmptyFormSubmittable() {
        let service = FakeCommunityService()
        let (intent, model) = makeSUT(mode: .create, service: service)

        intent.onSelectLocation(sampleLocation(name: "地点", address: "地址"))

        XCTAssertFalse(model.canSubmit, "位置可选，不能替代正文 / 图片")
        intent.submit()
        XCTAssertTrue(service.createPostCalls.isEmpty)
    }

    // MARK: - 编辑

    func testEditModePrefillsExistingLocation() {
        let service = FakeCommunityService()
        let existing = sampleLocation(name: "原地点", address: "原地址")
        service.detailResults = [.success(detailState("post-1", content: "原正文", location: existing))]
        let (intent, model) = makeSUT(mode: .edit(postId: "post-1"), service: service)

        intent.viewOnAppear()

        XCTAssertEqual(model.text, "原正文")
        XCTAssertEqual(model.location, existing, "编辑模式预填服务端地点")
        XCTAssertTrue(model.canSubmit)
    }

    func testEditModeCanModifyLocationBeforeSubmit() {
        let service = FakeCommunityService()
        let existing = sampleLocation(name: "原地点", address: "原地址")
        let updated = sampleLocation(name: "新地点", address: "新地址")
        service.detailResults = [.success(detailState("post-1", location: existing))]
        service.updatePostResults = [.success(postState("post-1"))]
        let (intent, model) = makeSUT(mode: .edit(postId: "post-1"), service: service)

        intent.viewOnAppear()
        intent.onSelectLocation(updated)
        intent.submit()

        XCTAssertEqual(model.location, updated)
        XCTAssertEqual(service.updatePostCalls.count, 1)
        XCTAssertEqual(service.updatePostCalls.first?.location, updated)
    }

    func testEditModeCanClearPrefilledLocationBeforeSubmit() {
        let service = FakeCommunityService()
        let existing = sampleLocation(name: "原地点", address: "原地址")
        service.detailResults = [.success(detailState("post-1", location: existing))]
        service.updatePostResults = [.success(postState("post-1"))]
        let (intent, model) = makeSUT(mode: .edit(postId: "post-1"), service: service)

        intent.viewOnAppear()
        intent.onClearLocation()
        intent.submit()

        XCTAssertNil(model.location)
        XCTAssertEqual(service.updatePostCalls.count, 1)
        XCTAssertNil(service.updatePostCalls.first?.location, "清除位置后提交不带 location")
    }

    // MARK: - 转发

    func testRepostModeIgnoresLocation() {
        let service = FakeCommunityService()
        service.detailResults = [.success(detailState("post-1", location: sampleLocation(name: "原地点", address: "原地址")))]
        service.repostResults = [.success(postState("post-2"))]
        let (intent, model) = makeSUT(mode: .repost(postId: "post-1"), service: service)

        intent.viewOnAppear()
        XCTAssertNil(model.location, "转发不预填地点")
        intent.onSelectLocation(sampleLocation(name: "地点", address: "地址"))
        XCTAssertNil(model.location, "转发不允许选择位置")

        intent.submit()
        XCTAssertEqual(service.repostCalls.count, 1)
    }

    // MARK: - Helpers

    private func makeSUT(mode: CommunityComposeMode,
                         service: FakeCommunityService) -> (CommunityComposeIntent, CommunityComposeModel) {
        let model = CommunityComposeModel(mode: mode)
        let intent = CommunityComposeIntent(model: model, mode: mode, service: service)
        return (intent, model)
    }

    private func sampleLocation(name: String, address: String) -> CommunityPostLocation {
        return CommunityPostLocation(poiId: "", name: name, address: address,
                                     longitude: 116.3975, latitude: 39.9087, coordType: "GCJ-02")
    }

    private func postState(_ postId: String,
                           content: String = "正文",
                           location: CommunityPostLocation? = nil) -> ExplorePostItemViewState {
        var dto = CommPostDTO(postId: postId, content: content, images: [])
        if let location = location {
            dto.location = CommPostLocationDTO(poiId: location.poiId,
                                               name: location.name,
                                               address: location.address,
                                               longitude: location.longitude,
                                               latitude: location.latitude,
                                               coordType: location.coordType)
        }
        return CommunityViewStateMapper.mapPost(dto)!
    }

    private func detailState(_ postId: String,
                             content: String = "正文",
                             location: CommunityPostLocation? = nil) -> CommunityPostDetailViewState {
        return CommunityPostDetailViewState(post: postState(postId, content: content, location: location),
                                            comments: [],
                                            commentTotal: 0,
                                            commentPage: 0,
                                            commentSize: 20)
    }
}
