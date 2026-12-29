//
//  FeedbackDecodingTests.swift
//  iovTests
//
//  Created by CR IOS-APP-DSN-CR-046 on 2026/12/29.
//

import XCTest
@testable import iov

/// DTO 解码容错：数值 / 布尔 / 时间解析 / 元素级容错 / 未知枚举回退 / 请求体契约。
final class FeedbackDecodingTests: XCTestCase {

    private let decoder = TspManager.makeDecoder()

    private func decode<T: Decodable>(_ type: T.Type, _ payload: Any) throws -> T {
        let data = try JSONSerialization.data(withJSONObject: payload)
        return try decoder.decode(type, from: data)
    }

    // MARK: - 枚举

    func testTypeEnumMappingAndUnknownFallback() {
        XCTAssertEqual(FeedbackType(raw: "FUNCTION_ISSUE"), .functionIssue)
        XCTAssertEqual(FeedbackType(raw: "usage_suggestion"), .usageSuggestion)
        XCTAssertEqual(FeedbackType(raw: " SERVICE_ISSUE "), .serviceIssue)
        XCTAssertEqual(FeedbackType(raw: "OTHER"), .other)
        XCTAssertEqual(FeedbackType(raw: "SOMETHING_NEW"), .unknown("SOMETHING_NEW"))
        XCTAssertEqual(FeedbackType(raw: nil), .unknown(""))
        XCTAssertTrue(FeedbackType(raw: "FUNCTION_ISSUE").isSelectable)
        XCTAssertFalse(FeedbackType(raw: "SOMETHING_NEW").isSelectable)
        XCTAssertEqual(FeedbackType.allSelectable.count, 4)
    }

    func testStatusEnumMappingAndUnknownFallback() {
        XCTAssertEqual(FeedbackStatus(raw: "SUBMITTED"), .submitted)
        XCTAssertEqual(FeedbackStatus(raw: "processing"), .processing)
        XCTAssertEqual(FeedbackStatus(raw: "COMPLETED"), .completed)
        XCTAssertEqual(FeedbackStatus(raw: "ARCHIVED"), .unknown("ARCHIVED"))
        XCTAssertEqual(FeedbackStatus(raw: nil), .unknown(""))
    }

    // MARK: - 上传 DTO

    func testUploadDTODecodingAndExpiryTolerance() throws {
        let dto = try decode(FeedbackUploadDTO.self, feedbackUploadJSON(expiresAt: "1700000600000"))
        XCTAssertEqual(dto.objectId, "obj-1")
        XCTAssertEqual(dto.httpMethod, "PUT")
        XCTAssertEqual(dto.contentType, "image/jpeg")
        XCTAssertNotNil(dto.uploadURL)
        XCTAssertNotNil(dto.expiresAt)
        XCTAssertTrue(dto.isValid)

        let numeric = try decode(FeedbackUploadDTO.self, feedbackUploadJSON(expiresAt: 1_700_000_600_000))
        XCTAssertNotNil(numeric.expiresAt)

        let invalidURL = try decode(FeedbackUploadDTO.self, feedbackUploadJSON(uploadUrl: "ftp://bad"))
        XCTAssertNil(invalidURL.uploadURL)
        XCTAssertFalse(invalidURL.isValid)

        let missing = try decode(FeedbackUploadDTO.self, ["expiresAt": "bad"])
        XCTAssertEqual(missing.objectId, "")
        XCTAssertFalse(missing.isValid)
        XCTAssertNil(missing.expiresAt)
    }

    func testUploadCompleteDTOTolerantNumbersAndStatus() throws {
        let dto = try decode(FeedbackUploadCompleteDTO.self, [
            "objectId": "obj-1",
            "contentType": "image/png",
            "sizeBytes": "2048",
            "status": "UPLOADED"
        ])
        XCTAssertEqual(dto.sizeBytes, 2048)
        XCTAssertTrue(dto.isUploaded)

        let failed = try decode(FeedbackUploadCompleteDTO.self, [
            "objectId": "obj-1",
            "sizeBytes": 0,
            "status": "PENDING"
        ])
        XCTAssertFalse(failed.isUploaded)
    }

    // MARK: - 创建 DTO

    func testCreateRequestParametersOmitEmptyContactAndDedupeImageIds() {
        let request = FeedbackCreateRequestDTO(typeRaw: "FUNCTION_ISSUE",
                                               content: "内容",
                                               contact: "   ",
                                               imageIds: ["a", "a", " b ", "", "c", "d", "e"])
        let body = request.parameters
        XCTAssertEqual(body["type"] as? String, "FUNCTION_ISSUE")
        XCTAssertEqual(body["content"] as? String, "内容")
        XCTAssertNil(body["contact"])
        XCTAssertEqual(body["imageIds"] as? [String], ["a", "b", "c", "d"])
        XCTAssertNil(body["vehicleId"])
        XCTAssertNil(body["orderId"])

        let withContact = FeedbackCreateRequestDTO(type: .other,
                                                   content: "内容",
                                                   contact: " abc ",
                                                   imageIds: nil).parameters
        XCTAssertEqual(withContact["contact"] as? String, "abc")
        XCTAssertNil(withContact["imageIds"])
    }

