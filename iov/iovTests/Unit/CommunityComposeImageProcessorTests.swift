//
//  CommunityComposeImageProcessorTests.swift
//  iovTests
//
//  Created by CR IOS-APP-DSN-CR-032 on 2026/12/11.
//

import XCTest
import UIKit
@testable import iov

/// §40.8：选图本地规范化（白名单直通、HEIC 等转 JPEG、非法/超限拒绝）。
final class CommunityComposeImageProcessorTests: XCTestCase {

    func testPNGPassesThroughWithoutTranscoding() throws {
        let data = communityImageData(size: 16)

        let payload = try unwrap(CommunityComposeImageProcessor.prepare(data: data,
                                                                        contentType: "image/png",
                                                                        filename: "png"))
        XCTAssertEqual(payload.contentType, "image/png")
        XCTAssertEqual(payload.data, data, "白名单类型不得重新编码")
        XCTAssertTrue(payload.filename.hasSuffix(".png"))
        XCTAssertTrue(payload.filename.hasPrefix("image-"))
    }

    func testJPEGPassesThrough() throws {
        let image = UIGraphicsImageRenderer(size: CGSize(width: 16, height: 16)).image { context in
            UIColor.systemBlue.setFill()
            context.fill(CGRect(x: 0, y: 0, width: 16, height: 16))
        }
        let data = try XCTUnwrap(image.jpegData(compressionQuality: 0.9))

        let payload = try unwrap(CommunityComposeImageProcessor.prepare(data: data,
                                                                        contentType: "image/jpeg",
                                                                        filename: "jpg"))
        XCTAssertEqual(payload.contentType, "image/jpeg")
        XCTAssertEqual(payload.data, data)
        XCTAssertTrue(payload.filename.hasSuffix(".jpg"))
    }

    /// iPhone 相册默认 HEIC：声明类型不在白名单时转 JPEG，保证后端只收到 jpeg/png/webp
    func testNonWhitelistedTypeIsTranscodedToJPEG() throws {
        let data = communityImageData(size: 32)

        let payload = try unwrap(CommunityComposeImageProcessor.prepare(data: data,
                                                                        contentType: "image/heic",
                                                                        filename: "IMG_0001"))
        XCTAssertEqual(payload.contentType, "image/jpeg")
        XCTAssertTrue(payload.filename.hasSuffix(".jpg"))
        XCTAssertEqual(CommunityComposeImageProcessor.sniffMimeType(payload.data), "image/jpeg")
        XCTAssertLessThan(payload.data.count, data.count + 64 * 1024, "转码后应为可上传的 JPEG")
    }

    func testUndecodableDataIsRejected() {
        let result = CommunityComposeImageProcessor.prepare(data: Data("not-an-image".utf8),
                                                            contentType: "image/heic",
                                                            filename: "broken")
        guard case let .failure(reason) = result else { return XCTFail("应当拒绝") }
        XCTAssertEqual(reason, .unsupportedType)
    }

    func testEmptyDataIsRejected() {
        let result = CommunityComposeImageProcessor.prepare(data: Data(), contentType: "image/jpeg", filename: "empty")
        guard case let .failure(reason) = result else { return XCTFail("应当拒绝") }
        XCTAssertEqual(reason, .empty)
    }

    func testOversizedDataIsRejectedBeforeDecoding() {
        let data = Data(repeating: 0xFF, count: Int(CommunityComposeRules.maxImageBytes) + 1)
        let result = CommunityComposeImageProcessor.prepare(data: data, contentType: "image/jpeg", filename: "huge")
        guard case let .failure(reason) = result else { return XCTFail("应当拒绝") }
        XCTAssertEqual(reason, .tooLarge)
    }

    func testMagicByteSniffing() {
        XCTAssertEqual(CommunityComposeImageProcessor.sniffMimeType(communityImageData()), "image/png")

        let jpegHeader = Data([0xFF, 0xD8, 0xFF, 0xE0, 0x00, 0x10])
        XCTAssertEqual(CommunityComposeImageProcessor.sniffMimeType(jpegHeader), "image/jpeg")

        var webp = Data("RIFF".utf8)
        webp.append(Data([0x1A, 0x00, 0x00, 0x00]))
        webp.append(Data("WEBP".utf8))
        XCTAssertEqual(CommunityComposeImageProcessor.sniffMimeType(webp), "image/webp")

        XCTAssertNil(CommunityComposeImageProcessor.sniffMimeType(Data([0x00, 0x01, 0x02, 0x03])))
    }

    /// 声明与真实字节不一致时按「其它格式」处理（避免伪造 Content-Type 被 COS 拒绝）
    func testMismatchedDeclaredTypeFallsBackToTranscoding() throws {
        let png = communityImageData(size: 24)

        let payload = try unwrap(CommunityComposeImageProcessor.prepare(data: png,
                                                                        contentType: "image/webp",
                                                                        filename: "mismatch"))
        XCTAssertEqual(payload.contentType, "image/jpeg")
        XCTAssertEqual(CommunityComposeImageProcessor.sniffMimeType(payload.data), "image/jpeg")
    }

    // MARK: - Helpers

    private func unwrap(_ result: Result<CommunityComposeImagePayload, CommunityComposeImageRejection>) throws -> CommunityComposeImagePayload {
        switch result {
        case let .success(payload):
            return payload
        case let .failure(reason):
            XCTFail("不应被拒绝：\(reason)")
            throw reason
        }
    }
}
