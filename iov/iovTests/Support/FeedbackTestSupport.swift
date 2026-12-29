//
//  FeedbackTestSupport.swift
//  iovTests
//
//  Created by CR IOS-APP-DSN-CR-046 on 2026/12/29.
//

import Foundation
import XCTest
@testable import iov

// MARK: - 响应包络

func feedbackEnvelope(data: Any? = nil, code: String = "000000", message: String? = nil) -> Data {
    var payload: [String: Any] = [
        "code": code,
        "message": message ?? (code == "000000" ? "ok" : "error"),
        "ts": 1_700_000_000_000,
        "timestamp": 1_700_000_000_000
    ]
    if let data = data {
        payload["data"] = data
    }
    return try! JSONSerialization.data(withJSONObject: payload)
}

// MARK: - 夹具

func feedbackUploadJSON(objectId: Any = "obj-1",
                        objectKey: Any? = "feedback/2026/obj-1.jpg",
                        uploadUrl: Any = "https://oss.example.com/upload?sign=secret",
                        httpMethod: Any? = "PUT",
                        contentType: Any? = "image/jpeg",
                        expiresAt: Any? = 1_700_000_600_000) -> [String: Any] {
    var payload: [String: Any] = [
        "objectId": objectId,
        "uploadUrl": uploadUrl
    ]
    if let objectKey = objectKey { payload["objectKey"] = objectKey }
    if let httpMethod = httpMethod { payload["httpMethod"] = httpMethod }
    if let contentType = contentType { payload["contentType"] = contentType }
    if let expiresAt = expiresAt { payload["expiresAt"] = expiresAt }
    return payload
}

func feedbackUploadCompleteJSON(objectId: Any = "obj-1",
                                contentType: Any? = "image/jpeg",
                                sizeBytes: Any = 2048,
                                status: Any = "UPLOADED") -> [String: Any] {
    var payload: [String: Any] = [
        "objectId": objectId,
        "sizeBytes": sizeBytes,
        "status": status
    ]
    if let contentType = contentType { payload["contentType"] = contentType }
    return payload
}

func feedbackCreateJSON(feedbackNo: Any = "cfb_1",
                        status: Any = "SUBMITTED",
                        createdAt: Any? = "2026-12-29T10:00:00Z") -> [String: Any] {
    var payload: [String: Any] = [
        "feedbackNo": feedbackNo,
        "status": status
    ]
    if let createdAt = createdAt { payload["createdAt"] = createdAt }
    return payload
}

func feedbackListItemJSON(feedbackNo: Any = "cfb_1",
                          type: Any = "FUNCTION_ISSUE",
                          contentSummary: Any? = "摘要",
                          status: Any = "SUBMITTED",
                          createdAt: Any? = "2026-12-29T10:00:00Z",
                          content: Any? = nil) -> [String: Any] {
    var payload: [String: Any] = [
        "feedbackNo": feedbackNo,
        "type": type,
        "status": status
    ]
    if let contentSummary = contentSummary { payload["contentSummary"] = contentSummary }
    if let createdAt = createdAt { payload["createdAt"] = createdAt }
    if let content = content { payload["content"] = content }
    return payload
}

func feedbackImageJSON(imageId: Any = "obj-1",
                       contentType: Any? = "image/jpeg",
                       sizeBytes: Any = 2048,
                       sortNo: Any = 1,
                       url: Any? = "https://cdn.example.com/img/obj-1.jpg?sign=secret",
                       urlExpiresAt: Any? = 1_700_000_600_000) -> [String: Any] {
    var payload: [String: Any] = [
        "imageId": imageId,
        "sizeBytes": sizeBytes,
        "sortNo": sortNo
    ]
    if let contentType = contentType { payload["contentType"] = contentType }
    if let url = url { payload["url"] = url }
    if let urlExpiresAt = urlExpiresAt { payload["urlExpiresAt"] = urlExpiresAt }
    return payload
}

