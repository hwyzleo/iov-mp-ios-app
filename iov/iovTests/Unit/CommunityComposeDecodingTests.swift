//
//  CommunityComposeDecodingTests.swift
//  iovTests
//
//  Created by CR IOS-APP-DSN-CR-032 on 2026/12/11.
//

import XCTest
@testable import iov

/// §40.3 / §40.9：发帖 / 编辑 / 转发 / 图片上传 DTO 的编解码与容错。
final class CommunityComposeDecodingTests: XCTestCase {

    // MARK: - 发帖 / 编辑请求

    func testPostCreateRequestEncodesContentAndImages() throws {
        let request = CommPostCreateRequest(content: "正文", images: ["https://cdn/a.jpg", "https://cdn/b.jpg"])
        let payload = try encode(request)
        XCTAssertEqual(payload["content"] as? String, "正文")
        XCTAssertEqual(payload["images"] as? [String], ["https://cdn/a.jpg", "https://cdn/b.jpg"])
    }

    func testPostCreateRequestOmitsNilContent() throws {
        let payload = try encode(CommPostCreateRequest(content: nil, images: ["https://cdn/a.jpg"]))
        XCTAssertNil(payload["content"])
        XCTAssertEqual(payload["images"] as? [String], ["https://cdn/a.jpg"])
    }

    func testPostUpdateRequestDecodesTolerantly() throws {
        let json = """
        {"content":"  更新正文  ","images":["https://cdn/a.jpg", 42, null, "  ", "https://cdn/a.jpg"]}
        """.data(using: .utf8)!
        let dto = try JSONDecoder().decode(CommPostUpdateRequest.self, from: json)
        XCTAssertEqual(dto.content, "更新正文")
        // 元素级容错：非字符串元素不得让整组解码失败，合法 URL 保持顺序
        XCTAssertEqual(dto.images.filter { $0.hasPrefix("https://") },
                       ["https://cdn/a.jpg", "https://cdn/a.jpg"])
    }

    func testPostUpdateRequestDecodesMissingImagesAsEmpty() throws {
        let json = "{\"content\":\"x\"}".data(using: .utf8)!
        let dto = try JSONDecoder().decode(CommPostUpdateRequest.self, from: json)
        XCTAssertEqual(dto.images, [])
    }

    func testRepostRequestAllowsEmptyContent() throws {
        let payload = try encode(CommRepostRequest(content: nil))
        XCTAssertNil(payload["content"])

        let decoded = try JSONDecoder().decode(CommRepostRequest.self, from: "{}".data(using: .utf8)!)
        XCTAssertNil(decoded.content)
    }

    // MARK: - 图片上传申请

    func testImageUploadRequestEncodesThreeFields() throws {
        let payload = try encode(CommImageUploadRequest(originalFilename: "image-1.jpg",
                                                        contentType: "image/jpeg",
                                                        size: 2048))
        XCTAssertEqual(payload["originalFilename"] as? String, "image-1.jpg")
        XCTAssertEqual(payload["contentType"] as? String, "image/jpeg")
        XCTAssertEqual(payload["size"] as? Int64, 2048)
    }

    // MARK: - 上传任务响应

    func testUploadTaskDecodesFullPayload() throws {
        let json = """
        {"objectId":"obj-1","objectKey":"comm/images/obj-1.jpg",
         "uploadUrl":"https://cos.example.com/obj-1?sig=abc","httpMethod":"PUT",
         "contentType":"image/jpeg","expiresAt":1794551140508}
        """.data(using: .utf8)!
        let dto = try JSONDecoder().decode(CommImageUploadTaskDTO.self, from: json)
        XCTAssertEqual(dto.objectId, "obj-1")
        XCTAssertEqual(dto.objectKey, "comm/images/obj-1.jpg")
        XCTAssertEqual(dto.uploadUrl, "https://cos.example.com/obj-1?sig=abc")
        XCTAssertEqual(dto.httpMethod, "PUT")
        XCTAssertEqual(dto.contentType, "image/jpeg")
        XCTAssertEqual(dto.expiresAt, 1_794_551_140_508)
        XCTAssertTrue(dto.isValid)
    }

