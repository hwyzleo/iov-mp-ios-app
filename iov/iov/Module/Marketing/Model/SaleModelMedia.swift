//
//  SaleModelMedia.swift
//  iov
//
//  Created by CR IOS-APP-DSN-CR-017 on 2026/12/3.
//
//  销售车型媒体派生（IOS-APP-DSN-CR-017 §25.4 / D-017-2 / D-017-4 / D-017-6）
//
//  纯逻辑：由 `SaleModelMp` 的 `video` / `video_cover` / `images` 派生「视频 / 图片 / 占位」，
//  不依赖 SwiftUI，可单测。优先级（D-017-2）：
//    1) `video` 为合法 http(s) 地址 → 视频（`video_cover` 合法时作加载底图）；
//    2) 否则 `images` 中存在合法地址 → 图片（沿用既有首图渲染）；
//    3) 否则 → 占位。
//  非法 / 空白字符串一律视为「不可用」，不得强制解包或渲染空白（D-017-6 兼容旧图片逻辑）。
//

import Foundation

/// 销售车型展示媒体
enum SaleModelMedia: Equatable {
    /// 背景视频（`cover` 为加载完成前的底图，可为空）
    case video(url: URL, cover: URL?)
    /// 图片集（仅保留合法 http(s) 地址，顺序保持服务端顺序）
    case images([URL])
    /// 无可用媒体
    case placeholder

    /// 由 DTO 字段派生媒体（纯函数）
    static func resolve(video: String?,
                        videoCover: String?,
                        images: [String]?) -> SaleModelMedia {
        if let videoURL = remoteURL(video) {
            return .video(url: videoURL, cover: remoteURL(videoCover))
        }
        let validImages = (images ?? []).compactMap { remoteURL($0) }
        if !validImages.isEmpty {
            return .images(validImages)
        }
        return .placeholder
    }

    /// 由销售车型派生媒体
    static func resolve(saleModel: SaleModelMp) -> SaleModelMedia {
        resolve(video: saleModel.video,
                videoCover: saleModel.videoCover,
                images: saleModel.images)
    }

    /// 仅接受绝对 http(s) 地址；空白 / 非法地址返回 nil
    static func remoteURL(_ text: String?) -> URL? {
        guard let text else { return nil }
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty,
              let url = URL(string: trimmed),
              let scheme = url.scheme?.lowercased(),
              scheme == "http" || scheme == "https",
              let host = url.host,
              !host.isEmpty else {
            return nil
        }
        return url
    }
}
