//
//  CommunityPostLocationFlowIntegrationTests.swift
//  iovTests
//
//  Created by CR IOS-APP-DSN-CR-039 on 2026/12/23.
//

import XCTest
@testable import iov

/// §47.9：`StubURLProtocol → RealCommunityService → 发帖 / 编辑 / 详情` 带地点全链路。
final class CommunityPostLocationFlowIntegrationTests: XCTestCase {

    override func setUp() {
        super.setUp()
        AuthEnvironment.shared.sessionRepository.clearSession()
        StubURLProtocol.reset()
    }

    override func tearDown() {
        StubURLProtocol.reset()
        super.tearDown()
    }

    func testCreatePostWithLocationSendsLocationInRequest() {
        let responseLocation: [String: Any] = [
            "poiId": "",
            "name": "星巴克",
            "address": "北京市朝阳区建国路 88 号",
            "longitude": 116.3975,
            "latitude": 39.9087,
            "coordType": "GCJ-02"
        ]
        StubURLProtocol.handler = { request in
            if request.httpMethod == "POST", request.url?.path == "/api/mobile/comm/v1/post" {
                return .json(communityEnvelope(data: communityPostDTO("post-1", location: responseLocation)))
            }
            return .json(communityEnvelope(data: nil, code: "104000"))
        }

        let model = CommunityComposeModel(mode: .create)
        let intent = CommunityComposeIntent(model: model,
                                            mode: .create,
                                            service: RealCommunityService(api: makeStubbedDependencies().communityAPI))

        intent.updateText("带定位正文")
        intent.onSelectLocation(CommunityPostLocation(poiId: "", name: "星巴克",
                                                      address: "北京市朝阳区建国路 88 号",
                                                      longitude: 116.3975, latitude: 39.9087,
                                                      coordType: "GCJ-02"))
        intent.submit()

        waitUntil("发帖成功") { model.toast == .submittedPending }

        let requests = composeRequests()
        XCTAssertEqual(requests.count, 1)
        XCTAssertEqual(requests.first?.httpMethod, "POST")
        XCTAssertEqual(requests.first?.url?.path, "/api/mobile/comm/v1/post")
        let locationBody = requestBody(requests.first)?["location"] as? [String: Any]
        XCTAssertEqual(locationBody?["poiId"] as? String, "")
        XCTAssertEqual(locationBody?["name"] as? String, "星巴克")
        XCTAssertEqual(locationBody?["address"] as? String, "北京市朝阳区建国路 88 号")
        XCTAssertEqual(locationBody?["coordType"] as? String, "GCJ-02")
    }

    func testEditFlowPrefillsExistingLocationAndSubmitsModified() {
        let existingLocation: [String: Any] = [
            "poiId": "",
            "name": "原地点",
            "address": "原地址",
            "longitude": 116.3975,
            "latitude": 39.9087,
            "coordType": "GCJ-02"
        ]
        let updatedLocation: [String: Any] = [
            "poiId": "",
            "name": "新地点",
            "address": "新地址",
            "longitude": 116.41,
            "latitude": 39.92,
            "coordType": "GCJ-02"
        ]
        StubURLProtocol.handler = { request in
            let path = request.url?.path ?? ""
            if request.httpMethod == "GET", path == "/api/mobile/comm/v1/post/post-1" {
                return .json(communityEnvelope(data: [
                    "post": communityPostDTO("post-1", content: "原正文", location: existingLocation),
                    "comments": communityPage([], total: 0, page: 0, size: 20)
                ]))
            }
            if request.httpMethod == "PUT", path == "/api/mobile/comm/v1/post/post-1" {
                return .json(communityEnvelope(data: communityPostDTO("post-1",
                                                                       content: "更新正文",
                                                                       location: updatedLocation)))
            }
            return .json(communityEnvelope(data: nil, code: "104000"))
        }

        let model = CommunityComposeModel(mode: .edit(postId: "post-1"))
        let intent = CommunityComposeIntent(model: model,
                                            mode: .edit(postId: "post-1"),
                                            service: RealCommunityService(api: makeStubbedDependencies().communityAPI))

        intent.viewOnAppear()
        waitUntil("预填完成") { model.location != nil && model.text == "原正文" }
        XCTAssertEqual(model.location?.name, "原地点")
        XCTAssertEqual(model.location?.address, "原地址")

        intent.updateText("更新正文")
        intent.onSelectLocation(CommunityPostLocation(poiId: "", name: "新地点", address: "新地址",
                                                      longitude: 116.41, latitude: 39.92,
                                                      coordType: "GCJ-02"))
        intent.submit()
        waitUntil("更新成功") { model.toast == .updatedPending }

        let requests = composeRequests()
        XCTAssertEqual(requests.map { $0.httpMethod }, ["GET", "PUT"])
        let locationBody = requestBody(requests[1])?["location"] as? [String: Any]
        XCTAssertEqual(locationBody?["name"] as? String, "新地点")
        XCTAssertEqual(locationBody?["address"] as? String, "新地址")
    }

