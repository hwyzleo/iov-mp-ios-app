//
//  FeedbackPolicy.swift
//  iov
//
//  Created by CR IOS-APP-DSN-CR-046 on 2026/12/29.
//

import Foundation

/// 本地校验失败（零请求拦截）
enum FeedbackValidationError: Error, Equatable {
    case typeRequired
    case contentEmpty
    case contentTooLong
    case contactTooLong

    /// 本地化文案 key
    var messageKey: String {
        switch self {
        case .typeRequired: return "feedback_validation_type_required"
        case .contentEmpty: return "feedback_validation_content_empty"
        case .contentTooLong: return "feedback_validation_content_too_long"
        case .contactTooLong: return "feedback_validation_contact_too_long"
        }
    }

    var localizedMessage: String {
        NSLocalizedString(messageKey, comment: "")
    }
}

/// 意见反馈业务规则（纯函数，可单测）。
///
/// 口径：
/// - 内容 trim 后 Unicode 码点 `unicodeScalars.count` 1...1000（与后端 codePoint 口径一致）；
/// - 联系方式 trim 后选填，≤ 100 码点；
/// - 类型四选一必填；截图最多 4 张，单张 ≤ 10 MiB，仅 JPEG/PNG/WebP；
/// - `Idempotency-Key` 8...64 位 `[A-Za-z0-9_-]`。
enum FeedbackPolicy {

    static let maxContentLength = 1000
    static let maxContactLength = 100
    static let maxImageCount = 4
    static let maxImageBytes: Int64 = 10 * 1024 * 1024
    static let maxFilenameLength = 255
    static let allowedImageContentTypes: Set<String> = ["image/jpeg", "image/png", "image/webp"]
    static let minIdempotencyKeyLength = 8
    static let maxIdempotencyKeyLength = 64

    static func trimmed(_ text: String) -> String {
        text.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    /// Unicode 码点计数（非 UTF-16 / 非字形簇）
    static func codePointCount(_ text: String) -> Int {
        text.unicodeScalars.count
    }

    /// 内容归一：仅去首尾空白，保留内部换行与原意
    static func normalizedContent(_ text: String) -> String {
        trimmed(text)
    }

    /// 联系方式归一：空串 → nil（不传 / 传 null）
    static func normalizedContact(_ text: String) -> String? {
        let value = trimmed(text)
        return value.isEmpty ? nil : value
    }

    /// 表单本地校验：nil 表示通过
    static func validate(type: FeedbackType?, content: String, contact: String) -> FeedbackValidationError? {
        guard let type = type, type.isSelectable else {
            return .typeRequired
        }
        let normalized = normalizedContent(content)
        if normalized.isEmpty {
            return .contentEmpty
        }
        if codePointCount(normalized) > maxContentLength {
            return .contentTooLong
        }
        let trimmedContact = trimmed(contact)
        if codePointCount(trimmedContact) > maxContactLength {
            return .contactTooLong
        }
        return nil
    }

    /// 校验幂等键合法性（8~64 位 `[A-Za-z0-9_-]`）
    static func isValidIdempotencyKey(_ key: String) -> Bool {
        guard key.count >= minIdempotencyKeyLength, key.count <= maxIdempotencyKeyLength else {
            return false
        }
        return key.unicodeScalars.allSatisfy { scalar in
            (scalar.value >= 48 && scalar.value <= 57)
                || (scalar.value >= 65 && scalar.value <= 90)
                || (scalar.value >= 97 && scalar.value <= 122)
                || scalar.value == 45
                || scalar.value == 95
        }
    }

    /// 生成合法幂等键（UUID 去连字符，32 位小写十六进制）
    static func generateIdempotencyKey() -> String {
        UUID().uuidString.replacingOccurrences(of: "-", with: "").lowercased()
    }

    /// 图片 MIME 归一（`image/jpg` → `image/jpeg`）
    static func normalizedContentType(_ raw: String?) -> String? {
        guard let raw = raw else { return nil }
        let value = raw.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !value.isEmpty else { return nil }
        if value == "image/jpg" || value == "image/pjpeg" { return "image/jpeg" }
        return value
    }

    static func isAllowedImageContentType(_ raw: String?) -> Bool {
        guard let normalized = normalizedContentType(raw) else { return false }
        return allowedImageContentTypes.contains(normalized)
    }

    /// 文件名本地校验：1..255
    static func isValidFilename(_ filename: String) -> Bool {
        let value = trimmed(filename)
        return !value.isEmpty && codePointCount(value) <= maxFilenameLength
    }

    /// 图片数量校验：返回 nil 表示可继续加入
    static func imageCountRejection(currentCount: Int, adding: Int = 1) -> FeedbackImageRejection? {
        if adding <= 0 { return nil }
        if currentCount + adding <= maxImageCount { return nil }
        return .tooMany
    }

    /// 剩余名额
    static func remainingImageSlots(currentCount: Int) -> Int {
        max(maxImageCount - currentCount, 0)
    }

    /// 图片 ID 归一（去重、限制 4 个）
    static func normalizedImageIds(_ ids: [String]) -> [String] {
        FeedbackCreateRequestDTO.normalizedImageIds(ids)
    }
}
