//
//  FeedbackServiceProtocol.swift
//  iov
//
//  Created by CR IOS-APP-DSN-CR-046 on 2026/12/29.
//

import Foundation

/// 意见反馈服务（`/api/mobile/crm/v1/feedback`，IOS-APP-DSN-CR-046 §1/§2）。
///
/// 只保留 Protocol + Real：不提供 mock 成功实现；
/// 失败统一为 `FeedbackFailure`，调用方只消费分类结果与文案 key。
protocol FeedbackServiceProtocol {
    /// 申请图片上传（`POST /images/uploads`）
    func requestImageUpload(_ request: FeedbackUploadRequestDTO,
                            completion: @escaping (Result<FeedbackUploadDTO, FeedbackFailure>) -> Void)
    /// 预签名地址直传（仅 Content-Type，无业务鉴权头）
    func uploadImageBinary(url: String,
                           data: Data,
                           contentType: String,
                           completion: @escaping (Result<Int, FeedbackFailure>) -> Void)
    /// 完成图片上传确认（`POST /images/uploads/{objectId}/complete`）
    func completeImageUpload(objectId: String,
                             completion: @escaping (Result<FeedbackUploadCompleteDTO, FeedbackFailure>) -> Void)
    /// 删除未提交图片（`DELETE /images/{objectId}`，幂等）
    func deleteImage(objectId: String,
                     completion: @escaping (Result<Void, FeedbackFailure>) -> Void)
    /// 创建反馈（`POST ""` + Idempotency-Key）
    func submitFeedback(_ request: FeedbackCreateRequestDTO,
                        idempotencyKey: String,
                        completion: @escaping (Result<FeedbackCreateResultDTO, FeedbackFailure>) -> Void)
    /// 我的反馈列表分页（`GET ""`，page 0 基）
    func loadList(page: Int,
                  size: Int,
                  completion: @escaping (Result<FeedbackPageDTO<FeedbackListItemDTO>, FeedbackFailure>) -> Void)
    /// 反馈详情（`GET /{feedbackNo}`）
    func loadDetail(feedbackNo: String,
                    completion: @escaping (Result<FeedbackDetailDTO, FeedbackFailure>) -> Void)
}

/// 反馈分页口径：服务端默认 10 / 上限 50 / page 0 基
enum FeedbackPaging {
    static let defaultPageSize = FeedbackAPI.feedbackDefaultPageSize
    static let maxPageSize = FeedbackAPI.feedbackMaxPageSize

    static func clampPage(_ page: Int) -> Int {
        max(page, 0)
    }

    static func clampPageSize(_ size: Int) -> Int {
        min(max(size, 1), maxPageSize)
    }
}
