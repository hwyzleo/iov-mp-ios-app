//
//  RealFeedbackService.swift
//  iov
//
//  Created by CR IOS-APP-DSN-CR-046 on 2026/12/29.
//

import Foundation

/// 意见反馈真实服务实现：唯一网络出口为 `FeedbackAPI`，失败统一映射为 `FeedbackFailure`。
///
/// 空参数本地校验拦截零请求；不提供 mock 成功路径。
final class RealFeedbackService: FeedbackServiceProtocol {

    private let api: FeedbackAPI

    init(api: FeedbackAPI = AppDependencies.shared.feedbackAPI) {
        self.api = api
    }

    // MARK: - 图片

    func requestImageUpload(_ request: FeedbackUploadRequestDTO,
                            completion: @escaping (Result<FeedbackUploadDTO, FeedbackFailure>) -> Void) {
        let filename = FeedbackPolicy.trimmed(request.originalFilename)
        guard FeedbackPolicy.isValidFilename(filename) else {
            completion(.failure(.invalidArgument(.imageInvalid)))
            return
        }
        guard let contentType = FeedbackPolicy.normalizedContentType(request.contentType),
              FeedbackPolicy.allowedImageContentTypes.contains(contentType) else {
            completion(.failure(.invalidArgument(.imageInvalid)))
            return
        }
        guard request.size > 0, request.size <= FeedbackPolicy.maxImageBytes else {
            completion(.failure(.invalidArgument(.imageInvalid)))
            return
        }
        let normalized = FeedbackUploadRequestDTO(originalFilename: filename,
                                                    contentType: contentType,
                                                    size: request.size)
        Task { @MainActor in
            let result = await self.api.feedbackImageUploadGenerate(normalized)
            switch self.decodeEnvelope(result, missingAs: .invalidResponse) {
            case let .failure(failure):
                completion(.failure(failure))
            case let .success(upload):
                guard upload.isValid else {
                    completion(.failure(.invalidResponse))
                    return
                }
                completion(.success(upload))
            }
        }
    }

    func uploadImageBinary(url: String,
                           data: Data,
                           contentType: String,
                           completion: @escaping (Result<Int, FeedbackFailure>) -> Void) {
        let target = FeedbackPolicy.trimmed(url)
        guard let parsed = URL(string: target),
              let scheme = parsed.scheme?.lowercased(),
              scheme == "http" || scheme == "https",
              let host = parsed.host, !host.isEmpty else {
            completion(.failure(.invalidArgument(.imageInvalid)))
            return
        }
        guard let normalizedType = FeedbackPolicy.normalizedContentType(contentType),
              FeedbackPolicy.allowedImageContentTypes.contains(normalizedType),
              !data.isEmpty else {
            completion(.failure(.invalidArgument(.imageInvalid)))
            return
        }
        Task { @MainActor in
            let result = await self.api.feedbackImagePutBinary(url: target, data: data, contentType: normalizedType)
            switch result {
            case let .failure(error):
                completion(.failure(FeedbackFailure.from(error: error)))
            case let .success(statusCode):
                if (200...299).contains(statusCode) {
                    completion(.success(statusCode))
                } else if statusCode == 401 || statusCode == 403 || statusCode == 404 {
                    completion(.failure(.imageUnavailable))
                } else if statusCode == 408 || statusCode == 429 || (500...599).contains(statusCode) {
                    completion(.failure(.serviceUnavailable))
                } else {
                    completion(.failure(.invalidResponse))
                }
            }
        }
    }

    func completeImageUpload(objectId: String,
                             completion: @escaping (Result<FeedbackUploadCompleteDTO, FeedbackFailure>) -> Void) {
        let id = FeedbackPolicy.trimmed(objectId)
        guard !id.isEmpty else {
            completion(.failure(.invalidArgument(.imageInvalid)))
            return
        }
        Task { @MainActor in
            let result = await self.api.feedbackImageUploadComplete(objectId: id)
            switch self.decodeEnvelope(result, missingAs: .invalidResponse) {
            case let .failure(failure):
                completion(.failure(failure))
            case let .success(dto):
                guard dto.isUploaded else {
                    // 确认响应非 UPLOADED：不得视为上传成功
                    completion(.failure(.imageUnavailable))
                    return
                }
                if !dto.objectId.isEmpty, dto.objectId != id {
                    completion(.failure(.invalidResponse))
                    return
                }
                completion(.success(dto))
            }
        }
    }

    func deleteImage(objectId: String,
                     completion: @escaping (Result<Void, FeedbackFailure>) -> Void) {
        let id = FeedbackPolicy.trimmed(objectId)
        guard !id.isEmpty else {
            completion(.failure(.invalidArgument(.imageInvalid)))
            return
        }
        Task { @MainActor in
            let result = await self.api.feedbackImageDelete(objectId: id)
            completion(self.decodeEmptyEnvelope(result))
        }
    }

    // MARK: - 反馈

