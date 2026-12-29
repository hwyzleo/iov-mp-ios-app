//
//  FeedbackPolicyTests.swift
//  iovTests
//
//  Created by CR IOS-APP-DSN-CR-046 on 2026/12/29.
//

import XCTest
import UIKit
@testable import iov

/// 校验 / 图片处理 / 展示映射 / 失败分类（纯函数）。
final class FeedbackPolicyTests: XCTestCase {

    // MARK: - 内容与联系方式校验

    func testContentTrimAndCodePointCount() {
        XCTAssertEqual(FeedbackPolicy.normalizedContent("  \n 第一行\n第二行 \t "), "第一行\n第二行")
        XCTAssertEqual(FeedbackPolicy.codePointCount("你好"), 2)
        XCTAssertEqual(FeedbackPolicy.codePointCount("😀"), 1, "emoji 按 Unicode 码点计")
        XCTAssertEqual(FeedbackPolicy.codePointCount("👨‍👩‍👧‍👦"), 7, "组合 emoji 按码点而非字形簇")
        XCTAssertTrue(FeedbackPolicy.normalizedContent("a\nb").contains("\n"), "保留内部换行")
    }

    func testFormValidationBoundaries() {
        XCTAssertEqual(FeedbackPolicy.validate(type: nil, content: "x", contact: ""), .typeRequired)
        XCTAssertEqual(FeedbackPolicy.validate(type: .unknown("X"), content: "x", contact: ""), .typeRequired)
        XCTAssertEqual(FeedbackPolicy.validate(type: .functionIssue, content: "   \n ", contact: ""), .contentEmpty)
        XCTAssertNil(FeedbackPolicy.validate(type: .functionIssue, content: "a", contact: ""))
        XCTAssertNil(FeedbackPolicy.validate(type: .usageSuggestion,
                                             content: String(repeating: "字", count: 1000),
                                             contact: String(repeating: "1", count: 100)))
        XCTAssertEqual(FeedbackPolicy.validate(type: .serviceIssue,
                                               content: String(repeating: "字", count: 1001),
                                               contact: ""), .contentTooLong)
        XCTAssertEqual(FeedbackPolicy.validate(type: .other,
                                               content: "ok",
                                               contact: String(repeating: "1", count: 101)), .contactTooLong)
        XCTAssertNil(FeedbackPolicy.validate(type: .other,
                                             content: "ok",
                                             contact: "  " + String(repeating: "1", count: 100) + "  "),
                     "联系方式 trim 后计长")
        XCTAssertNil(FeedbackPolicy.normalizedContact("   "))
        XCTAssertEqual(FeedbackPolicy.normalizedContact("  abc "), "abc")
    }

    func testValidationMessageKeysExist() {
        XCTAssertEqual(FeedbackValidationError.contentEmpty.messageKey, "feedback_validation_content_empty")
        XCTAssertEqual(FeedbackValidationError.contentTooLong.messageKey, "feedback_validation_content_too_long")
        XCTAssertEqual(FeedbackValidationError.typeRequired.messageKey, "feedback_validation_type_required")
        XCTAssertEqual(FeedbackValidationError.contactTooLong.messageKey, "feedback_validation_contact_too_long")
    }

    func testIdempotencyKeyLifecycleHelpers() {
        let key = FeedbackPolicy.generateIdempotencyKey()
        XCTAssertEqual(key.count, 32)
        XCTAssertTrue(FeedbackPolicy.isValidIdempotencyKey(key))
        XCTAssertFalse(FeedbackPolicy.isValidIdempotencyKey("short"))
        XCTAssertFalse(FeedbackPolicy.isValidIdempotencyKey(String(repeating: "a", count: 65)))
        XCTAssertFalse(FeedbackPolicy.isValidIdempotencyKey("has space 12345"))
        XCTAssertTrue(FeedbackPolicy.isValidIdempotencyKey("abc_DEF-09"))
        XCTAssertNotEqual(FeedbackPolicy.generateIdempotencyKey(), FeedbackPolicy.generateIdempotencyKey())
    }

