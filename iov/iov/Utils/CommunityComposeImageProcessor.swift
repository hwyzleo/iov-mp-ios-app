//
//  CommunityComposeImageProcessor.swift
//  iov
//
//  Created by CR IOS-APP-DSN-CR-032 on 2026/12/11.
//

import Foundation
import UIKit

/// 发帖选图的本地规范化（IOS-APP-SPEC设计 §40.8）。
///
/// mkt-comm 图片上传只接受 `image/jpeg` / `image/png` / `image/webp`，而 iPhone 相册默认是 HEIC。
/// 因此选图后先做一次本地规范化：
/// 1. 已是白名单类型 → 原样上传（不重新编码，避免二次损失）；
/// 2. 可解码的其它格式（HEIC / GIF / BMP…）→ 本地转 JPEG（q0.9，超限再降到 q0.6）；
/// 3. 无法解码 / 转码后仍超单张上限 → 拒绝（提示后过滤，不发请求）。
///
/// 纯函数式实现（输入字节即可判定），便于单测；不做裁剪、不改变画幅。
enum CommunityComposeImageProcessor {

    /// JPEG 转码质量阶梯（与头像上传的收敛策略一致）
    private static let jpegQualities: [CGFloat] = [0.9, 0.6]

    /// 选图规范化：成功返回可直接上传的载荷，失败返回拒绝原因
    static func prepare(data: Data,
                        contentType: String?,
                        filename: String?) -> Result<CommunityComposeImagePayload, CommunityComposeImageRejection> {
        guard !data.isEmpty else { return .failure(.empty) }
        let size = Int64(data.count)
        guard size <= CommunityComposeRules.maxImageBytes else { return .failure(.tooLarge) }

        let declared = normalizedMimeType(contentType) ?? sniffMimeType(data)
        if let mime = declared,
           CommunityComposeRules.allowedImageContentTypes.contains(mime),
           matchesMagicBytes(mime, data) {
            return .success(CommunityComposeImagePayload(data: data,
                                                         filename: makeFilename(base: filename, mime: mime),
                                                         contentType: mime))
        }

        guard let image = UIImage(data: data) else { return .failure(.unsupportedType) }
        for quality in jpegQualities {
            guard let jpeg = image.jpegData(compressionQuality: quality) else { continue }
            if Int64(jpeg.count) <= CommunityComposeRules.maxImageBytes {
                return .success(CommunityComposeImagePayload(data: jpeg,
                                                             filename: makeFilename(base: filename, mime: "image/jpeg"),
                                                             contentType: "image/jpeg"))
            }
        }
        return .failure(.tooLarge)
    }

    // MARK: - Helpers

    private static func normalizedMimeType(_ raw: String?) -> String? {
        guard let raw = raw else { return nil }
        let value = raw.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard !value.isEmpty else { return nil }
        // `image/jpg` 不是标准 MIME，统一归一为 `image/jpeg`
        if value == "image/jpg" || value == "image/pjpeg" { return "image/jpeg" }
        return value
    }

    /// 字节嗅探：类型声明缺失或不可信时以文件头为准
    static func sniffMimeType(_ data: Data) -> String? {
        guard let first = data.first else { return nil }
        if first == 0xFF, data.count >= 3, data[data.startIndex + 1] == 0xD8, data[data.startIndex + 2] == 0xFF {
            return "image/jpeg"
        }
        if data.count >= 8 {
            let pngMagic: [UInt8] = [0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A]
            if Array(data.prefix(8)) == pngMagic { return "image/png" }
        }
        if data.count >= 12 {
            let prefix = Array(data.prefix(12))
            if prefix[0...3] == [0x52, 0x49, 0x46, 0x46], prefix[8...11] == [0x57, 0x45, 0x42, 0x50] {
                return "image/webp"
            }
        }
        return nil
    }

    /// 声明的类型必须与真实字节一致，否则按「其它格式」走转码分支
    private static func matchesMagicBytes(_ mime: String, _ data: Data) -> Bool {
        guard let sniffed = sniffMimeType(data) else { return false }
        return sniffed == mime
    }

    private static func makeFilename(base: String?, mime: String) -> String {
        let ext: String
        switch mime {
        case "image/png": ext = "png"
        case "image/webp": ext = "webp"
        default: ext = "jpg"
        }
        let identifier = UUID().uuidString.lowercased()
        guard let base = base?.trimmingCharacters(in: .whitespacesAndNewlines), !base.isEmpty else {
            return "image-\(identifier).\(ext)"
        }
        return "image-\(identifier)-\(base).\(ext)"
    }
}