    func testUploadTaskAcceptsNumericStringsAndTrimsWhitespace() throws {
        let json = """
        {"objectId":" obj-1 ","uploadUrl":" https://cos.example.com/obj-1 ","expiresAt":"1794551140508"}
        """.data(using: .utf8)!
        let dto = try JSONDecoder().decode(CommImageUploadTaskDTO.self, from: json)
        XCTAssertEqual(dto.objectId, "obj-1")
        XCTAssertEqual(dto.uploadUrl, "https://cos.example.com/obj-1")
        XCTAssertEqual(dto.expiresAt, 1_794_551_140_508)
    }

    func testUploadTaskWithoutObjectIdIsInvalid() throws {
        let json = "{\"uploadUrl\":\"https://cos.example.com/obj-1\"}".data(using: .utf8)!
        let dto = try JSONDecoder().decode(CommImageUploadTaskDTO.self, from: json)
        XCTAssertFalse(dto.isValid)
    }

    // MARK: - 完成确认响应

    func testUploadedImageDecodesAccessURL() throws {
        let json = """
        {"objectId":"obj-1","objectKey":"comm/images/obj-1.jpg",
         "accessUrl":"https://cdn.example.com/obj-1.jpg","contentType":"image/jpeg",
         "size":"12345","status":"READY"}
        """.data(using: .utf8)!
        let dto = try JSONDecoder().decode(CommImageUploadedImageDTO.self, from: json)
        XCTAssertEqual(dto.objectId, "obj-1")
        XCTAssertEqual(dto.accessUrl, "https://cdn.example.com/obj-1.jpg")
        XCTAssertEqual(dto.contentType, "image/jpeg")
        XCTAssertEqual(dto.size, 12_345)
        XCTAssertEqual(dto.status, "READY")
        XCTAssertTrue(dto.isValid)
    }

    func testUploadedImageWithoutAccessURLIsInvalid() throws {
        let json = "{\"objectId\":\"obj-1\"}".data(using: .utf8)!
        let dto = try JSONDecoder().decode(CommImageUploadedImageDTO.self, from: json)
        XCTAssertNil(dto.accessUrl)
        XCTAssertFalse(dto.isValid)
    }

    // MARK: - 本地规则

    func testModeCapabilities() {
        XCTAssertTrue(CommunityComposeMode.create.allowsImages)
        XCTAssertTrue(CommunityComposeMode.create.allowsEmptyContent == false)
        XCTAssertEqual(CommunityComposeMode.create.postId, nil)

        let edit = CommunityComposeMode.edit(postId: "post-1")
        XCTAssertTrue(edit.isEdit)
        XCTAssertTrue(edit.allowsImages)
        XCTAssertFalse(edit.allowsEmptyContent)
        XCTAssertEqual(edit.postId, "post-1")

        let repost = CommunityComposeMode.repost(postId: "post-1")
        XCTAssertTrue(repost.isRepost)
        XCTAssertFalse(repost.allowsImages, "转发不传图片")
        XCTAssertTrue(repost.allowsEmptyContent, "转发附言可空")
        XCTAssertEqual(repost.postId, "post-1")
    }