    func testImageRulesAndIds() {
        XCTAssertEqual(FeedbackPolicy.maxImageCount, 4)
        XCTAssertEqual(FeedbackPolicy.maxImageBytes, 10 * 1024 * 1024)
        XCTAssertEqual(FeedbackPolicy.normalizedContentType("image/jpg"), "image/jpeg")
        XCTAssertTrue(FeedbackPolicy.isAllowedImageContentType(" image/PNG "))
        XCTAssertFalse(FeedbackPolicy.isAllowedImageContentType("image/heic"))
        XCTAssertFalse(FeedbackPolicy.isAllowedImageContentType(nil))
        XCTAssertNil(FeedbackPolicy.imageCountRejection(currentCount: 3, adding: 1))
        XCTAssertEqual(FeedbackPolicy.imageCountRejection(currentCount: 4, adding: 1), .tooMany)
        XCTAssertEqual(FeedbackPolicy.remainingImageSlots(currentCount: 5), 0)
        XCTAssertEqual(FeedbackPolicy.normalizedImageIds([" a ", "a", "", "b", "c", "d", "e"]),
                       ["a", "b", "c", "d"])
        XCTAssertTrue(FeedbackPolicy.isValidFilename("a.png"))
        XCTAssertFalse(FeedbackPolicy.isValidFilename("  "))
        XCTAssertFalse(FeedbackPolicy.isValidFilename(String(repeating: "a", count: 256)))
    }

    // MARK: - 图片处理器

    func testImageProcessorPassThroughAndRejections() throws {
        let png = communityImageData(size: 20)
        let result = FeedbackImageProcessor.prepare(data: png, contentType: "image/png", filename: "shot")
        let payload = try result.get()
        XCTAssertEqual(payload.contentType, "image/png")
        XCTAssertEqual(payload.data, png)
        XCTAssertTrue(payload.filename.hasSuffix(".png"))

        XCTAssertEqual(FeedbackImageProcessor.prepare(data: Data(), contentType: "image/png", filename: "x"),
                       .failure(.empty))
        let huge = Data(repeating: 0x01, count: Int(FeedbackPolicy.maxImageBytes) + 1)
        XCTAssertEqual(FeedbackImageProcessor.prepare(data: huge, contentType: "image/png", filename: "x"),
                       .failure(.tooLarge))
        XCTAssertEqual(FeedbackImageProcessor.prepare(data: Data("not-image".utf8),
                                                       contentType: "image/heic",
                                                       filename: "broken"),
                       .failure(.unsupportedType))
    }

    func testImageProcessorHEICTranscodesToJPEG() throws {
        let png = communityImageData(size: 32)
        let payload = try FeedbackImageProcessor.prepare(data: png,
                                                         contentType: "image/heic",
                                                         filename: "IMG_0001").get()
        XCTAssertEqual(payload.contentType, "image/jpeg")
        XCTAssertTrue(payload.filename.hasSuffix(".jpg"))
        XCTAssertEqual(FeedbackImageProcessor.sniffMimeType(payload.data), "image/jpeg")
    }

    func testImageProcessorRejectionPrecheck() {
        XCTAssertEqual(FeedbackImageProcessor.rejection(contentType: "image/jpeg",
                                                        size: 0,
                                                        currentImageCount: 0), .empty)
        XCTAssertEqual(FeedbackImageProcessor.rejection(contentType: "image/jpeg",
                                                        size: FeedbackPolicy.maxImageBytes + 1,
                                                        currentImageCount: 0), .tooLarge)
        XCTAssertEqual(FeedbackImageProcessor.rejection(contentType: "image/jpeg",
                                                        size: 100,
                                                        currentImageCount: 4), .tooMany)
        XCTAssertEqual(FeedbackImageProcessor.rejection(contentType: "image/svg+xml",
                                                        size: 100,
                                                        currentImageCount: 0), .unsupportedType)
        XCTAssertNil(FeedbackImageProcessor.rejection(contentType: "image/jpeg", size: 100, currentImageCount: 3))
        XCTAssertNil(FeedbackImageProcessor.rejection(contentType: "image/heic", size: 100, currentImageCount: 0))
        XCTAssertNil(FeedbackImageProcessor.rejection(contentType: nil, size: 100, currentImageCount: 0))
    }

    // MARK: - 展示映射