    func testEditFlowClearLocationSubmitsWithoutLocation() {
        let existingLocation: [String: Any] = [
            "poiId": "",
            "name": "原地点",
            "address": "原地址",
            "longitude": 116.3975,
            "latitude": 39.9087,
            "coordType": "GCJ-02"
        ]
        StubURLProtocol.handler = { request in
            let path = request.url?.path ?? ""
            if request.httpMethod == "GET", path == "/api/mobile/comm/v1/post/post-1" {
                return .json(communityEnvelope(data: [
                    "post": communityPostDTO("post-1", content: "原正文", location: existingLocation),
                    "comments": communityPage([], total: 0, page: 0, size: 20)
                ]))
            }
            if request.httpMethod == "PUT", path == "/api/mobile/comm/v1/post/post-1" {
                return .json(communityEnvelope(data: communityPostDTO("post-1", content: "原正文")))
            }
            return .json(communityEnvelope(data: nil, code: "104000"))
        }

        let model = CommunityComposeModel(mode: .edit(postId: "post-1"))
        let intent = CommunityComposeIntent(model: model,
                                            mode: .edit(postId: "post-1"),
                                            service: RealCommunityService(api: makeStubbedDependencies().communityAPI))

        intent.viewOnAppear()
        waitUntil("预填完成") { model.location != nil }

        intent.onClearLocation()
        intent.submit()
        waitUntil("更新成功") { model.toast == .updatedPending }

        let requests = composeRequests()
        XCTAssertEqual(requests.map { $0.httpMethod }, ["GET", "PUT"])
        XCTAssertNil(requestBody(requests[1])?["location"], "清除位置后请求不得带 location（服务端清空）")
    }

    func testPostDetailLoadMapsServerLocationIntoState() {
        let location: [String: Any] = [
            "poiId": "poi-9",
            "name": "星巴克",
            "address": "建国路 88 号",
            "longitude": "116.3975",
            "latitude": "39.9087",
            "coordType": "GCJ-02"
        ]
        StubURLProtocol.handler = { request in
            let path = request.url?.path ?? ""
            if request.httpMethod == "GET", path == "/api/mobile/comm/v1/post/post-9" {
                return .json(communityEnvelope(data: [
                    "post": communityPostDTO("post-9", location: location),
                    "comments": communityPage([], total: 0, page: 0, size: 20)
                ]))
            }
            return .json(communityEnvelope(data: nil, code: "104000"))
        }

        let service = RealCommunityService(api: makeStubbedDependencies().communityAPI)
        let expectation = expectation(description: "post detail")
        var detail: CommunityPostDetailViewState?
        service.loadPostDetail(postId: "post-9") { result in
            if case let .success(value) = result { detail = value }
            expectation.fulfill()
        }
        wait(for: [expectation], timeout: 3)

        let post = detail?.post
        XCTAssertEqual(post?.location?.name, "星巴克")
        XCTAssertEqual(post?.location?.address, "建国路 88 号")
        XCTAssertEqual(post?.location?.longitude ?? 0, 116.3975, accuracy: 0.000001)
        XCTAssertEqual(post?.location?.latitude ?? 0, 39.9087, accuracy: 0.000001)
        XCTAssertEqual(post?.location?.coordType, "GCJ-02")
        XCTAssertTrue(post?.location?.hasValidCoordinate ?? false)
    }

    // MARK: - Helpers

    private func composeRequests() -> [URLRequest] {
        return StubURLProtocol.requests.filter { request in
            let path = request.url?.path ?? ""
            return path.hasPrefix("/api/mobile/comm/v1")
        }
    }

    private func requestBody(_ request: URLRequest?) -> [String: Any]? {
        guard let request = request else { return nil }
        if let body = request.httpBody {
            return try? JSONSerialization.jsonObject(with: body) as? [String: Any]
        }
        guard let stream = request.httpBodyStream else { return nil }
        stream.open()
        defer { stream.close() }
        var data = Data()
        let bufferSize = 1024
        let buffer = UnsafeMutablePointer<UInt8>.allocate(capacity: bufferSize)
        defer { buffer.deallocate() }
        while stream.hasBytesAvailable {
            let read = stream.read(buffer, maxLength: bufferSize)
            if read <= 0 { break }
            data.append(buffer, count: read)
        }
        return try? JSONSerialization.jsonObject(with: data) as? [String: Any]
    }

    private func waitUntil(_ description: String,
                           timeout: TimeInterval = 5,
                           condition: @escaping () -> Bool) {
        let exp = expectation(description: description)
        let deadline = Date().addingTimeInterval(timeout)

        func poll() {
            if condition() || Date() > deadline {
                exp.fulfill()
                return
            }
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.02, execute: poll)
        }
        poll()
        wait(for: [exp], timeout: timeout + 1)
    }
}