    func submitFeedback(_ request: FeedbackCreateRequestDTO,
                        idempotencyKey: String,
                        completion: @escaping (Result<FeedbackCreateResultDTO, FeedbackFailure>) -> Void) {
        let key = FeedbackPolicy.trimmed(idempotencyKey)
        guard FeedbackPolicy.isValidIdempotencyKey(key) else {
            completion(.failure(.invalidArgument(.generic)))
            return
        }
        let content = FeedbackPolicy.normalizedContent(request.content)
        let type = FeedbackType(raw: request.typeRaw)
        guard type.isSelectable else {
            completion(.failure(.invalidArgument(.typeInvalid)))
            return
        }
        guard !content.isEmpty else {
            completion(.failure(.invalidArgument(.contentInvalid)))
            return
        }
        guard FeedbackPolicy.codePointCount(content) <= FeedbackPolicy.maxContentLength else {
            completion(.failure(.invalidArgument(.contentInvalid)))
            return
        }
        let contact = request.contact.map { FeedbackPolicy.trimmed($0) }
        if let contact = contact, FeedbackPolicy.codePointCount(contact) > FeedbackPolicy.maxContactLength {
            completion(.failure(.invalidArgument(.contactInvalid)))
            return
        }
        let normalizedContact = (contact?.isEmpty ?? true) ? nil : contact
        let imageIds = FeedbackCreateRequestDTO.normalizedImageIds(request.imageIds ?? [])
        guard (request.imageIds?.count ?? 0) <= FeedbackPolicy.maxImageCount else {
            completion(.failure(.invalidArgument(.imageInvalid)))
            return
        }
        let normalized = FeedbackCreateRequestDTO(type: type,
                                                   content: content,
                                                   contact: normalizedContact,
                                                   imageIds: imageIds.isEmpty ? nil : imageIds)
        Task { @MainActor in
            let result = await self.api.feedbackCreate(request: normalized, idempotencyKey: key)
            switch self.decodeEnvelope(result, missingAs: .invalidResponse) {
            case let .failure(failure):
                completion(.failure(failure))
            case let .success(created):
                guard created.isValid else {
                    completion(.failure(.invalidResponse))
                    return
                }
                completion(.success(created))
            }
        }
    }

    func loadList(page: Int,
                  size: Int,
                  completion: @escaping (Result<FeedbackPageDTO<FeedbackListItemDTO>, FeedbackFailure>) -> Void) {
        let clampedPage = FeedbackPaging.clampPage(page)
        let clampedSize = FeedbackPaging.clampPageSize(size)
        Task { @MainActor in
            let result = await self.api.feedbackList(page: clampedPage, size: clampedSize)
            switch self.decodeEnvelope(result, missingAs: .invalidResponse) {
            case let .failure(failure):
                completion(.failure(failure))
            case var .success(pageBean):
                pageBean.items = pageBean.items.filter { $0.isValid }
                completion(.success(pageBean))
            }
        }
    }

    func loadDetail(feedbackNo: String,
                    completion: @escaping (Result<FeedbackDetailDTO, FeedbackFailure>) -> Void) {
        let no = FeedbackPolicy.trimmed(feedbackNo)
        guard !no.isEmpty else {
            completion(.failure(.invalidArgument(.generic)))
            return
        }
        Task { @MainActor in
            let result = await self.api.feedbackDetail(feedbackNo: no)
            switch self.decodeEnvelope(result, missingAs: .invalidResponse) {
            case let .failure(failure):
                completion(.failure(failure))
            case let .success(detail):
                guard detail.isValid else {
                    completion(.failure(.invalidResponse))
                    return
                }
                completion(.success(detail))
            }
        }
    }

    // MARK: - 包络解析

    /// 空 data 成功响应（删除接口）：只校验 HTTP / 业务包络成功，不要求 data 存在
    private func decodeEmptyEnvelope<T>(_ result: Result<TspManager.MetadataEnvelope<T>, Error>) -> Result<Void, FeedbackFailure> where T: Codable {
        switch result {
        case let .failure(error):
            return .failure(FeedbackFailure.from(error: error))
        case let .success(payload):
            let statusCode = payload.metadata.statusCode
            let response = payload.response
            if statusCode != 0, !(200...299).contains(statusCode) {
                return .failure(FeedbackFailure.from(statusCode: statusCode,
                                                      code: response.code,
                                                      message: response.message))
            }
            guard response.isSuccess else {
                return .failure(FeedbackFailure.from(statusCode: statusCode,
                                                      code: response.code,
                                                      message: response.message))
            }
            return .success(())
        }
    }

    private func decodeEnvelope<T>(_ result: Result<TspManager.MetadataEnvelope<T>, Error>,
                                   missingAs: FeedbackFailure) -> Result<T, FeedbackFailure> where T: Codable {
        switch result {
        case let .failure(error):
            return .failure(FeedbackFailure.from(error: error))
        case let .success(payload):
            let statusCode = payload.metadata.statusCode
            let response = payload.response
            // 非 2xx 优先按 HTTP 语义失败，避免 5xx + 成功包络被误当成功（结果未知场景）
            if statusCode != 0, !(200...299).contains(statusCode) {
                return .failure(FeedbackFailure.from(statusCode: statusCode,
                                                      code: response.code,
                                                      message: response.message))
            }
            guard response.isSuccess else {
                return .failure(FeedbackFailure.from(statusCode: statusCode,
                                                      code: response.code,
                                                      message: response.message))
            }
            guard let data = response.data else {
                return .failure(missingAs)
            }
            return .success(data)
        }
    }
}