    func testMapperTypeAndStatusLabels() {
        XCTAssertEqual(FeedbackViewStateMapper.typeTitleKey(.functionIssue), "feedback_type_function_issue")
        XCTAssertEqual(FeedbackViewStateMapper.typeTitleKey(.usageSuggestion), "feedback_type_usage_suggestion")
        XCTAssertEqual(FeedbackViewStateMapper.typeTitleKey(.serviceIssue), "feedback_type_service_issue")
        XCTAssertEqual(FeedbackViewStateMapper.typeTitleKey(.other), "feedback_type_other")
        XCTAssertEqual(FeedbackViewStateMapper.typeTitleKey(.unknown("X")), "feedback_type_unknown")
        XCTAssertEqual(FeedbackViewStateMapper.statusTitleKey(.submitted), "feedback_status_submitted")
        XCTAssertEqual(FeedbackViewStateMapper.statusTitleKey(.processing), "feedback_status_processing")
        XCTAssertEqual(FeedbackViewStateMapper.statusTitleKey(.completed), "feedback_status_completed")
        XCTAssertEqual(FeedbackViewStateMapper.statusTitleKey(.unknown("X")), "feedback_status_unknown")
        XCTAssertEqual(FeedbackViewStateMapper.statusTone(.completed), .success)
        XCTAssertEqual(FeedbackViewStateMapper.statusTone(.processing), .warning)
        XCTAssertEqual(FeedbackViewStateMapper.statusTone(.unknown("X")), .muted)
    }

    func testMapperHasMoreOverflowProtection() {
        XCTAssertFalse(FeedbackViewStateMapper.hasMore(page: -1, size: 10, total: 10))
        XCTAssertFalse(FeedbackViewStateMapper.hasMore(page: 0, size: 0, total: 10))
        XCTAssertFalse(FeedbackViewStateMapper.hasMore(page: 0, size: 10, total: 0))
        XCTAssertTrue(FeedbackViewStateMapper.hasMore(page: 0, size: 10, total: 11))
        XCTAssertFalse(FeedbackViewStateMapper.hasMore(page: 0, size: 10, total: 10))
        XCTAssertFalse(FeedbackViewStateMapper.hasMore(page: Int.max, size: Int.max, total: Int64.max))
        XCTAssertEqual(FeedbackViewStateMapper.localSummary(from: " 第一行\n\n 第二行\t第三行 "), "第一行 第二行 第三行")
        let long = String(repeating: "字", count: 80)
        let summary = FeedbackViewStateMapper.localSummary(from: long)
        XCTAssertEqual(summary.unicodeScalars.count, 61)
        XCTAssertTrue(summary.hasSuffix("…"))
        XCTAssertEqual(FeedbackViewStateMapper.summary(contentSummary: " 服务端摘要 ", content: "本地内容"), "服务端摘要")
        XCTAssertEqual(FeedbackViewStateMapper.summary(contentSummary: "  ", content: "本地内容"), "本地内容")
        XCTAssertEqual(FeedbackViewStateMapper.summary(contentSummary: nil, content: nil), "")
    }

    func testMapperFiltersAndSortsImages() {
        let images = [
            FeedbackImageDTO(imageId: "b", sortNo: 2, url: "https://cdn.example.com/b.jpg"),
            FeedbackImageDTO(imageId: "bad-scheme", sortNo: 1, url: "javascript:alert(1)"),
            FeedbackImageDTO(imageId: "a", sortNo: 1, url: "https://cdn.example.com/a.jpg"),
            FeedbackImageDTO(imageId: "nil-url", sortNo: 0, url: nil)
        ]
        let valid = FeedbackViewStateMapper.validImages(images)
        XCTAssertEqual(valid.map(\.imageId), ["a", "b"])
    }

    // MARK: - 失败分类

