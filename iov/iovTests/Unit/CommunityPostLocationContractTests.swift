//
//  CommunityPostLocationContractTests.swift
//  iovTests
//
//  Created by CR IOS-APP-DSN-CR-039 on 2026/12/23.
//

import XCTest
@testable import iov

/// §47.3 / §47.4 / §47.9：发帖 / 编辑带地点请求契约、本地校验与错误映射。
final class CommunityPostLocationContractTests: XCTestCase {

    private var service: RealCommunityService!

    override func setUp() {
        super.setUp()
        AuthEnvironment.shared.sessionRepository.clearSession()
        StubURLProtocol.reset()
        service = RealCommunityService(api: makeStubbedDependencies().communityAPI)
    }

    override func tearDown() {
        StubURLProtocol.reset()
        service = nil
        super.tearDown()
    }

    // MARK: - 发帖

    func testCreatePostWithLocationSendsLocationInBody() {
        StubURLProtocol.handler = { _ in .json(communityEnvelope(data: communityPostDTO("post-1"))) }

        let location = sampleLocation(name: "星巴克", address: "北京市朝阳区建国路 88 号")
        let post = waitCreatePost(content: "正文", images: [], location: location)

        XCTAssertNotNil(post)
        let request = StubURLProtocol.requests.first
        XCTAssertEqual(request?.httpMethod, "POST")
        XCTAssertEqual(request?.url?.path, "/api/mobile/comm/v1/post")
        let body = requestBody(request)
        let locationBody = body?["location"] as? [String: Any]
        XCTAssertEqual(locationBody?["poiId"] as? String, "", "MapKit 无原生 poiId，提交空串")
        XCTAssertEqual(locationBody?["name"] as? String, "星巴克")
        XCTAssertEqual(locationBody?["address"] as? String, "北京市朝阳区建国路 88 号")
        XCTAssertEqual((locationBody?["longitude"] as? NSNumber)?.doubleValue ?? 0, 116.3975, accuracy: 0.000001)
        XCTAssertEqual((locationBody?["latitude"] as? NSNumber)?.doubleValue ?? 0, 39.9087, accuracy: 0.000001)
        XCTAssertEqual(locationBody?["coordType"] as? String, "GCJ-02")
    }

    func testCreatePostWithoutLocationOmitsLocationKey() {
        StubURLProtocol.handler = { _ in .json(communityEnvelope(data: communityPostDTO("post-1"))) }

        _ = waitCreatePost(content: "正文", images: ["https://cdn/a.jpg"], location: nil)

        let body = requestBody(StubURLProtocol.requests.first)
        XCTAssertNil(body?["location"], "未定位不得编码 location 字段")
        XCTAssertEqual(body?["content"] as? String, "正文")
    }

    func testCreatePostAllBlankLocationTreatedAsUnlocated() {
        StubURLProtocol.handler = { _ in .json(communityEnvelope(data: communityPostDTO("post-1"))) }
        let blank = CommunityPostLocation(poiId: "  ", name: " ", address: "\n")

        _ = waitCreatePost(content: "正文", images: [], location: blank)

        let body = requestBody(StubURLProtocol.requests.first)
        XCTAssertNil(body?["location"], "全空地点等价未定位，不发送 location")
    }

    func testCreatePostTrimsLocationWhitespaceAndKeepsEmptyPoiId() {
        StubURLProtocol.handler = { _ in .json(communityEnvelope(data: communityPostDTO("post-1"))) }
        let raw = CommunityPostLocation(poiId: "  ", name: "  地点  ", address: "  地址  ",
                                        longitude: 116.4, latitude: 39.9, coordType: " GCJ-02 ")

        _ = waitCreatePost(content: "正文", images: [], location: raw)

        let locationBody = requestBody(StubURLProtocol.requests.first)?["location"] as? [String: Any]
        XCTAssertEqual(locationBody?["poiId"] as? String, "")
        XCTAssertEqual(locationBody?["name"] as? String, "地点")
        XCTAssertEqual(locationBody?["address"] as? String, "地址")
        XCTAssertEqual(locationBody?["coordType"] as? String, "GCJ-02")
    }

    // MARK: - 编辑

    func testUpdatePostWithLocationSendsPutAndBodyLocation() {
        StubURLProtocol.handler = { _ in .json(communityEnvelope(data: communityPostDTO("post-1"))) }

        let location = sampleLocation(name: "新地点", address: "新地址")
        let post = waitUpdatePost(postId: "post-1", content: "更新正文", images: [], location: location)

        XCTAssertEqual(post?.postId, "post-1")
        let request = StubURLProtocol.requests.first
        XCTAssertEqual(request?.httpMethod, "PUT")
        XCTAssertEqual(request?.url?.path, "/api/mobile/comm/v1/post/post-1")
        let locationBody = requestBody(request)?["location"] as? [String: Any]
        XCTAssertEqual(locationBody?["name"] as? String, "新地点")
        XCTAssertEqual(locationBody?["address"] as? String, "新地址")
    }

    func testUpdatePostWithoutLocationClearsLocation() {
        StubURLProtocol.handler = { _ in .json(communityEnvelope(data: communityPostDTO("post-1"))) }

        _ = waitUpdatePost(postId: "post-1", content: "更新正文", images: [], location: nil)

        let body = requestBody(StubURLProtocol.requests.first)
        XCTAssertNil(body?["location"], "清除位置后不得携带 location（服务端按全空清空）")
    }

