//
//  FeedbackBean.swift
//  iov
//
//  Created by CR IOS-APP-DSN-CR-046 on 2026/12/29.
//

import Foundation

// MARK: - 枚举

/// 反馈类型（MKT-CRM 枚举：FUNCTION_ISSUE / USAGE_SUGGESTION / SERVICE_ISSUE / OTHER）
enum FeedbackType: Equatable {
    case functionIssue
    case usageSuggestion
    case serviceIssue
    case other
    case unknown(String)

    init(raw: String?) {
        let value = (raw ?? "").trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
        switch value {
        case "FUNCTION_ISSUE": self = .functionIssue
        case "USAGE_SUGGESTION": self = .usageSuggestion
        case "SERVICE_ISSUE": self = .serviceIssue
        case "OTHER": self = .other
        default: self = .unknown(value)
        }
    }

    var rawValue: String {
        switch self {
        case .functionIssue: return "FUNCTION_ISSUE"
        case .usageSuggestion: return "USAGE_SUGGESTION"
        case .serviceIssue: return "SERVICE_ISSUE"
        case .other: return "OTHER"
        case let .unknown(raw): return raw
        }
    }

    /// 可提交类型（四选一，未知枚举不可提交）
    var isSelectable: Bool {
        switch self {
        case .functionIssue, .usageSuggestion, .serviceIssue, .other:
            return true
        case .unknown:
            return false
        }
    }

    static let allSelectable: [FeedbackType] = [.functionIssue, .usageSuggestion, .serviceIssue, .other]
}

/// 反馈状态（MKT-CRM 枚举：SUBMITTED / PROCESSING / COMPLETED）
enum FeedbackStatus: Equatable {
    case submitted
    case processing
    case completed
    case unknown(String)

    init(raw: String?) {
        let value = (raw ?? "").trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
        switch value {
        case "SUBMITTED": self = .submitted
        case "PROCESSING": self = .processing
        case "COMPLETED": self = .completed
        default: self = .unknown(value)
        }
    }

    var rawValue: String {
        switch self {
        case .submitted: return "SUBMITTED"
        case .processing: return "PROCESSING"
        case .completed: return "COMPLETED"
        case let .unknown(raw): return raw
        }
    }
}

// MARK: - 图片上传

/// 图片上传申请请求体（`POST /images/uploads`）
struct FeedbackUploadRequestDTO: Codable, Equatable {
    var originalFilename: String
    var contentType: String
    var size: Int64

    var parameters: [String: Any] {
        [
            "originalFilename": originalFilename,
            "contentType": contentType,
            "size": size
        ]
    }
}

/// 图片上传申请响应（预签名 PUT 地址）
struct FeedbackUploadDTO: Codable, Equatable {
    var objectId: String
    var objectKey: String?
    var uploadUrl: String
    var httpMethod: String?
    var contentType: String?
    /// 服务端返回的 epoch 毫秒 / 秒或 ISO-8601 文本，解析交给 `TspManager.parseTimestamp`
    var expiresAtText: String?

    enum CodingKeys: String, CodingKey {
        case objectId, objectKey, uploadUrl, httpMethod, contentType
        case expiresAtText = "expiresAt"
    }

    init(objectId: String = "",
         objectKey: String? = nil,
         uploadUrl: String = "",
         httpMethod: String? = nil,
         contentType: String? = nil,
         expiresAtText: String? = nil) {
        self.objectId = objectId
        self.objectKey = objectKey
        self.uploadUrl = uploadUrl
        self.httpMethod = httpMethod
        self.contentType = contentType
        self.expiresAtText = expiresAtText
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        objectId = TolerantNumber.nonEmptyString(container, forKey: .objectId) ?? ""
        objectKey = TolerantNumber.nonEmptyString(container, forKey: .objectKey)
        uploadUrl = TolerantNumber.nonEmptyString(container, forKey: .uploadUrl) ?? ""
        httpMethod = TolerantNumber.nonEmptyString(container, forKey: .httpMethod)
        contentType = TolerantNumber.nonEmptyString(container, forKey: .contentType)
        expiresAtText = TolerantNumber.timestampText(container, forKey: .expiresAtText)
    }