    func testBusinessCodeMapping() {
        XCTAssertEqual(FeedbackFailure.from(code: "103000"), .invalidArgument(.generic))
        XCTAssertEqual(FeedbackFailure.from(code: "103003"), .unauthorized)
        XCTAssertEqual(FeedbackFailure.from(code: "701304"), .unauthorized)
        XCTAssertEqual(FeedbackFailure.from(code: "103013"), .serviceUnavailable)
        XCTAssertEqual(FeedbackFailure.from(code: "103023"), .notFound)
        XCTAssertEqual(FeedbackFailure.from(code: "103024"), .invalidArgument(.typeInvalid))
        XCTAssertEqual(FeedbackFailure.from(code: "103025"), .invalidArgument(.contentInvalid))
        XCTAssertEqual(FeedbackFailure.from(code: "103026"), .invalidArgument(.contactInvalid))
        XCTAssertEqual(FeedbackFailure.from(code: "103027"), .invalidArgument(.imageInvalid))
        XCTAssertEqual(FeedbackFailure.from(code: "103028"), .imageUnavailable)
        XCTAssertEqual(FeedbackFailure.from(code: "103029"), .stateConflict)
        XCTAssertEqual(FeedbackFailure.from(code: "103030"), .resultRequired)
        XCTAssertEqual(FeedbackFailure.from(code: "999999"), .unknown)
        XCTAssertEqual(FeedbackFailure.from(code: ""), .invalidResponse)
        XCTAssertEqual(FeedbackFailure.from(code: "000000"), .invalidResponse)
    }

    func testHTTPStatusAndErrorMapping() {
        XCTAssertEqual(FeedbackFailure.from(statusCode: 401, code: "000000"), .unauthorized)
        XCTAssertEqual(FeedbackFailure.from(statusCode: 404, code: ""), .notFound)
        XCTAssertEqual(FeedbackFailure.from(statusCode: 500, code: ""), .serviceUnavailable)
        XCTAssertEqual(FeedbackFailure.from(statusCode: 503, code: "123"), .serviceUnavailable)
        XCTAssertEqual(FeedbackFailure.from(statusCode: 200, code: "103031"), .unknown)
        XCTAssertEqual(FeedbackFailure.from(error: AuthError.sessionExpired), .unauthorized)
        XCTAssertEqual(FeedbackFailure.from(error: AuthError.tokenRefreshFailed), .unknown)
        XCTAssertEqual(FeedbackFailure.from(error: NSError(domain: NSURLErrorDomain, code: -1009)), .network)
        XCTAssertEqual(FeedbackFailure.from(error: NSError(domain: "NetworkAPIError", code: 0)), .invalidResponse)
        XCTAssertEqual(FeedbackFailure.from(error: FeedbackFailure.stateConflict), .stateConflict)
    }

    func testFailureSemanticsAndMessageKeys() {
        XCTAssertTrue(FeedbackFailure.unauthorized.requiresLogin)
        XCTAssertFalse(FeedbackFailure.notFound.requiresLogin)
        XCTAssertTrue(FeedbackFailure.network.isResultUncertain)
        XCTAssertTrue(FeedbackFailure.serviceUnavailable.isResultUncertain)
        XCTAssertTrue(FeedbackFailure.invalidResponse.isResultUncertain)
        XCTAssertFalse(FeedbackFailure.invalidArgument(.contentInvalid).isResultUncertain)
        XCTAssertFalse(FeedbackFailure.imageUnavailable.isResultUncertain)
        XCTAssertTrue(FeedbackFailure.serviceUnavailable.isRetryable)
        XCTAssertFalse(FeedbackFailure.notFound.isRetryable)
        XCTAssertEqual(FeedbackFailure.invalidArgument(.typeInvalid).messageKey, "feedback_error_invalid_type")
        XCTAssertEqual(FeedbackFailure.invalidArgument(.contentInvalid).messageKey, "feedback_error_invalid_content")
        XCTAssertEqual(FeedbackFailure.invalidArgument(.contactInvalid).messageKey, "feedback_error_invalid_contact")
        XCTAssertEqual(FeedbackFailure.invalidArgument(.imageInvalid).messageKey, "feedback_error_invalid_image")
        XCTAssertEqual(FeedbackFailure.invalidArgument(nil).messageKey, "feedback_error_invalid_argument")
        XCTAssertEqual(FeedbackFailure.resultRequired.messageKey, "feedback_error_result_required")
        XCTAssertEqual(FeedbackFailure.imageUnavailable.messageKey, "feedback_error_image_unavailable")
    }
}