    // MARK: - 本地拦截

    func testCreatePostRejectsInvalidLocationLocally() {
        StubURLProtocol.handler = { _ in .json(communityEnvelope(data: communityPostDTO("post-1"))) }

        let invalidLocation = CommunityPostLocation(poiId: "", name: "地点", address: "地址",
                                                    longitude: 200, latitude: 39.9, coordType: "GCJ-02")
        XCTAssertEqual(waitCreatePostFailure(content: "正文", images: [], location: invalidLocation),
                       .invalidArgument)
        XCTAssertTrue(StubURLProtocol.requests.isEmpty, "非法地点本地拦截，不发请求")
    }

    func testUpdatePostRejectsInvalidCoordTypeLocally() {
        StubURLProtocol.handler = { _ in .json(communityEnvelope(data: communityPostDTO("post-1"))) }

        let invalidLocation = CommunityPostLocation(poiId: "", name: "地点", address: "地址",
                                                    longitude: 116.4, latitude: 39.9, coordType: "FOO")
        XCTAssertEqual(waitUpdatePostFailure(postId: "post-1", content: "正文", images: [],
                                             location: invalidLocation),
                       .invalidArgument)
        XCTAssertTrue(StubURLProtocol.requests.isEmpty)
    }

    // MARK: - 错误映射

    func testServerContentTooLongAndInvalidArgumentMapToInvalidArgument() {
        StubURLProtocol.handler = { _ in .json(communityEnvelope(data: nil, code: "104003")) }
        let location = sampleLocation(name: "地点", address: "地址")
        XCTAssertEqual(waitCreatePostFailure(content: "正文", images: [], location: location),
                       .invalidArgument, "104003 内容超长 → invalidArgument")

        StubURLProtocol.reset()
        StubURLProtocol.handler = { _ in .json(communityEnvelope(data: nil, code: "104011")) }
        XCTAssertEqual(waitUpdatePostFailure(postId: "post-1", content: "正文", images: [],
                                             location: location),
                       .invalidArgument, "104011 非法参数 → invalidArgument")
    }

    // MARK: - 响应地点映射

    func testResponseLocationIsMappedIntoPostState() throws {
        let responseLocation: [String: Any] = [
            "poiId": "",
            "name": "星巴克",
            "address": "北京市朝阳区建国路 88 号",
            "longitude": "116.3975",
            "latitude": "39.9087",
            "coordType": "GCJ-02"
        ]
        StubURLProtocol.handler = { _ in
            .json(communityEnvelope(data: communityPostDTO("post-1", location: responseLocation)))
        }

        let post = try XCTUnwrap(waitCreatePost(content: "正文", images: [], location: nil))
        let location = try XCTUnwrap(post.location)
        XCTAssertEqual(location.name, "星巴克")
        XCTAssertEqual(location.address, "北京市朝阳区建国路 88 号")
        XCTAssertEqual(try XCTUnwrap(location.longitude), 116.3975, accuracy: 0.000001)
        XCTAssertEqual(try XCTUnwrap(location.latitude), 39.9087, accuracy: 0.000001)
        XCTAssertEqual(location.coordType, "GCJ-02")
        XCTAssertTrue(location.hasValidCoordinate)
    }

    // MARK: - Helpers

    private func sampleLocation(name: String, address: String) -> CommunityPostLocation {
        return CommunityPostLocation(poiId: "", name: name, address: address,
                                     longitude: 116.3975, latitude: 39.9087, coordType: "GCJ-02")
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

    private func waitCreatePost(content: String,
                                images: [String],
                                location: CommunityPostLocation?) -> ExplorePostItemViewState? {
        let expectation = expectation(description: "create post")
        var output: ExplorePostItemViewState?
        service.createPost(content: content, images: images, location: location) { result in
            if case let .success(value) = result { output = value }
            expectation.fulfill()
        }
        wait(for: [expectation], timeout: 3)
        return output
    }

    private func waitCreatePostFailure(content: String,
                                       images: [String],
                                       location: CommunityPostLocation?) -> CommunityFailure? {
        let expectation = expectation(description: "create post failure")
        var output: CommunityFailure?
        service.createPost(content: content, images: images, location: location) { result in
            if case let .failure(failure) = result { output = failure }
            expectation.fulfill()
        }
        wait(for: [expectation], timeout: 3)
        return output
    }

    private func waitUpdatePost(postId: String,
                                content: String?,
                                images: [String],
                                location: CommunityPostLocation?) -> ExplorePostItemViewState? {
        let expectation = expectation(description: "update post")
        var output: ExplorePostItemViewState?
        service.updatePost(postId: postId, content: content, images: images, location: location) { result in
            if case let .success(value) = result { output = value }
            expectation.fulfill()
        }
        wait(for: [expectation], timeout: 3)
        return output
    }

    private func waitUpdatePostFailure(postId: String,
                                       content: String?,
                                       images: [String],
                                       location: CommunityPostLocation?) -> CommunityFailure? {
        let expectation = expectation(description: "update post failure")
        var output: CommunityFailure?
        service.updatePost(postId: postId, content: content, images: images, location: location) { result in
            if case let .failure(failure) = result { output = failure }
            expectation.fulfill()
        }
        wait(for: [expectation], timeout: 3)
        return output
    }
}