    func testImageRejectionRules() {
        XCTAssertNil(CommunityComposeRules.rejection(contentType: "image/jpeg", size: 10, currentImageCount: 0))
        XCTAssertNil(CommunityComposeRules.rejection(contentType: "IMAGE/PNG", size: 10, currentImageCount: 0))
        XCTAssertNil(CommunityComposeRules.rejection(contentType: " image/webp ", size: 10, currentImageCount: 0))
        XCTAssertEqual(CommunityComposeRules.rejection(contentType: "image/heic", size: 10, currentImageCount: 0),
                       .unsupportedType)
        XCTAssertEqual(CommunityComposeRules.rejection(contentType: "image/jpeg", size: 0, currentImageCount: 0),
                       .empty)
        XCTAssertEqual(CommunityComposeRules.rejection(contentType: "image/jpeg",
                                                       size: CommunityComposeRules.maxImageBytes + 1,
                                                       currentImageCount: 0),
                       .tooLarge)
        XCTAssertNil(CommunityComposeRules.rejection(contentType: "image/jpeg",
                                                     size: CommunityComposeRules.maxImageBytes,
                                                     currentImageCount: 19))
        XCTAssertEqual(CommunityComposeRules.rejection(contentType: "image/jpeg",
                                                       size: 10,
                                                       currentImageCount: CommunityComposeRules.maxImageCount),
                       .tooMany)
        XCTAssertEqual(CommunityComposeRules.maxImageCount, 20)
        XCTAssertEqual(CommunityComposeRules.maxContentLength, 500)
        XCTAssertEqual(CommunityComposeRules.maxImageBytes, 10 * 1024 * 1024)
    }

    func testSubmitRules() {
        let image = communityComposeImage(id: "i1", state: .uploaded(accessURL: URL(string: "https://cdn/a.jpg")!))
        let uploading = communityComposeImage(id: "i2", state: .uploading)
        let failed = communityComposeImage(id: "i3", state: .failed(.network))

        // 发帖：正文与图片不能同时为空
        XCTAssertFalse(CommunityComposeRules.canSubmit(mode: .create, text: "   ", images: [], isSubmitting: false))
        XCTAssertFalse(CommunityComposeRules.canSubmit(mode: .create, text: "", images: [failed], isSubmitting: false))
        XCTAssertTrue(CommunityComposeRules.canSubmit(mode: .create, text: "", images: [image], isSubmitting: false))
        XCTAssertTrue(CommunityComposeRules.canSubmit(mode: .create, text: "正文", images: [], isSubmitting: false))

        // 上传中 / 提交中：不可提交
        XCTAssertFalse(CommunityComposeRules.canSubmit(mode: .create, text: "正文", images: [uploading], isSubmitting: false))
        XCTAssertFalse(CommunityComposeRules.canSubmit(mode: .create, text: "正文", images: [], isSubmitting: true))

        // 超过 500 字：不可提交
        let tooLong = String(repeating: "字", count: CommunityComposeRules.maxContentLength + 1)
        XCTAssertFalse(CommunityComposeRules.canSubmit(mode: .create, text: tooLong, images: [], isSubmitting: false))
        let boundary = String(repeating: "字", count: CommunityComposeRules.maxContentLength)
        XCTAssertTrue(CommunityComposeRules.canSubmit(mode: .create, text: boundary, images: [], isSubmitting: false))

        // 转发：附言可空，图片不参与
        XCTAssertTrue(CommunityComposeRules.canSubmit(mode: .repost(postId: "post-1"), text: "", images: [], isSubmitting: false))
    }

    func testAccessURLsOnlyCollectsUploadedImages() {
        let images = [
            communityComposeImage(id: "i1", state: .uploaded(accessURL: URL(string: "https://cdn/a.jpg")!)),
            communityComposeImage(id: "i2", state: .uploading),
            communityComposeImage(id: "i3", state: .failed(.network)),
            communityComposeImage(id: "i4", state: .uploaded(accessURL: URL(string: "https://cdn/b.jpg")!))
        ]
        XCTAssertEqual(CommunityComposeRules.accessURLs(from: images), ["https://cdn/a.jpg", "https://cdn/b.jpg"])
        XCTAssertTrue(CommunityComposeRules.hasInFlightImages(images))
        XCTAssertFalse(CommunityComposeRules.hasInFlightImages([images[0], images[2]]))
    }

    // MARK: - Helpers

    private func encode<T: Encodable>(_ value: T) throws -> [String: Any] {
        let data = try JSONEncoder().encode(value)
        return try JSONSerialization.jsonObject(with: data) as? [String: Any] ?? [:]
    }
}