    var expiresAt: Date? {
        guard let expiresAtText else { return nil }
        return TspManager.parseTimestamp(from: expiresAtText)
    }

    var uploadURL: URL? {
        guard let url = URL(string: uploadUrl),
              let scheme = url.scheme?.lowercased(),
              scheme == "http" || scheme == "https",
              let host = url.host, !host.isEmpty else {
            return nil
        }
        return url
    }

    var isValid: Bool {
        !objectId.isEmpty && uploadURL != nil
    }
}

/// 图片上传确认响应（`POST /images/uploads/{objectId}/complete`）
struct FeedbackUploadCompleteDTO: Codable, Equatable {
    var objectId: String
    var contentType: String?
    var sizeBytes: Int64
    var statusRaw: String

    enum CodingKeys: String, CodingKey {
        case objectId, contentType, sizeBytes
        case statusRaw = "status"
    }

    init(objectId: String = "",
         contentType: String? = nil,
         sizeBytes: Int64 = 0,
         statusRaw: String = "") {
        self.objectId = objectId
        self.contentType = contentType
        self.sizeBytes = sizeBytes
        self.statusRaw = statusRaw
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        objectId = TolerantNumber.nonEmptyString(container, forKey: .objectId) ?? ""
        contentType = TolerantNumber.nonEmptyString(container, forKey: .contentType)
        sizeBytes = TolerantNumber.int64(container, forKey: .sizeBytes) ?? 0
        statusRaw = TolerantNumber.nonEmptyString(container, forKey: .statusRaw) ?? ""
    }

    var isUploaded: Bool {
        statusRaw.trimmingCharacters(in: .whitespacesAndNewlines).uppercased() == "UPLOADED"
    }
}

// MARK: - 创建反馈

/// 创建反馈请求体（`POST ""`，不传 vehicleId / orderId）
struct FeedbackCreateRequestDTO: Codable, Equatable {
    var typeRaw: String
    var content: String
    var contact: String?
    var imageIds: [String]?

    enum CodingKeys: String, CodingKey {
        case typeRaw = "type"
        case content, contact, imageIds
    }

    init(typeRaw: String, content: String, contact: String? = nil, imageIds: [String]? = nil) {
        self.typeRaw = typeRaw
        self.content = content
        self.contact = contact
        self.imageIds = imageIds
    }

    init(type: FeedbackType, content: String, contact: String? = nil, imageIds: [String]? = nil) {
        self.init(typeRaw: type.rawValue, content: content, contact: contact, imageIds: imageIds)
    }

    /// 请求体：contact 为空省略、imageIds 去重且最多 4 个；不携带车辆/订单关联字段
    var parameters: [String: Any] {
        var body: [String: Any] = [
            "type": typeRaw,
            "content": content
        ]
        if let contact = contact?.trimmingCharacters(in: .whitespacesAndNewlines), !contact.isEmpty {
            body["contact"] = contact
        }
        let normalizedIds = Self.normalizedImageIds(imageIds ?? [])
        if !normalizedIds.isEmpty {
            body["imageIds"] = normalizedIds
        }
        return body
    }

    /// 去空白、去空串、按原顺序去重、最多 4 个
    static func normalizedImageIds(_ ids: [String]) -> [String] {
        var seen = Set<String>()
        var result: [String] = []
        for raw in ids {
            let value = raw.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !value.isEmpty, !seen.contains(value) else { continue }
            seen.insert(value)
            result.append(value)
            if result.count >= FeedbackPolicy.maxImageCount { break }
        }
        return result
    }
}

/// 创建反馈响应（`{feedbackNo, status, createdAt}`）
struct FeedbackCreateResultDTO: Codable, Equatable {
    var feedbackNo: String
    var statusRaw: String
    var createdAtText: String?

    enum CodingKeys: String, CodingKey {
        case feedbackNo
        case statusRaw = "status"
        case createdAtText = "createdAt"
    }

    init(feedbackNo: String = "", statusRaw: String = "", createdAtText: String? = nil) {
        self.feedbackNo = feedbackNo
        self.statusRaw = statusRaw
        self.createdAtText = createdAtText
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        feedbackNo = TolerantNumber.nonEmptyString(container, forKey: .feedbackNo) ?? ""
        statusRaw = TolerantNumber.nonEmptyString(container, forKey: .statusRaw) ?? ""
        createdAtText = TolerantNumber.timestampText(container, forKey: .createdAtText)
    }

