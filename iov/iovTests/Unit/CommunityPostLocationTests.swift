//
//  CommunityPostLocationTests.swift
//  iovTests
//
//  Created by CR IOS-APP-DSN-CR-039 on 2026/12/23.
//

import XCTest
@testable import iov

/// §47.3 / §47.8：地点 DTO 编解码、领域值规则与 DTO→ViewState 映射。
final class CommunityPostLocationTests: XCTestCase {

    private func encode<T: Encodable>(_ value: T) throws -> [String: Any] {
        let data = try JSONEncoder().encode(value)
        return try XCTUnwrap(JSONSerialization.jsonObject(with: data) as? [String: Any])
    }

    // MARK: - DTO 解码

    func testPostDTOWithLocationDecodesAllFields() throws {
        let json = """
        {"postId":"p-1","images":[],"topics":[],"groupPinned":false,"originalDeleted":false,
         "liked":false,"favorited":false,"followed":false,
         "location":{"poiId":"poi-1","name":"星巴克","address":"北京市朝阳区建国路 88 号",
                     "longitude":116.3975,"latitude":39.9087,"coordType":"GCJ-02"}}
        """.data(using: .utf8)!
        let dto = try JSONDecoder().decode(CommPostDTO.self, from: json)
        let location = try XCTUnwrap(dto.location)
        XCTAssertEqual(location.poiId, "poi-1")
        XCTAssertEqual(location.name, "星巴克")
        XCTAssertEqual(location.address, "北京市朝阳区建国路 88 号")
        XCTAssertEqual(try XCTUnwrap(location.longitude), 116.3975, accuracy: 0.000001)
        XCTAssertEqual(try XCTUnwrap(location.latitude), 39.9087, accuracy: 0.000001)
        XCTAssertEqual(location.coordType, "GCJ-02")
    }

    func testPostDTOWithoutLocationDecodesNil() throws {
        let json = """
        {"postId":"p-1","images":[],"topics":[],"liked":false,"favorited":false,"followed":false}
        """.data(using: .utf8)!
        let dto = try JSONDecoder().decode(CommPostDTO.self, from: json)
        XCTAssertNil(dto.location, "缺失 location 即未定位，不伪造")
    }

    func testPostDTOLocationNullDecodesNil() throws {
        let json = """
        {"postId":"p-1","images":[],"topics":[],"liked":false,"favorited":false,"followed":false,
         "location":null}
        """.data(using: .utf8)!
        let dto = try JSONDecoder().decode(CommPostDTO.self, from: json)
        XCTAssertNil(dto.location)
    }

    func testLocationDTOToleratesNumericStringsAndInvalidNumbers() throws {
        let json = """
        {"poiId":" poi-1 ","name":" 地点 ","address":" 地址 ",
         "longitude":"116.3975","latitude":"39.9087","coordType":"GCJ-02"}
        """.data(using: .utf8)!
        let dto = try JSONDecoder().decode(CommPostLocationDTO.self, from: json)
        XCTAssertEqual(dto.poiId, "poi-1")
        XCTAssertEqual(dto.name, "地点")
        XCTAssertEqual(dto.address, "地址")
        XCTAssertEqual(try XCTUnwrap(dto.longitude), 116.3975, accuracy: 0.000001)
        XCTAssertEqual(try XCTUnwrap(dto.latitude), 39.9087, accuracy: 0.000001)

        let invalid = """
        {"name":"x","longitude":"abc","latitude":null}
        """.data(using: .utf8)!
        let invalidDTO = try JSONDecoder().decode(CommPostLocationDTO.self, from: invalid)
        XCTAssertNil(invalidDTO.longitude, "非法数值按缺失处理，不补 0")
        XCTAssertNil(invalidDTO.latitude)
    }

    func testLocationDTONormalizesBlankFieldsToNil() throws {
        let json = """
        {"poiId":"  ","name":"","address":"   ","coordType":"  "}
        """.data(using: .utf8)!
        let dto = try JSONDecoder().decode(CommPostLocationDTO.self, from: json)
        XCTAssertNil(dto.poiId)
        XCTAssertNil(dto.name)
        XCTAssertNil(dto.address)
        XCTAssertNil(dto.coordType)
    }

    // MARK: - 请求编码

