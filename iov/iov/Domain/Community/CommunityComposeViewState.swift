//
//  CommunityComposeViewState.swift
//  iov
//
//  Created by CR IOS-APP-DSN-CR-032 on 2026/12/11.
//

import Foundation

// MARK: - 模式

/// 发帖页模式（IOS-APP-SPEC设计 §40.5）。
///
/// 三种模式共用同一表单，差异只在「是否可带图」「正文是否可空」「提交走哪个接口」：
/// - `create`：发帖，正文 + 图片，两者不能同时为空；
/// - `edit(postId)`：编辑，进入时按 `postId` 拉详情预填正文与图片，正文与图片不能同时为空；
/// - `repost(postId)`：转发，仅附言（可空），不传图片。
enum CommunityComposeMode: Equatable {
    case create
    case edit(postId: String)
    case repost(postId: String)

    /// 编辑 / 转发需要先加载原帖（编辑预填、转发展示摘要）
    var postId: String? {
        switch self {
        case .create:
            return nil
        case let .edit(postId):
            return postId
        case let .repost(postId):
            return postId
        }
    }

    var isCreate: Bool {
        if case .create = self { return true }
        return false
    }

    var isEdit: Bool {
        if case .edit = self { return true }
        return false
    }

    var isRepost: Bool {
        if case .repost = self { return true }
        return false
    }

    /// 是否允许选择 / 上传图片（转发只收附言，不传图片）
    var allowsImages: Bool { !isRepost }

    /// 是否允许选择位置（IOS-APP-DSN-CR-039：发帖 / 编辑可带定位，转发不带）
    var allowsLocation: Bool { !isRepost }

    /// 是否允许从已有话题选择添加至正文（IOS-APP-DSN-CR-040：发帖 / 编辑可带，转发不带，对齐位置）
    var allowsTopics: Bool { !isRepost }

    /// 正文是否可空（仅转发允许纯转发）
    var allowsEmptyContent: Bool { isRepost }
}

// MARK: - 话题选择器状态（IOS-APP-DSN-CR-040 §48.4 / §48.6）

/// 话题选择器页大小（`page` 从 0 起，物理分页）
enum CommunityTopicPicker {
    static let pageSize = 20
}

/// 话题选择器加载状态
enum CommunityTopicPickerState: Equatable {
    case idle
    case loading
    case content
    case empty
    case error(CommunityFailure)
}

// MARK: - 图片状态

/// 单张图片上传状态机：选中 → 申请上传 → 直传 → 确认 → 取得 accessUrl。
enum CommunityComposeImageState: Equatable {
    /// 已校验待上传（尚未发出申请）
    case pending
    /// 链路进行中（申请 / 直传 / 确认任一步）
    case uploading
    /// 已取得 accessUrl，可随正文提交
    case uploaded(accessURL: URL)
    /// 失败：可单张重试或移除，不阻塞整单
    case failed(CommunityFailure)

    var failure: CommunityFailure? {
        if case let .failed(failure) = self { return failure }
        return nil
    }
}

/// 发帖页已选图片（本地字节 + 上传状态）
struct CommunityComposeImageViewState: Identifiable, Equatable {
    let id: String
    /// 已就绪的图片字节（HEIC 等已本地转码为 JPEG）
    let data: Data
    let filename: String
    /// 仅 `image/jpeg` / `image/png` / `image/webp`
    let contentType: String
    var state: CommunityComposeImageState

    var size: Int64 { Int64(data.count) }

    /// 已确认的访问地址（只有 `uploaded` 才有）
    var accessURL: URL? {
        if case let .uploaded(accessURL) = state { return accessURL }
        return nil
    }

    /// 尚未落定：`pending` / `uploading` 都视为进行中，提交需等待
    var isInFlight: Bool {
        switch state {
        case .pending, .uploading:
            return true
        case .uploaded, .failed:
            return false
        }
    }
}

/// 图片本地校验拒绝原因（提示后过滤，不发请求）
enum CommunityComposeImageRejection: Error, Equatable {
    /// 仅允许 JPEG / PNG / WebP（或可本地转码为 JPEG）
    case unsupportedType
    /// 超过后端单张大小上限
    case tooLarge
    /// 超过客户端单次可选张数上限
    case tooMany
    /// 空文件
    case empty

    var messageKey: String {
        switch self {
        case .unsupportedType: return "community_compose_error_image_type"
        case .tooLarge: return "community_compose_error_image_size"
        case .tooMany: return "community_compose_error_image_count"
        case .empty: return "community_compose_error_image_empty"
        }
    }
}

// MARK: - 上传任务与结果