    var status: FeedbackStatus { FeedbackStatus(raw: statusRaw) }

    var createdAt: Date? {
        guard let createdAtText else { return nil }
        return TspManager.parseTimestamp(from: createdAtText)
    }

    var isValid: Bool { !feedbackNo.isEmpty }
}

// MARK: - 列表 / 详情 / 分页

/// 我的反馈列表条目（`GET ""` 的 items[]）
struct FeedbackListItemDTO: Codable, Equatable {
    var feedbackNo: String
    var typeRaw: String
    var contentSummary: String
    var statusRaw: String
    var createdAtText: String?
    /// 服务端如额外回传正文可用于摘要兜底；非契约字段，缺失为 nil
    var content: String?

    enum CodingKeys: String, CodingKey {
        case feedbackNo
        case typeRaw = "type"
        case contentSummary
        case statusRaw = "status"
        case createdAtText = "createdAt"
        case content
    }

    init(feedbackNo: String = "",
         typeRaw: String = "",
         contentSummary: String = "",
         statusRaw: String = "",
         createdAtText: String? = nil,
         content: String? = nil) {
        self.feedbackNo = feedbackNo
        self.typeRaw = typeRaw
        self.contentSummary = contentSummary
        self.statusRaw = statusRaw
        self.createdAtText = createdAtText
        self.content = content
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let parsedNo = TolerantNumber.nonEmptyString(container, forKey: .feedbackNo) ?? ""
        guard !parsedNo.isEmpty else {
            throw DecodingError.dataCorruptedError(forKey: .feedbackNo,
                                                   in: container,
                                                   debugDescription: "missing feedbackNo")
        }
        feedbackNo = parsedNo
        typeRaw = TolerantNumber.nonEmptyString(container, forKey: .typeRaw) ?? ""
        contentSummary = (try? container.decode(String.self, forKey: .contentSummary)) ?? ""
        statusRaw = TolerantNumber.nonEmptyString(container, forKey: .statusRaw) ?? ""
        createdAtText = TolerantNumber.timestampText(container, forKey: .createdAtText)
        content = TolerantNumber.nonEmptyString(container, forKey: .content)
    }

    var type: FeedbackType { FeedbackType(raw: typeRaw) }
    var status: FeedbackStatus { FeedbackStatus(raw: statusRaw) }
    var createdAt: Date? {
        guard let createdAtText else { return nil }
        return TspManager.parseTimestamp(from: createdAtText)
    }
    var isValid: Bool { !feedbackNo.isEmpty }
}

/// 反馈详情图片（短签名 URL 仅内存使用，不落盘 / 不打印）
struct FeedbackImageDTO: Codable, Equatable {
    var imageId: String
    var contentType: String?
    var sizeBytes: Int64
    var sortNo: Int
    var url: String?
    var urlExpiresAtText: String?

    enum CodingKeys: String, CodingKey {
        case imageId, contentType, sizeBytes, sortNo, url
        case urlExpiresAtText = "urlExpiresAt"
    }

    init(imageId: String = "",
         contentType: String? = nil,
         sizeBytes: Int64 = 0,
         sortNo: Int = 0,
         url: String? = nil,
         urlExpiresAtText: String? = nil) {
        self.imageId = imageId
        self.contentType = contentType
        self.sizeBytes = sizeBytes
        self.sortNo = sortNo
        self.url = url
        self.urlExpiresAtText = urlExpiresAtText
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        let parsedId = TolerantNumber.nonEmptyString(container, forKey: .imageId) ?? ""
        guard !parsedId.isEmpty else {
            throw DecodingError.dataCorruptedError(forKey: .imageId,
                                                   in: container,
                                                   debugDescription: "missing imageId")
        }
        imageId = parsedId
        contentType = TolerantNumber.nonEmptyString(container, forKey: .contentType)
        sizeBytes = TolerantNumber.int64(container, forKey: .sizeBytes) ?? 0
        sortNo = Int(TolerantNumber.int64(container, forKey: .sortNo) ?? 0)
        url = TolerantNumber.nonEmptyString(container, forKey: .url)
        urlExpiresAtText = TolerantNumber.timestampText(container, forKey: .urlExpiresAtText)
    }