    func testCreateResultDecodingAndValidity() throws {
        let dto = try decode(FeedbackCreateResultDTO.self, feedbackCreateJSON(feedbackNo: "cfb_ok"))
        XCTAssertEqual(dto.feedbackNo, "cfb_ok")
        XCTAssertEqual(dto.status, .submitted)
        XCTAssertNotNil(dto.createdAt)
        XCTAssertTrue(dto.isValid)

        let missing = try decode(FeedbackCreateResultDTO.self, ["status": "SUBMITTED"])
        XCTAssertFalse(missing.isValid)
    }

    // MARK: - 列表 / 详情

    func testListItemDecodingAndEmptyItems() throws {
        let dto = try decode(FeedbackListItemDTO.self, feedbackListItemJSON(feedbackNo: "cfb_1"))
        XCTAssertEqual(dto.feedbackNo, "cfb_1")
        XCTAssertEqual(dto.type, .functionIssue)
        XCTAssertEqual(dto.status, .submitted)
        XCTAssertNotNil(dto.createdAt)

        let page = try decode(FeedbackPageDTO<FeedbackListItemDTO>.self,
                              feedbackPageJSON(items: [], total: -5, page: -1, size: 10))
        XCTAssertTrue(page.items.isEmpty)
        XCTAssertEqual(page.total, 0)
        XCTAssertEqual(page.page, 0)
    }

    func testPageDropsInvalidElementsAndToleratesNumbers() throws {
        let payload = feedbackPageJSON(items: [
            feedbackListItemJSON(feedbackNo: "cfb_1"),
            NSNull(),
            "bad",
            ["feedbackNo": 123],
            feedbackListItemJSON(feedbackNo: "cfb_2", type: "NEW_TYPE", status: "NEW_STATUS")
        ], total: "3", page: "0", size: "10")
        let page = try decode(FeedbackPageDTO<FeedbackListItemDTO>.self, payload)
        XCTAssertEqual(page.items.map(\.feedbackNo), ["cfb_1", "cfb_2"])
        XCTAssertEqual(page.total, 3)
        XCTAssertEqual(page.size, 10)
        XCTAssertEqual(page.items.last?.type, .unknown("NEW_TYPE"))
        XCTAssertEqual(page.items.last?.status, .unknown("NEW_STATUS"))
    }

    func testDetailDecodingDropsInvalidImagesAndInvalidURLsAreSafe() throws {
        var detail = feedbackDetailJSON(feedbackNo: "cfb_1",
                                        handleResult: "",
                                        images: [
                                            feedbackImageJSON(imageId: "img-1", sortNo: 2, url: "https://cdn.example.com/1.jpg"),
                                            NSNull(),
                                            ["imageId": 99],
                                            feedbackImageJSON(imageId: "img-2", sortNo: 1, url: "not a url"),
                                            feedbackImageJSON(imageId: "img-3", sortNo: 0, url: nil)
                                        ])
        detail["source"] = "APP"
        let dto = try decode(FeedbackDetailDTO.self, detail)
        XCTAssertEqual(dto.feedbackNo, "cfb_1")
        XCTAssertEqual(dto.content, "无法登录\n请协助处理 <script>alert(1)</script>")
        XCTAssertEqual(dto.status, .processing)
        XCTAssertEqual(dto.images.count, 3, "非法元素丢弃，合法条目保留")
        XCTAssertEqual(dto.images[0].imageId, "img-1")
        XCTAssertNotNil(dto.images[0].imageURL)
        XCTAssertEqual(dto.images[1].imageId, "img-2")
        XCTAssertNil(dto.images[1].imageURL, "非法 URL 不崩溃，映射阶段过滤")
        XCTAssertEqual(dto.images[2].imageId, "img-3")
        XCTAssertNil(dto.images[2].imageURL)
        XCTAssertTrue(FeedbackViewStateMapper.validImages(dto.images).map(\.imageId).contains("img-1"))
        XCTAssertEqual(FeedbackViewStateMapper.validImages(dto.images).map(\.imageId), ["img-1"],
                       "非法 URL / 空 URL 图像在展示映射丢弃")
        XCTAssertNil(FeedbackViewStateMapper.handleResultText(dto), "空 handleResult 不伪造处理结果")

        let missing = try decode(FeedbackDetailDTO.self, ["status": "SUBMITTED"])
        XCTAssertFalse(missing.isValid)
    }

    func testDetailMissingImagesDecodesEmpty() throws {
        var payload = feedbackDetailJSON()
        payload.removeValue(forKey: "images")
        let dto = try decode(FeedbackDetailDTO.self, payload)
        XCTAssertTrue(dto.images.isEmpty)
        XCTAssertEqual(dto.type, .functionIssue)
    }
}