/// 图片上传任务（`POST /image/uploads` 响应，预签名 PUT 凭证）
struct CommunityImageUploadTaskViewState: Equatable {
    let objectId: String
    let objectKey: String?
    /// 绝对预签名地址（含签名 query），直传时原样使用
    let uploadURL: URL
    let httpMethod: String
    let contentType: String
    /// 凭证过期时刻（缺省即 nil，不本地判过期）
    let expiresAt: Date?
}

/// 图片完成确认结果（`accessUrl` 即发帖 `images[]` 的取值）
struct CommunityImageUploadResultViewState: Equatable {
    let objectId: String
    let objectKey: String?
    let accessURL: URL
    let contentType: String?
    let size: Int?
    let status: String?
}

// MARK: - 规则

/// 发帖页纯规则（唯一入口，页面与 Intent 共用；服务端仍以其自身校验兜底）
enum CommunityComposeRules {

    /// 正文长度上限（服务端 `comm.post-max-length` 默认 500，超出返回 104003）
    static let maxContentLength = 500

    /// 单次可选图片张数上限（设计未设硬编码上限，本节收敛为 20 张的产品上限）
    static let maxImageCount = 20

    /// 单张图片大小上限（服务端 `comm.image-max-size-bytes` 默认 10 MiB）
    static let maxImageBytes: Int64 = 10 * 1024 * 1024

    /// 允许上传的图片类型（与 mkt-comm `CommAssetAppService` 白名单一致）
    static let allowedImageContentTypes: Set<String> = ["image/jpeg", "image/png", "image/webp"]

    /// 正文归一：去首尾空白；空串即 nil（不传 `content`，避免用空串冒充正文）
    static func normalizedContent(_ text: String) -> String? {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }

    /// 地点归一：全空视为未定位（nil）；非法地点由 Intent 本地拦截
    static func normalizedLocation(_ location: CommunityPostLocation?) -> CommunityPostLocation? {
        guard let value = location?.normalized, !value.isEmpty else { return nil }
        return value
    }

    /// 正文是否超限（字符数，与 Java `String.length()` 口径一致按字符计）
    static func isContentTooLong(_ text: String) -> Bool {
        text.count > maxContentLength
    }

    /// 已选图片本地校验：返回 nil 表示通过
    static func rejection(contentType: String,
                          size: Int64,
                          currentImageCount: Int) -> CommunityComposeImageRejection? {
        if size <= 0 {
            return .empty
        }
        let normalizedType = contentType.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard allowedImageContentTypes.contains(normalizedType) else {
            return .unsupportedType
        }
        if size > maxImageBytes {
            return .tooLarge
        }
        if currentImageCount >= maxImageCount {
            return .tooMany
        }
        return nil
    }

    /// 是否仍在后台上传（`pending` / `uploading` 均视为未落定）
    static func hasInFlightImages(_ images: [CommunityComposeImageViewState]) -> Bool {
        return images.contains { $0.isInFlight }
    }

    /// 可提交的图片地址（只取确认成功的，失败的图片不参与提交、不阻塞整单）
    static func accessURLs(from images: [CommunityComposeImageViewState]) -> [String] {
        return images.compactMap { $0.accessURL?.absoluteString }
    }

    /// 剩余可选张数
    static func remainingImageSlots(currentImageCount: Int) -> Int {
        return max(maxImageCount - currentImageCount, 0)
    }

    /// 是否可提交：
    /// - 提交中 / 图片仍在上传 → 不可提交（防重复、防空地址）；
    /// - 转发：附言可空，恒可提交；
    /// - 发帖 / 编辑：正文与已确认图片不能同时为空，且正文不得超过 500 字。
    static func canSubmit(mode: CommunityComposeMode,
                          text: String,
                          images: [CommunityComposeImageViewState],
                          isSubmitting: Bool) -> Bool {
        guard !isSubmitting, !hasInFlightImages(images) else { return false }
        if mode.allowsEmptyContent { return true }
        let content = normalizedContent(text)
        if let content = content, isContentTooLong(content) { return false }
        if content == nil && accessURLs(from: images).isEmpty { return false }
        return true
    }
}

// MARK: - 作者本人判定

/// 「作者本人」唯一判定入口（IOS-APP-SPEC设计 §40.5）。
///
/// 编辑 / 删除只对本人开放；`post.userId` 与当前登录 userId 任一缺失一律视为「非本人」，
/// 不回退、不猜测（避免匿名用户拿到写入口）。
enum CommunityAuthorRule {
    static func isAuthor(postUserId: String?, currentUserId: String?) -> Bool {
        guard let postUserId = normalized(postUserId),
              let currentUserId = normalized(currentUserId) else {
            return false
        }
        return postUserId == currentUserId
    }

    private static func normalized(_ value: String?) -> String? {
        guard let value = value else { return nil }
        let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }
}
