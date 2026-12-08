//
//  RealCommunityService.swift
//  iov
//
//  Created by CR IOS-APP-DSN-CR-026 on 2026/12/08.
//

import Foundation

/// 社区域真实服务实现：唯一网络出口为 `TspApi`，失败统一映射为 `CommunityFailure`。
///
/// 保留 HTTP 状态码（`requestGetWithMetadata` / `requestPostWithMetadata` /
/// `requestDeleteWithMetadata`）：缺鉴权头是 HTTP 401，业务失败是 HTTP 200 + 业务码（104xxx）。
final class RealCommunityService: CommunityServiceProtocol {

    private let api: TspApi.Type

    init(api: TspApi.Type = TspApi.self) {
        self.api = api
    }

    // MARK: - 帖子详情

    func loadPostDetail(postId: String,
                        completion: @escaping (Result<CommunityPostDetailViewState, CommunityFailure>) -> Void) {
        guard let postId = normalized(postId) else {
            completion(.failure(.invalidArgument))
            return
        }
        api.commPostDetail(postId: postId) { result in
            switch result {
            case let .success(payload):
                guard let failure = Self.envelopeFailure(payload.metadata.statusCode,
                                                         payload.response.code,
                                                         hasData: payload.response.data != nil) else {
                    guard let dto = payload.response.data else {
                        completion(.failure(.invalidResponse))
                        return
                    }
                    completion(CommunityViewStateMapper.mapPostDetail(dto, expectedPostId: postId))
                    return
                }
                completion(.failure(failure))
            case let .failure(error):
                completion(.failure(CommunityFailure.from(error: error)))
            }
        }
    }

    // MARK: - 回复分页

    func loadReplies(rootId: String,
                     page: Int,
                     size: Int,
                     completion: @escaping (Result<CommunityReplyPageViewState, CommunityFailure>) -> Void) {
        guard let rootId = normalized(rootId) else {
            completion(.failure(.invalidArgument))
            return
        }
        api.commCommentReplies(rootId: rootId, page: max(page, 0), size: max(size, 1)) { result in
            switch result {
            case let .success(payload):
                if let failure = Self.envelopeFailure(payload.metadata.statusCode,
                                                      payload.response.code,
                                                      hasData: payload.response.data != nil) {
                    completion(.failure(failure))
                    return
                }
                guard let dto = payload.response.data else {
                    completion(.failure(.invalidResponse))
                    return
                }
                completion(CommunityViewStateMapper.mapReplies(dto, rootId: rootId))
            case let .failure(error):
                completion(.failure(CommunityFailure.from(error: error)))
            }
        }
    }

    // MARK: - 发表 / 回复

    func createComment(postId: String,
                       content: String,
                       parentId: String?,
                       completion: @escaping (Result<CommunityCommentViewState, CommunityFailure>) -> Void) {
        guard let postId = normalized(postId) else {
            completion(.failure(.invalidArgument))
            return
        }
        let trimmed = content.trimmingCharacters(in: .whitespacesAndNewlines)
        // 空内容本地拦截，不发请求（服务端 104004 兜底）
        guard !trimmed.isEmpty else {
            completion(.failure(.invalidArgument))
            return
        }
        let parent = parentId.flatMap { normalized($0) }
        api.commCommentCreate(postId: postId, content: trimmed, parentId: parent) { result in
            switch result {
            case let .success(payload):
                if let failure = Self.envelopeFailure(payload.metadata.statusCode,
                                                      payload.response.code,
                                                      hasData: payload.response.data != nil) {
                    completion(.failure(failure))
                    return
                }
                guard let dto = payload.response.data,
                      let comment = CommunityViewStateMapper.mapComment(dto) else {
                    completion(.failure(.invalidResponse))
                    return
                }
                completion(.success(comment))
            case let .failure(error):
                completion(.failure(CommunityFailure.from(error: error)))
            }
        }
    }

    // MARK: - 删除评论

    func deleteComment(commentId: String,
                       completion: @escaping (Result<Void, CommunityFailure>) -> Void) {
        guard let commentId = normalized(commentId) else {
            completion(.failure(.invalidArgument))
            return
        }
        api.commCommentDelete(commentId: commentId) { result in
            switch result {
            case let .success(payload):
                if let failure = Self.envelopeFailure(payload.metadata.statusCode,
                                                      payload.response.code,
                                                      hasData: true) {
                    completion(.failure(failure))
                    return
                }
                completion(.success(()))
            case let .failure(error):
                completion(.failure(CommunityFailure.from(error: error)))
            }
        }
    }

    // MARK: - 社群详情

    func loadGroup(groupId: String,
                   completion: @escaping (Result<CommunityGroupViewState, CommunityFailure>) -> Void) {
        guard let groupId = normalized(groupId) else {
            completion(.failure(.invalidArgument))
            return
        }
        api.commGroupDetail(groupId: groupId) { result in
            switch result {
            case let .success(payload):
                if let failure = Self.envelopeFailure(payload.metadata.statusCode,
                                                      payload.response.code,
                                                      hasData: payload.response.data != nil) {
                    completion(.failure(failure))
                    return
                }
                guard let dto = payload.response.data else {
                    completion(.failure(.invalidResponse))
                    return
                }
                completion(CommunityViewStateMapper.mapGroup(dto, expectedGroupId: groupId))
            case let .failure(error):
                completion(.failure(CommunityFailure.from(error: error)))
            }
        }
    }

    // MARK: - 群帖子

    func loadGroupPosts(groupId: String,
                        page: Int,
                        size: Int,
                        completion: @escaping (Result<CommunityGroupPostsViewState, CommunityFailure>) -> Void) {
        guard let groupId = normalized(groupId) else {
            completion(.failure(.invalidArgument))
            return
        }
        api.commGroupPosts(groupId: groupId, page: max(page, 0), size: max(size, 1)) { result in
            switch result {
            case let .success(payload):
                if let failure = Self.envelopeFailure(payload.metadata.statusCode,
                                                      payload.response.code,
                                                      hasData: payload.response.data != nil) {
                    completion(.failure(failure))
                    return
                }
                guard let dto = payload.response.data else {
                    completion(.failure(.invalidResponse))
                    return
                }
                completion(CommunityViewStateMapper.mapGroupPosts(dto, groupId: groupId))
            case let .failure(error):
                completion(.failure(CommunityFailure.from(error: error)))
            }
        }
    }

    // MARK: - Helpers

    /// 包络判定：返回 nil 表示成功；返回 failure 时调用方不得消费 data
    private static func envelopeFailure(_ statusCode: Int?,
                                        _ code: String?,
                                        hasData: Bool) -> CommunityFailure? {
        if let statusCode = statusCode, statusCode == 401 {
            return .unauthorized
        }
        let rawCode = (code ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        if rawCode == "000000" {
            return hasData ? nil : .invalidResponse
        }
        return CommunityFailure.from(statusCode: statusCode, code: rawCode)
    }

    private func normalized(_ value: String) -> String? {
        let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }
}