    var urlExpiresAt: Date? {
        guard let urlExpiresAtText else { return nil }
        return TspManager.parseTimestamp(from: urlExpiresAtText)
    }

    var imageURL: URL? {
        guard let url = url,
              let parsed = URL(string: url),
              let scheme = parsed.scheme?.lowercased(),
              scheme == "http" || scheme == "https",
              let host = parsed.host, !host.isEmpty else {
            return nil
        }
        return parsed
    }
}

/// 反馈详情（`GET /{feedbackNo}`）
struct FeedbackDetailDTO: Codable, Equatable {
    var feedbackNo: String
    var typeRaw: String
    var content: String
    var contact: String?
    var source: String?
    var statusRaw: String
    var handleResult: String?
    var createdAtText: String?
    var updatedAtText: String?
    var images: [FeedbackImageDTO]

    enum CodingKeys: String, CodingKey {
        case feedbackNo
        case typeRaw = "type"
        case content, contact, source
        case statusRaw = "status"
        case handleResult
        case createdAtText = "createdAt"
        case updatedAtText = "updatedAt"
        case images
    }

    init(feedbackNo: String = "",
         typeRaw: String = "",
         content: String = "",
         contact: String? = nil,
         source: String? = nil,
         statusRaw: String = "",
         handleResult: String? = nil,
         createdAtText: String? = nil,
         updatedAtText: String? = nil,
         images: [FeedbackImageDTO] = []) {
        self.feedbackNo = feedbackNo
        self.typeRaw = typeRaw
        self.content = content
        self.contact = contact
        self.source = source
        self.statusRaw = statusRaw
        self.handleResult = handleResult
        self.createdAtText = createdAtText
        self.updatedAtText = updatedAtText
        self.images = images
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        feedbackNo = TolerantNumber.nonEmptyString(container, forKey: .feedbackNo) ?? ""
        typeRaw = TolerantNumber.nonEmptyString(container, forKey: .typeRaw) ?? ""
        content = (try? container.decode(String.self, forKey: .content)) ?? ""
        contact = TolerantNumber.nonEmptyString(container, forKey: .contact)
        source = TolerantNumber.nonEmptyString(container, forKey: .source)
        statusRaw = TolerantNumber.nonEmptyString(container, forKey: .statusRaw) ?? ""
        handleResult = TolerantNumber.nonEmptyString(container, forKey: .handleResult)
        createdAtText = TolerantNumber.timestampText(container, forKey: .createdAtText)
        updatedAtText = TolerantNumber.timestampText(container, forKey: .updatedAtText)
        // 元素级容错：非法元素丢弃，不影响其它图片
        images = TolerantArrayDecoding.decode(container, forKey: .images)
    }

    var type: FeedbackType { FeedbackType(raw: typeRaw) }
    var status: FeedbackStatus { FeedbackStatus(raw: statusRaw) }
    var createdAt: Date? {
        guard let createdAtText else { return nil }
        return TspManager.parseTimestamp(from: createdAtText)
    }
    var updatedAt: Date? {
        guard let updatedAtText else { return nil }
        return TspManager.parseTimestamp(from: updatedAtText)
    }
    var isValid: Bool { !feedbackNo.isEmpty }
}

/// 泛型分页响应（`{items,total,page,size}`）
struct FeedbackPageDTO<Item: Codable & Equatable>: Codable, Equatable {
    var items: [Item]
    var total: Int64
    var page: Int
    var size: Int

    enum CodingKeys: String, CodingKey {
        case items, total, page, size
    }

    init(items: [Item] = [], total: Int64 = 0, page: Int = 0, size: Int = 10) {
        self.items = items
        self.total = total
        self.page = page
        self.size = size
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        items = TolerantArrayDecoding.decode(container, forKey: .items)
        total = max(TolerantNumber.int64(container, forKey: .total) ?? 0, 0)
        page = max(Int(TolerantNumber.int64(container, forKey: .page) ?? 0), 0)
        size = max(Int(TolerantNumber.int64(container, forKey: .size) ?? 0), 0)
    }
}
