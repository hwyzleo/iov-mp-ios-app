//
//  FeedbackImageProcessor.swift
//  iov
//
//  Created by CR IOS-APP-DSN-CR-046 on 2026/12/29.
//

import Foundation

/// 选图拒绝原因（提示后拒绝入列，不静默丢图）
enum FeedbackImageRejection: Error, Equatable {
    case empty
    case tooLarge
    case unsupportedType
    case tooMany

    var messageKey: String {
        switch self {
        case .empty: return "feedback_image_error_empty"
        case .tooLarge: return "feedback_image_error_too_large"
        case .unsupportedType: return "feedback_image_error_unsupported"
        case .tooMany: return "feedback_image_error_too_many"
        }
    }

    var localizedMessage: String {
        NSLocalizedString(messageKey, comment: "")
    }
}

/// 可直接上传的图片载荷
struct FeedbackImagePayload: Equatable {
    let data: Data
    let filename: String
    let contentType: String
}

/// 意见反馈选图本地规范化（IOS-APP-DSN-CR-046 §1）。
///
/// 复用 `CommunityComposeImageProcessor` 的归一 / 魔数嗅探 / HEIC→JPEG（quality 0.9/0.6）/ 10MiB 规则，
/// 不改变社区发帖既有行为；仅将结果映射为 Feedback 域类型。
enum FeedbackImageProcessor {

    static let maxImageBytes: Int64 = FeedbackPolicy.maxImageBytes
    static let allowedContentTypes: Set<String> = FeedbackPolicy.allowedImageContentTypes

    static func prepare(data: Data,
                        contentType: String?,
                        filename: String?) -> Result<FeedbackImagePayload, FeedbackImageRejection> {
        guard !data.isEmpty else { return .failure(.empty) }
        guard Int64(data.count) <= maxImageBytes else { return .failure(.tooLarge) }
        switch CommunityComposeImageProcessor.prepare(data: data, contentType: contentType, filename: filename) {
        case let .success(payload):
            return .success(FeedbackImagePayload(data: payload.data,
                                                 filename: payload.filename,
                                                 contentType: payload.contentType))
        case let .failure(reason):
            return .failure(map(reason))
        }
    }

    static func rejection(contentType: String?, size: Int64, currentImageCount: Int) -> FeedbackImageRejection? {
        if size <= 0 { return .empty }
        if size > maxImageBytes { return .tooLarge }
        // HEIC / 其它可解码类型允许入列，由 `prepare` 转码为 JPEG
        if currentImageCount >= FeedbackPolicy.maxImageCount { return .tooMany }
        if let type = FeedbackPolicy.normalizedContentType(contentType),
           !allowedContentTypes.contains(type),
           type != "image/heic" && type != "image/heif" && type != "image/gif" && type != "image/bmp" {
            return .unsupportedType
        }
        return nil
    }

    static func sniffMimeType(_ data: Data) -> String? {
        CommunityComposeImageProcessor.sniffMimeType(data)
    }

    private static func map(_ rejection: CommunityComposeImageRejection) -> FeedbackImageRejection {
        switch rejection {
        case .empty: return .empty
        case .tooLarge: return .tooLarge
        case .unsupportedType: return .unsupportedType
        case .tooMany: return .tooMany
        }
    }
}
