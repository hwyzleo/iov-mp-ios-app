//
//  FeedbackAPI.swift
//  iov
//
//  Created by CR IOS-APP-DSN-CR-046 on 2026/12/29.
//

import Foundation
import Alamofire

/// 意见反馈域端点（IOS-APP-DSN-CR-046 §1 / §2，MKT-CRM-DSN-CR-003 契约）。
///
/// 基础路径 `/api/mobile/crm/v1/feedback`：
/// - 图片申请 `POST /images/uploads`
/// - 图片确认 `POST /images/uploads/{objectId}/complete`
/// - 图片删除 `DELETE /images/{objectId}`
/// - 创建反馈 `POST ""`（Header `Idempotency-Key`）
/// - 我的反馈列表 `GET ""?page=&size=`
/// - 反馈详情 `GET /{feedbackNo}`
enum FeedbackEndpoint: APIEndpoint {
    case imageUploadGenerate(FeedbackUploadRequestDTO)
    case imageUploadComplete(objectId: String)
    case imageDelete(objectId: String)
    case create(request: FeedbackCreateRequestDTO, idempotencyKey: String)
    case list(page: Int, size: Int)
    case detail(feedbackNo: String)

    var path: String {
        switch self {
        case .imageUploadGenerate:
            return FeedbackAPI.feedbackBasePath + "/images/uploads"
        case let .imageUploadComplete(objectId):
            return FeedbackAPI.feedbackBasePath + "/images/uploads/" + APIPath.encodePathSegment(objectId) + "/complete"
        case let .imageDelete(objectId):
            return FeedbackAPI.feedbackBasePath + "/images/" + APIPath.encodePathSegment(objectId)
        case .create, .list:
            return FeedbackAPI.feedbackBasePath
        case let .detail(feedbackNo):
            return FeedbackAPI.feedbackBasePath + "/" + APIPath.encodePathSegment(feedbackNo)
        }
    }

    var method: APIHTTPMethod {
        switch self {
        case .imageUploadGenerate, .imageUploadComplete, .create:
            return .post
        case .imageDelete:
            return .delete
        case .list, .detail:
            return .get
        }
    }

    var parameters: Parameters {
        switch self {
        case let .imageUploadGenerate(request):
            return request.parameters
        case .imageUploadComplete, .imageDelete, .detail:
            return [:]
        case let .create(request, _):
            return request.parameters
        case let .list(page, size):
            return [
                "page": max(page, 0),
                "size": min(max(size, 1), FeedbackAPI.feedbackMaxPageSize)
            ]
        }
    }

    var extraHeaders: HTTPHeaders? {
        switch self {
        case let .create(_, idempotencyKey):
            return ["Idempotency-Key": idempotencyKey]
        default:
            return nil
        }
    }

    var logResponseBody: Bool {
        // 反馈内容 / 联系方式 / 签名 URL 属敏感业务数据，不打印响应体
        false
    }

    var logRequestDetails: Bool {
        // 创建反馈含正文 / 联系方式，请求头含 Idempotency-Key，不打印请求参数与请求头
        false
    }

    var authMode: APIAuthMode { .standard }
}

/// 意见反馈域 API 客户端（6 个端点，基础路径 `/api/mobile/crm/v1/feedback`）
struct FeedbackAPI {

    static let feedbackBasePath = "/api/mobile/crm/v1/feedback"
    static let feedbackDefaultPageSize = 10
    static let feedbackMaxPageSize = 50

    private let client: any APIClientProtocol

    init(client: any APIClientProtocol = AppDependencies.shared.apiClient) {
        self.client = client
    }

    /// 申请图片上传（`POST /images/uploads`，返回 EDD-OSS 预签名 PUT 地址）
    func feedbackImageUploadGenerate(_ request: FeedbackUploadRequestDTO) async -> Result<TspManager.MetadataEnvelope<FeedbackUploadDTO>, Error> {
        await client.sendWithMetadata(FeedbackEndpoint.imageUploadGenerate(request), as: FeedbackUploadDTO.self)
    }

    /// 确认图片上传（`POST /images/uploads/{objectId}/complete`）
    func feedbackImageUploadComplete(objectId: String) async -> Result<TspManager.MetadataEnvelope<FeedbackUploadCompleteDTO>, Error> {
        await client.sendWithMetadata(FeedbackEndpoint.imageUploadComplete(objectId: objectId), as: FeedbackUploadCompleteDTO.self)
    }

    /// 删除未提交的图片（`DELETE /images/{objectId}`，幂等）
    func feedbackImageDelete(objectId: String) async -> Result<TspManager.MetadataEnvelope<NoReply>, Error> {
        await client.sendWithMetadata(FeedbackEndpoint.imageDelete(objectId: objectId), as: NoReply.self)
    }

    /// 创建反馈（`POST ""`，Header 携带 `Idempotency-Key`）
    func feedbackCreate(request: FeedbackCreateRequestDTO,
                        idempotencyKey: String) async -> Result<TspManager.MetadataEnvelope<FeedbackCreateResultDTO>, Error> {
        await client.sendWithMetadata(FeedbackEndpoint.create(request: request, idempotencyKey: idempotencyKey),
                                      as: FeedbackCreateResultDTO.self)
    }

    /// 我的反馈列表分页（`GET ""`，page 0 基）
    func feedbackList(page: Int,
                      size: Int = FeedbackAPI.feedbackDefaultPageSize) async -> Result<TspManager.MetadataEnvelope<FeedbackPageDTO<FeedbackListItemDTO>>, Error> {
        await client.sendWithMetadata(FeedbackEndpoint.list(page: FeedbackPaging.clampPage(page),
                                                            size: FeedbackPaging.clampPageSize(size)),
                                      as: FeedbackPageDTO<FeedbackListItemDTO>.self)
    }

    /// 反馈详情（`GET /{feedbackNo}`）
    func feedbackDetail(feedbackNo: String) async -> Result<TspManager.MetadataEnvelope<FeedbackDetailDTO>, Error> {
        await client.sendWithMetadata(FeedbackEndpoint.detail(feedbackNo: feedbackNo),
                                      as: FeedbackDetailDTO.self)
    }

    /// 预签名地址二进制直传（绝对 URL，仅携带 Content-Type，不带业务鉴权头）
    func feedbackImagePutBinary(url: String,
                                data: Data,
                                contentType: String) async -> Result<Int, Error> {
        await client.putBinary(url: url, data: data, contentType: contentType)
    }
}