func feedbackDetailJSON(feedbackNo: Any = "cfb_1",
                        type: Any = "FUNCTION_ISSUE",
                        content: Any = "无法登录\n请协助处理 <script>alert(1)</script>",
                        contact: Any? = "13800000000",
                        source: Any? = "APP",
                        status: Any = "PROCESSING",
                        handleResult: Any? = nil,
                        createdAt: Any? = "2026-12-29T10:00:00Z",
                        updatedAt: Any? = "2026-12-29T11:00:00Z",
                        images: [Any] = []) -> [String: Any] {
    var payload: [String: Any] = [
        "feedbackNo": feedbackNo,
        "type": type,
        "content": content,
        "status": status,
        "images": images
    ]
    if let contact = contact { payload["contact"] = contact }
    if let source = source { payload["source"] = source }
    if let handleResult = handleResult { payload["handleResult"] = handleResult }
    if let createdAt = createdAt { payload["createdAt"] = createdAt }
    if let updatedAt = updatedAt { payload["updatedAt"] = updatedAt }
    return payload
}

func feedbackPageJSON(items: [Any], total: Any = 0, page: Any = 0, size: Any = 10) -> [String: Any] {
    ["items": items, "total": total, "page": page, "size": size]
}

func makeFeedbackUpload(objectId: String = "obj-1",
                        url: String = "https://oss.example.com/upload?sign=secret",
                        contentType: String = "image/jpeg") -> FeedbackUploadDTO {
    FeedbackUploadDTO(objectId: objectId,
                      objectKey: "feedback/\(objectId).jpg",
                      uploadUrl: url,
                      httpMethod: "PUT",
                      contentType: contentType,
                      expiresAtText: "1700000600000")
}

func makeFeedbackListItem(feedbackNo: String = "cfb_1",
                          typeRaw: String = "FUNCTION_ISSUE",
                          contentSummary: String = "摘要",
                          statusRaw: String = "SUBMITTED",
                          createdAtText: String? = "2026-12-29T10:00:00Z") -> FeedbackListItemDTO {
    FeedbackListItemDTO(feedbackNo: feedbackNo,
                        typeRaw: typeRaw,
                        contentSummary: contentSummary,
                        statusRaw: statusRaw,
                        createdAtText: createdAtText)
}

// MARK: - 服务替身（仅 MVI / Login 单测；生产链路无 mock 实现）

final class FakeFeedbackService: FeedbackServiceProtocol {

    var requestUploadResult: Result<FeedbackUploadDTO, FeedbackFailure> = .success(makeFeedbackUpload())
    var uploadBinaryResult: Result<Int, FeedbackFailure> = .success(200)
    var completeResult: Result<FeedbackUploadCompleteDTO, FeedbackFailure> = .success(
        FeedbackUploadCompleteDTO(objectId: "obj-1", contentType: "image/jpeg", sizeBytes: 2048, statusRaw: "UPLOADED"))
    var deleteResult: Result<Void, FeedbackFailure> = .success(())
    var submitResult: Result<FeedbackCreateResultDTO, FeedbackFailure> = .success(
        FeedbackCreateResultDTO(feedbackNo: "cfb_1", statusRaw: "SUBMITTED", createdAtText: "2026-12-29T10:00:00Z"))
    var listResult: Result<FeedbackPageDTO<FeedbackListItemDTO>, FeedbackFailure> = .success(FeedbackPageDTO())
    var detailResult: Result<FeedbackDetailDTO, FeedbackFailure> = .failure(.invalidResponse)

    var requestUploadHandler: ((FeedbackUploadRequestDTO, @escaping (Result<FeedbackUploadDTO, FeedbackFailure>) -> Void) -> Void)?
    var uploadBinaryHandler: ((String, Data, String, @escaping (Result<Int, FeedbackFailure>) -> Void) -> Void)?
    var completeHandler: ((String, @escaping (Result<FeedbackUploadCompleteDTO, FeedbackFailure>) -> Void) -> Void)?
    var deleteHandler: ((String, @escaping (Result<Void, FeedbackFailure>) -> Void) -> Void)?
    var submitHandler: ((FeedbackCreateRequestDTO, String, @escaping (Result<FeedbackCreateResultDTO, FeedbackFailure>) -> Void) -> Void)?
    var listHandler: ((Int, Int, @escaping (Result<FeedbackPageDTO<FeedbackListItemDTO>, FeedbackFailure>) -> Void) -> Void)?
    var detailHandler: ((String, @escaping (Result<FeedbackDetailDTO, FeedbackFailure>) -> Void) -> Void)?