    func testCreateRequestWithLocationEncodesLocation() throws {
        let location = CommPostLocationDTO(poiId: "", name: "星巴克", address: "地址",
                                           longitude: 116.3975, latitude: 39.9087, coordType: "GCJ-02")
        let payload = try encode(CommPostCreateRequest(content: "正文", images: [], location: location))
        let object = try XCTUnwrap(payload["location"] as? [String: Any])
        XCTAssertEqual(object["poiId"] as? String, "", "MapKit 无原生 poiId，提交空串")
        XCTAssertEqual(object["name"] as? String, "星巴克")
        XCTAssertEqual(object["address"] as? String, "地址")
        XCTAssertEqual((object["longitude"] as? NSNumber)?.doubleValue ?? 0, 116.3975, accuracy: 0.000001)
        XCTAssertEqual((object["latitude"] as? NSNumber)?.doubleValue ?? 0, 39.9087, accuracy: 0.000001)
        XCTAssertEqual(object["coordType"] as? String, "GCJ-02")
    }

    func testCreateRequestWithoutLocationOmitsLocationKey() throws {
        let payload = try encode(CommPostCreateRequest(content: "正文", images: []))
        XCTAssertNil(payload["location"], "未定位不得编码 location 字段")
    }

    func testUpdateRequestWithLocationEncodesAndWithoutOmits() throws {
        let location = CommPostLocationDTO(poiId: "", name: "地点", address: "地址",
                                           longitude: 120.0, latitude: 30.0, coordType: "GCJ-02")
        let withLocation = try encode(CommPostUpdateRequest(content: "x", images: ["https://cdn/a.jpg"], location: location))
        XCTAssertNotNil(withLocation["location"])
        let without = try encode(CommPostUpdateRequest(content: "x", images: []))
        XCTAssertNil(without["location"])
    }

    func testLocationDTOJSONObjectOmitsNilNumericFields() {
        let dto = CommPostLocationDTO(poiId: "", name: nil, address: nil,
                                      longitude: nil, latitude: nil, coordType: nil)
        let object = dto.jsonObject()
        XCTAssertEqual(object["poiId"] as? String, "")
        XCTAssertNil(object["name"])
        XCTAssertNil(object["longitude"])
        XCTAssertNil(object["latitude"])
        XCTAssertNil(object["coordType"])
    }

    // MARK: - 领域值规则

    func testNormalizationTrimsAndRejectsUnsupportedCoordType() {
        let raw = CommunityPostLocation(poiId: "  ", name: " 地点 ", address: " 地址 ",
                                        longitude: 116.4, latitude: 39.9, coordType: " FOOBAR ")
        let normalized = raw.normalized
        XCTAssertEqual(normalized.poiId, "")
        XCTAssertEqual(normalized.name, "地点")
        XCTAssertEqual(normalized.address, "地址")
        XCTAssertNil(normalized.coordType, "坐标系非法不本地伪造")
        XCTAssertFalse(normalized.hasValidCoordinate, "坐标系非法不得声称可跳地图")
        XCTAssertTrue(normalized.hasDisplayText, "名称 / 地址仍可展示")
    }

    func testEmptyLocationDetection() {
        let blank = CommunityPostLocation(poiId: "", name: " ", address: "\n")
        XCTAssertTrue(blank.normalized.isEmpty)
        XCTAssertFalse(blank.normalized.hasDisplayText)
        XCTAssertNil(blank.normalizedForSubmission)

        let withCoord = CommunityPostLocation(poiId: "", name: "", address: "",
                                              longitude: 116.4, latitude: 39.9, coordType: "GCJ-02")
        XCTAssertFalse(withCoord.normalized.isEmpty)
        XCTAssertFalse(withCoord.normalized.hasDisplayText)
        XCTAssertTrue(withCoord.normalized.hasValidCoordinate)
    }

    func testValidCoordinateRequiresPairRangeAndSupportedCoordType() {
        XCTAssertTrue(CommunityPostLocation(poiId: "", name: "x", address: "",
                                            longitude: 116.4, latitude: 39.9, coordType: "GCJ-02").normalized.hasValidCoordinate)
        XCTAssertFalse(CommunityPostLocation(poiId: "", name: "x", address: "",
                                             longitude: 116.4, latitude: nil, coordType: "GCJ-02").normalized.hasValidCoordinate)
        XCTAssertFalse(CommunityPostLocation(poiId: "", name: "x", address: "",
                                             longitude: 181, latitude: 39.9, coordType: "GCJ-02").normalized.hasValidCoordinate)
        XCTAssertFalse(CommunityPostLocation(poiId: "", name: "x", address: "",
                                             longitude: 116.4, latitude: -91, coordType: "GCJ-02").normalized.hasValidCoordinate)
        XCTAssertFalse(CommunityPostLocation(poiId: "", name: "x", address: "",
                                             longitude: 116.4, latitude: 39.9, coordType: nil).normalized.hasValidCoordinate)
    }

    func testSubmissionValidationMatchesServerContract() {
        XCTAssertTrue(CommunityPostLocation().normalized.isValidForSubmission, "全空合法（未定位）")
        XCTAssertTrue(CommunityPostLocation(poiId: "", name: "地点", address: "地址",
                                            longitude: 116.4, latitude: 39.9,
                                            coordType: "GCJ-02").normalized.isValidForSubmission)
        XCTAssertFalse(CommunityPostLocation(poiId: "", name: "地点", address: "地址",
                                             longitude: 116.4, latitude: nil,
                                             coordType: "GCJ-02").normalized.isValidForSubmission, "经纬度必须成对")
        XCTAssertFalse(CommunityPostLocation(poiId: "", name: "地点", address: "地址",
                                             longitude: 116.4, latitude: 39.9,
                                             coordType: nil).normalized.isValidForSubmission, "有坐标必须指定坐标系")
        XCTAssertFalse(CommunityPostLocation(poiId: "", name: "地点", address: "地址",
                                             longitude: 116.4, latitude: 39.9,
                                             coordType: "FOO").normalized.isValidForSubmission, "坐标系非受控值")
        XCTAssertFalse(CommunityPostLocation(poiId: String(repeating: "p", count: 65),
                                             name: "地点", address: "地址").normalized.isValidForSubmission)
        XCTAssertFalse(CommunityPostLocation(poiId: "", name: String(repeating: "字", count: 129),
                                             address: "地址").normalized.isValidForSubmission)
        XCTAssertFalse(CommunityPostLocation(poiId: "", name: "地点",
                                             address: String(repeating: "字", count: 256)).normalized.isValidForSubmission)
    }

    // MARK: - 映射

    func testMapLocationReturnsNilForMissingEmptyOrInvalid() {
        XCTAssertNil(CommunityViewStateMapper.mapLocation(nil))
        XCTAssertNil(CommunityViewStateMapper.mapLocation(CommPostLocationDTO(poiId: "", name: "  ", address: "")))

        let invalidCoordType = CommunityViewStateMapper.mapLocation(
            CommPostLocationDTO(poiId: "", name: "地点", address: "地址",
                                longitude: 116.4, latitude: 39.9, coordType: "FOOBAR")
        )
        let mapped = try? XCTUnwrap(invalidCoordType)
        XCTAssertEqual(mapped?.name, "地点")
        XCTAssertEqual(mapped?.address, "地址")
        XCTAssertNil(mapped?.coordType, "非法坐标系不得本地伪造")
        XCTAssertFalse(mapped?.hasValidCoordinate ?? true)
        XCTAssertEqual(mapped?.longitude ?? 0, 116.4, accuracy: 0.000001, "合法数值原样保留")
    }

    func testMapLocationDoesNotZeroFillMissingFields() {
        let mapped = CommunityViewStateMapper.mapLocation(
            CommPostLocationDTO(poiId: nil, name: "只有名字", address: nil,
                                longitude: nil, latitude: nil, coordType: nil)
        )
        let location = try? XCTUnwrap(mapped)
        XCTAssertEqual(location?.name, "只有名字")
        XCTAssertNil(location?.longitude, "缺失经度不得补 0")
        XCTAssertNil(location?.latitude)
        XCTAssertNil(location?.coordType)
        XCTAssertFalse(location?.hasValidCoordinate ?? true)
    }