    private(set) var requestUploadCalls: [FeedbackUploadRequestDTO] = []
    private(set) var uploadBinaryCalls: [(url: String, data: Data, contentType: String)] = []
    private(set) var completeCalls: [String] = []
    private(set) var deleteCalls: [String] = []
    private(set) var submitCalls: [(request: FeedbackCreateRequestDTO, key: String)] = []
    private(set) var listCalls: [(page: Int, size: Int)] = []
    private(set) var detailCalls: [String] = []

    func requestImageUpload(_ request: FeedbackUploadRequestDTO,
                            completion: @escaping (Result<FeedbackUploadDTO, FeedbackFailure>) -> Void) {
        requestUploadCalls.append(request)
        if let handler = requestUploadHandler {
            handler(request, completion)
        } else {
            completion(requestUploadResult)
        }
    }

    func uploadImageBinary(url: String,
                           data: Data,
                           contentType: String,
                           completion: @escaping (Result<Int, FeedbackFailure>) -> Void) {
        uploadBinaryCalls.append((url, data, contentType))
        if let handler = uploadBinaryHandler {
            handler(url, data, contentType, completion)
        } else {
            completion(uploadBinaryResult)
        }
    }

    func completeImageUpload(objectId: String,
                             completion: @escaping (Result<FeedbackUploadCompleteDTO, FeedbackFailure>) -> Void) {
        completeCalls.append(objectId)
        if let handler = completeHandler {
            handler(objectId, completion)
        } else {
            completion(completeResult)
        }
    }

    func deleteImage(objectId: String,
                     completion: @escaping (Result<Void, FeedbackFailure>) -> Void) {
        deleteCalls.append(objectId)
        if let handler = deleteHandler {
            handler(objectId, completion)
        } else {
            completion(deleteResult)
        }
    }

    func submitFeedback(_ request: FeedbackCreateRequestDTO,
                        idempotencyKey: String,
                        completion: @escaping (Result<FeedbackCreateResultDTO, FeedbackFailure>) -> Void) {
        submitCalls.append((request, idempotencyKey))
        if let handler = submitHandler {
            handler(request, idempotencyKey, completion)
        } else {
            completion(submitResult)
        }
    }

    func loadList(page: Int,
                  size: Int,
                  completion: @escaping (Result<FeedbackPageDTO<FeedbackListItemDTO>, FeedbackFailure>) -> Void) {
        listCalls.append((page, size))
        if let handler = listHandler {
            handler(page, size, completion)
        } else {
            completion(listResult)
        }
    }

    func loadDetail(feedbackNo: String,
                    completion: @escaping (Result<FeedbackDetailDTO, FeedbackFailure>) -> Void) {
        detailCalls.append(feedbackNo)
        if let handler = detailHandler {
            handler(feedbackNo, completion)
        } else {
            completion(detailResult)
        }
    }
}

// MARK: - 通用等待

func waitFeedbackResult<T>(_ action: (@escaping (Result<T, FeedbackFailure>) -> Void) -> Void) -> Result<T, FeedbackFailure> {
    let expectation = XCTestExpectation(description: "feedback")
    var output: Result<T, FeedbackFailure>?
    let lock = NSLock()
    action { result in
        lock.lock()
        output = result
        lock.unlock()
        expectation.fulfill()
    }
    XCTWaiter().wait(for: [expectation], timeout: 3)
    return output ?? .failure(.unknown)
}

extension Result where Failure == FeedbackFailure {
    var feedbackFailure: FeedbackFailure? {
        if case let .failure(failure) = self { return failure }
        return nil
    }
}