    func testMapPostCarriesLocationAndNilWhenMissing() throws {
        let withLocation = CommPostDTO(postId: "p-1",
                                       content: "正文",
                                       images: [],
                                       location: CommPostLocationDTO(poiId: "", name: "地点", address: "地址",
                                                                     longitude: 116.4, latitude: 39.9,
                                                                     coordType: "GCJ-02"))
        let post = try XCTUnwrap(CommunityViewStateMapper.mapPost(withLocation))
        XCTAssertEqual(post.location?.name, "地点")
        XCTAssertEqual(post.location?.coordType, "GCJ-02")
        XCTAssertTrue(post.location?.hasValidCoordinate ?? false)

        let without = try XCTUnwrap(CommunityViewStateMapper.mapPost(CommPostDTO(postId: "p-2")))
        XCTAssertNil(without.location)
    }


    // MARK: - CMS 列表（探索页社区流 / 聚合搜索）透传

    func testExploreCommunityItemMapsLocationIntoPostState() throws {
        let json = """
        {"itemType":"POST","postId":"post-cms-1","userId":"u-1","content":"正文",
         "images":[],"topics":[],"viewCount":1,"likeCount":2,"commentCount":3,
         "location":{"poiId":"","name":"西湖","address":"杭州市西湖区",
                     "longitude":120.15,"latitude":30.25,"coordType":"GCJ-02"},
         "target":{"type":"POST","postId":"post-cms-1"}}
        """.data(using: .utf8)!
        let dto = try JSONDecoder().decode(ExploreItemDTO.self, from: json)
        let state = try XCTUnwrap(ExploreViewStateMapper.mapPostItem(dto))
        XCTAssertEqual(state.location?.name, "西湖")
        XCTAssertEqual(state.location?.address, "杭州市西湖区")
        XCTAssertEqual(state.location?.coordType, "GCJ-02")
        XCTAssertTrue(state.location?.hasValidCoordinate ?? false)
    }

    func testExploreSearchPostMapsLocationIntoPostState() throws {
        let json = """
        {"postId":"post-search-1","userId":"u-1","authorName":"作者","content":"正文",
         "images":[],"topics":[],"viewCount":1,"likeCount":2,"commentCount":3,
         "location":{"poiId":"","name":"西湖","address":"杭州市西湖区",
                     "longitude":"120.15","latitude":"30.25","coordType":"GCJ-02"}}
        """.data(using: .utf8)!
        let dto = try JSONDecoder().decode(ExploreSearchPostDTO.self, from: json)
        let state = try XCTUnwrap(ExploreSearchMapper.mapPostItem(dto))
        XCTAssertEqual(state.location?.name, "西湖")
        XCTAssertEqual(state.location?.coordType, "GCJ-02")
    }

    func testExploreListItemWithoutLocationKeepsNil() throws {
        let json = """
        {"itemType":"POST","postId":"post-cms-2","userId":"u-1","content":"正文",
         "images":[],"topics":[],"target":{"type":"POST","postId":"post-cms-2"}}
        """.data(using: .utf8)!
        let dto = try JSONDecoder().decode(ExploreItemDTO.self, from: json)
        let state = try XCTUnwrap(ExploreViewStateMapper.mapPostItem(dto))
        XCTAssertNil(state.location)
    }

    func testMapTargetUsesNameOrAddressFallbackAndRejectsInvalid() throws {
        let valid = CommunityPostLocation(poiId: "", name: "地点", address: "地址",
                                          longitude: 116.4, latitude: 39.9, coordType: "GCJ-02")
        let target = try XCTUnwrap(CommunityPostLocationMapTarget(location: valid))
        XCTAssertEqual(target.name, "地点")
        XCTAssertEqual(target.latitude, 39.9, accuracy: 0.000001)
        XCTAssertEqual(target.longitude, 116.4, accuracy: 0.000001)

        let addressOnly = CommunityPostLocation(poiId: "", name: "", address: "只有地址",
                                                longitude: 116.4, latitude: 39.9, coordType: "GCJ-02")
        XCTAssertEqual(CommunityPostLocationMapTarget(location: addressOnly)?.name, "只有地址")

        let noCoordType = CommunityPostLocation(poiId: "", name: "地点", address: "地址",
                                                longitude: 116.4, latitude: 39.9, coordType: nil)
        XCTAssertNil(CommunityPostLocationMapTarget(location: noCoordType))
        let outOfRange = CommunityPostLocation(poiId: "", name: "地点", address: "地址",
                                               longitude: 200, latitude: 39.9, coordType: "GCJ-02")
        XCTAssertNil(CommunityPostLocationMapTarget(location: outOfRange))
    }
}
