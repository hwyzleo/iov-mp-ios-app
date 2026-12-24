//
//  RealCommunityService.swift
//  iov
//
//  Created by CR IOS-APP-DSN-CR-026 on 2026/12/08.
//

import Foundation

/// 社区域真实服务实现：唯一网络出口为 `CommunityAPI`，失败统一映射为 `CommunityFailure`。
///
/// 保留 HTTP 状态码（`sendWithMetadata`）：缺鉴权头是 HTTP 401，业务失败是 HTTP 200 + 业务码（104xxx）。
final class RealCommunityService: CommunityServiceProtocol {

    private let api: CommunityAPI

    init(api: CommunityAPI = AppDependencies.shared.communityAPI) {
        self.api = api
    }

    // MARK: - 帖子详情

    func loadPostDetail(postId: String,
                        completion: @escaping (Result<CommunityPostDetailViewState, CommunityFailure>) -> Void) {
        guard let postId = normalized(postId) else {
            completion(.failure(.invalidArgument))
            return
        }
        Task { @MainActor in
            let result = await api.commPostDetail(postId: postId)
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
        Task { @MainActor in
            let result = await api.commCommentReplies(rootId: rootId, page: max(page, 0), size: max(size, 1))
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
        Task { @MainActor in
            let result = await api.commCommentCreate(postId: postId, content: trimmed, parentId: parent)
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
        Task { @MainActor in
            let result = await api.commCommentDelete(commentId: commentId)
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
        Task { @MainActor in
            let result = await api.commGroupDetail(groupId: groupId)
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
        Task { @MainActor in
            let result = await api.commGroupPosts(groupId: groupId, page: max(page, 0), size: max(size, 1))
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

    // MARK: - 用户帖子分页（CR-033）

    func loadUserPosts(userId: String,
                       page: Int,
                       size: Int,
                       completion: @escaping (Result<CommunityUserPostsViewState, CommunityFailure>) -> Void) {
        guard let userId = normalized(userId) else {
            // 缺 userId 说明会话 / 资料不可用：本地拦截，零请求
            completion(.failure(.invalidArgument))
            return
        }
        Task { @MainActor in
            let result = await api.commUserPosts(userId: userId, page: max(page, 0), size: max(size, 1))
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
                completion(CommunityViewStateMapper.mapUserPosts(dto, userId: userId))
            case let .failure(error):
                completion(.failure(CommunityFailure.from(error: error)))
            }
        }
    }

    // MARK: - 话题列表（IOS-APP-DSN-CR-040 §48.3）

    func loadTopics(page: Int,
                    size: Int,
                    completion: @escaping (Result<CommunityTopicPageViewState, CommunityFailure>) -> Void) {
        Task { @MainActor in
            let result = await api.commTopics(page: max(page, 0), size: max(size, 1))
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
                completion(.success(CommunityViewStateMapper.mapTopicPage(dto)))
            case let .failure(error):
                completion(.failure(CommunityFailure.from(error: error)))
            }
        }
    }

    // MARK: - 话题下帖子列表（IOS-APP-DSN-CR-041）

    func loadTopicPosts(topicId: String,
                        page: Int,
                        size: Int,
                        completion: @escaping (Result<CommunityTopicPostsViewState, CommunityFailure>) -> Void) {
        guard let topicId = normalized(topicId) else {
            // 缺 topicId（退化态）本地拦截，零请求
            completion(.failure(.invalidArgument))
            return
        }
        Task { @MainActor in
            let result = await api.commTopicPosts(topicId: topicId, page: max(page, 0), size: max(size, 1))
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
                completion(.success(CommunityViewStateMapper.mapTopicPosts(dto, topicId: topicId)))
            case let .failure(error):
                completion(.failure(CommunityFailure.from(error: error)))
            }
        }
    }

    // MARK: - 关注 / 粉丝 / 他人主页（IOS-APP-DSN-CR-034 §42.3）

    func follow(targetUserId: String,
                completion: @escaping (Result<CommunityFollowResultViewState, CommunityFailure>) -> Void) {
        guard let target = normalized(targetUserId) else {
            // 缺目标用户：本地拦截，零请求
            completion(.failure(.invalidArgument))
            return
        }
        Task { @MainActor in
            let result = await api.commFollow(targetUserId: target)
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
                completion(.success(CommunityViewStateMapper.mapFollowResult(dto)))
            case let .failure(error):
                completion(.failure(CommunityFailure.from(error: error)))
            }
        }
    }

    func unfollow(targetUserId: String,
                  completion: @escaping (Result<CommunityFollowResultViewState, CommunityFailure>) -> Void) {
        guard let target = normalized(targetUserId) else {
            completion(.failure(.invalidArgument))
            return
        }
        Task { @MainActor in
            let result = await api.commUnfollow(targetUserId: target)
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
                completion(.success(CommunityViewStateMapper.mapFollowResult(dto)))
            case let .failure(error):
                completion(.failure(CommunityFailure.from(error: error)))
            }
        }
    }

    func profile(userId: String,
                 completion: @escaping (Result<CommunityUserProfileViewState, CommunityFailure>) -> Void) {
        guard let userId = normalized(userId) else {
            completion(.failure(.invalidArgument))
            return
        }
        Task { @MainActor in
            let result = await api.commProfile(userId: userId)
            switch result {
            case let .success(payload):
                if let failure = Self.envelopeFailure(payload.metadata.statusCode,
                                                      payload.response.code,
                                                      hasData: payload.response.data != nil) {
                    // 104002 主页不可见 / 104018 拉黑关系（均归 forbidden）：
                    // 属于「主页不可见」这个业务事实，不是页面级错误，不伪造计数与帖子。
                    if failure == .forbidden {
                        completion(.success(.invisible(userId: userId)))
                        return
                    }
                    completion(.failure(failure))
                    return
                }
                guard let dto = payload.response.data else {
                    completion(.failure(.invalidResponse))
                    return
                }
                completion(CommunityViewStateMapper.mapUserProfile(dto, expectedUserId: userId))
            case let .failure(error):
                completion(.failure(CommunityFailure.from(error: error)))
            }
        }
    }

    func loadFollowers(userId: String,
                       page: Int,
                       size: Int,
                       completion: @escaping (Result<CommunityFollowPageViewState, CommunityFailure>) -> Void) {
        loadFollowPage(userId: userId, page: page, size: size, followers: true, completion: completion)
    }

    func loadFollowing(userId: String,
                       page: Int,
                       size: Int,
                       completion: @escaping (Result<CommunityFollowPageViewState, CommunityFailure>) -> Void) {
        loadFollowPage(userId: userId, page: page, size: size, followers: false, completion: completion)
    }

    /// 粉丝 / 关注列表共用流程（仅端点不同）
    private func loadFollowPage(userId: String,
                                page: Int,
                                size: Int,
                                followers: Bool,
                                completion: @escaping (Result<CommunityFollowPageViewState, CommunityFailure>) -> Void) {
        guard let userId = normalized(userId) else {
            completion(.failure(.invalidArgument))
            return
        }
        let handler: (@escaping (Result<TspManager.MetadataEnvelope<CommPageDTO<CommUserRefDTO>>, Error>) -> Void) -> Void = { [api] done in
            Task { @MainActor in
                let result: Result<TspManager.MetadataEnvelope<CommPageDTO<CommUserRefDTO>>, Error>
                if followers {
                    result = await api.commFollowers(userId: userId, page: max(page, 0), size: max(size, 1))
                } else {
                    result = await api.commFollowing(userId: userId, page: max(page, 0), size: max(size, 1))
                }
                done(result)
            }
        }
        handler { result in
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
                completion(CommunityViewStateMapper.mapUserRefPage(dto, userId: userId))
            case let .failure(error):
                completion(.failure(CommunityFailure.from(error: error)))
            }
        }
    }

    // MARK: - 通用互动（bizType + bizId，CR-027）

    func loadComments(bizType: String,
                      bizId: String,
                      page: Int,
                      size: Int,
                      completion: @escaping (Result<CommunityCommentPageViewState, CommunityFailure>) -> Void) {
        guard let bizType = normalized(bizType), let bizId = normalized(bizId) else {
            completion(.failure(.invalidArgument))
            return
        }
        Task { @MainActor in
            let result = await api.commCommentList(bizType: bizType,
                            bizId: bizId,
                            page: max(page, 0),
                            size: max(size, 1))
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
                completion(CommunityViewStateMapper.mapCommentsPage(dto, bizType: bizType, bizId: bizId))
            case let .failure(error):
                completion(.failure(CommunityFailure.from(error: error)))
            }
        }
    }

    func createComment(bizType: String,
                       bizId: String,
                       content: String,
                       parentId: String?,
                       completion: @escaping (Result<CommunityCommentViewState, CommunityFailure>) -> Void) {
        guard let bizType = normalized(bizType), let bizId = normalized(bizId) else {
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
        Task { @MainActor in
            let result = await api.commCommentCreate(bizType: bizType, bizId: bizId, content: trimmed, parentId: parent)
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

    func loadInteractionStat(bizType: String,
                             bizId: String,
                             completion: @escaping (Result<CommunityInteractionStatViewState, CommunityFailure>) -> Void) {
        guard let bizType = normalized(bizType), let bizId = normalized(bizId) else {
            completion(.failure(.invalidArgument))
            return
        }
        Task { @MainActor in
            let result = await api.commInteractionStat(bizType: bizType, bizId: bizId)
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
                completion(CommunityViewStateMapper.mapInteractionStat(dto, expectedBizId: bizId))
            case let .failure(error):
                completion(.failure(CommunityFailure.from(error: error)))
            }
        }
    }

    func like(targetType: String,
              targetId: String,
              completion: @escaping (Result<CommunityLikeResultViewState, CommunityFailure>) -> Void) {
        guard let targetType = normalized(targetType), let targetId = normalized(targetId) else {
            completion(.failure(.invalidArgument))
            return
        }
        Task { @MainActor [weak self] in
            let result = await api.commLike(targetType: targetType, targetId: targetId)
            self?.handleLikeResult(result, completion: completion)
        }
    }

    func unlike(targetType: String,
                targetId: String,
                completion: @escaping (Result<CommunityLikeResultViewState, CommunityFailure>) -> Void) {
        guard let targetType = normalized(targetType), let targetId = normalized(targetId) else {
            completion(.failure(.invalidArgument))
            return
        }
        Task { @MainActor [weak self] in
            let result = await api.commUnlike(targetType: targetType, targetId: targetId)
            self?.handleLikeResult(result, completion: completion)
        }
    }

    // MARK: - 发帖 / 编辑 / 删除 / 转发（CR-032）

    func createPost(content: String?,
                    images: [String],
                    location: CommunityPostLocation?,
                    completion: @escaping (Result<ExplorePostItemViewState, CommunityFailure>) -> Void) {
        // 正文空且无图本地拦截，不发请求（服务端 104004 兜底）；正文超长同样不发请求（104003）
        guard let payload = Self.normalizedPostPayload(content: content, images: images) else {
            completion(.failure(.invalidArgument))
            return
        }
        let locationResult = Self.normalizedLocation(location)
        guard case let .success(normalizedLocation) = locationResult else {
            completion(.failure(.invalidArgument))
            return
        }
        let locationDTO = normalizedLocation.map(Self.requestLocation(from:))
        Task { @MainActor in
            let result = await api.commPostCreate(content: payload.content,
                                                  images: payload.images,
                                                  location: locationDTO)
            Self.handlePostResult(result, completion: completion)
        }
    }

    func updatePost(postId: String,
                    content: String?,
                    images: [String],
                    location: CommunityPostLocation?,
                    completion: @escaping (Result<ExplorePostItemViewState, CommunityFailure>) -> Void) {
        guard let postId = normalized(postId) else {
            completion(.failure(.invalidArgument))
            return
        }
        guard let payload = Self.normalizedPostPayload(content: content, images: images) else {
            completion(.failure(.invalidArgument))
            return
        }
        let locationResult = Self.normalizedLocation(location)
        guard case let .success(normalizedLocation) = locationResult else {
            completion(.failure(.invalidArgument))
            return
        }
        let locationDTO = normalizedLocation.map(Self.requestLocation(from:))
        Task { @MainActor in
            let result = await api.commPostUpdate(postId: postId,
                                                  content: payload.content,
                                                  images: payload.images,
                                                  location: locationDTO)
            Self.handlePostResult(result, completion: completion)
        }
    }

    func deletePost(postId: String,
                    completion: @escaping (Result<Void, CommunityFailure>) -> Void) {
        guard let postId = normalized(postId) else {
            completion(.failure(.invalidArgument))
            return
        }
        Task { @MainActor in
            let result = await api.commPostDelete(postId: postId)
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

    func repostPost(postId: String,
                    content: String?,
                    completion: @escaping (Result<ExplorePostItemViewState, CommunityFailure>) -> Void) {
        guard let postId = normalized(postId) else {
            completion(.failure(.invalidArgument))
            return
        }
        let trimmed = content?.trimmingCharacters(in: .whitespacesAndNewlines)
        let payload = (trimmed?.isEmpty ?? true) ? nil : trimmed
        if let payload = payload, payload.count > CommunityComposeRules.maxContentLength {
            completion(.failure(.invalidArgument))
            return
        }
        Task { @MainActor in
            let result = await api.commPostRepost(postId: postId, content: payload)
            Self.handlePostResult(result, completion: completion)
        }
    }

    // MARK: - 图片上传（CR-032）

    func requestImageUpload(filename: String,
                            contentType: String,
                            size: Int64,
                            completion: @escaping (Result<CommunityImageUploadTaskViewState, CommunityFailure>) -> Void) {
        guard let filename = normalized(filename) else {
            completion(.failure(.invalidArgument))
            return
        }
        let type = contentType.trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard CommunityComposeRules.allowedImageContentTypes.contains(type),
              size > 0,
              size <= CommunityComposeRules.maxImageBytes else {
            completion(.failure(.invalidArgument))
            return
        }
        Task { @MainActor in
            let result = await api.commImageUploadGenerate(originalFilename: filename,
                                    contentType: type,
                                    size: size)
            switch result {
            case let .success(payload):
                if let failure = Self.envelopeFailure(payload.metadata.statusCode,
                                                      payload.response.code,
                                                      hasData: payload.response.data != nil) {
                    completion(.failure(failure))
                    return
                }
                guard let dto = payload.response.data,
                      let task = Self.uploadTask(from: dto) else {
                    completion(.failure(.invalidResponse))
                    return
                }
                completion(.success(task))
            case let .failure(error):
                completion(.failure(CommunityFailure.from(error: error)))
            }
        }
    }

    func uploadImageBinary(task: CommunityImageUploadTaskViewState,
                           data: Data,
                           completion: @escaping (Result<Void, CommunityFailure>) -> Void) {
        guard !data.isEmpty else {
            completion(.failure(.invalidArgument))
            return
        }
        Task { @MainActor in
            let result = await api.commImagePutBinary(url: task.uploadURL.absoluteString,
                               data: data,
                               contentType: task.contentType)
            switch result {
            case let .success(status):
                if (200...299).contains(status) {
                    completion(.success(()))
                    return
                }
                // COS / OSS 拒绝不是会话失效：不引导登录，按失败可重试处理
                if status == 429 {
                    completion(.failure(.rateLimited))
                } else if (500...599).contains(status) {
                    completion(.failure(.serviceUnavailable))
                } else {
                    completion(.failure(.invalidResponse))
                }
            case .failure:
                completion(.failure(.network))
            }
        }
    }

    func completeImageUpload(objectId: String,
                             completion: @escaping (Result<CommunityImageUploadResultViewState, CommunityFailure>) -> Void) {
        guard let objectId = normalized(objectId) else {
            completion(.failure(.invalidArgument))
            return
        }
        Task { @MainActor in
            let result = await api.commImageUploadComplete(objectId: objectId)
            switch result {
            case let .success(payload):
                if let failure = Self.envelopeFailure(payload.metadata.statusCode,
                                                      payload.response.code,
                                                      hasData: payload.response.data != nil) {
                    completion(.failure(failure))
                    return
                }
                guard let dto = payload.response.data,
                      let accessURL = Self.validRemoteURL(dto.accessUrl) else {
                    completion(.failure(.invalidResponse))
                    return
                }
                completion(.success(CommunityImageUploadResultViewState(
                    objectId: dto.objectId.isEmpty ? objectId : dto.objectId,
                    objectKey: dto.objectKey,
                    accessURL: accessURL,
                    contentType: dto.contentType,
                    size: dto.size.flatMap { $0 > Int64(Int.max) ? Int.max : Int($0) },
                    status: dto.status
                )))
            case let .failure(error):
                completion(.failure(CommunityFailure.from(error: error)))
            }
        }
    }

    // MARK: - Helpers

    /// 点赞 / 取消点赞共用结果处理：服务端返回 `{liked, likeCount}`，不在本地推算
    private func handleLikeResult(_ result: Result<TspManager.MetadataEnvelope<CommLikeDTO>, Error>,
                                  completion: @escaping (Result<CommunityLikeResultViewState, CommunityFailure>) -> Void) {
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
            let rawCount = dto.likeCount ?? 0
            let likeCount: Int
            if rawCount <= 0 {
                likeCount = 0
            } else if rawCount > Int64(Int.max) {
                likeCount = Int.max
            } else {
                likeCount = Int(rawCount)
            }
            completion(.success(CommunityLikeResultViewState(liked: dto.liked ?? false,
                                                             likeCount: likeCount)))
        case let .failure(error):
            completion(.failure(CommunityFailure.from(error: error)))
        }
    }

    /// 发帖 / 编辑 / 转发共用结果处理：响应复用 `CommPostDTO`，映射为帖子卡片状态
    private static func handlePostResult(_ result: Result<TspManager.MetadataEnvelope<CommPostDTO>, Error>,
                                         completion: @escaping (Result<ExplorePostItemViewState, CommunityFailure>) -> Void) {
        switch result {
        case let .success(payload):
            if let failure = envelopeFailure(payload.metadata.statusCode,
                                             payload.response.code,
                                             hasData: payload.response.data != nil) {
                completion(.failure(failure))
                return
            }
            guard let dto = payload.response.data,
                  let post = CommunityViewStateMapper.mapPost(dto) else {
                completion(.failure(.invalidResponse))
                return
            }
            completion(.success(post))
        case let .failure(error):
            completion(.failure(CommunityFailure.from(error: error)))
        }
    }

    /// 发帖 / 编辑请求体归一：正文去空白且空串即 nil；图片去空白 / 去非法 / 去重并保留顺序；
    /// 正文与图片全空 → nil（本地拦截，服务端 104004 兜底）；正文超 500 字 → nil（104003 兜底）。
    private static func normalizedPostPayload(content: String?,
                                              images: [String]) -> (content: String?, images: [String])? {
        let trimmed = content?.trimmingCharacters(in: .whitespacesAndNewlines)
        let normalizedContent = (trimmed?.isEmpty ?? true) ? nil : trimmed
        if let normalizedContent = normalizedContent,
           normalizedContent.count > CommunityComposeRules.maxContentLength {
            return nil
        }
        var seen = Set<String>()
        var normalizedImages: [String] = []
        for raw in images {
            let value = raw.trimmingCharacters(in: .whitespacesAndNewlines)
            guard validRemoteURL(value) != nil, !seen.contains(value) else { continue }
            seen.insert(value)
            normalizedImages.append(value)
        }
        guard normalizedContent != nil || !normalizedImages.isEmpty else { return nil }
        return (normalizedContent, normalizedImages)
    }

    /// 地点归一与本地校验（IOS-APP-DSN-CR-039 §47.3 / §47.8）：
    /// 全空视为未定位（nil，不编码）；非法字段本地拦截（服务端 104003 / 104011 兜底）。
    private static func normalizedLocation(_ location: CommunityPostLocation?) -> Result<CommunityPostLocation?, CommunityFailure> {
        guard let location = location else { return .success(nil) }
        let value = location.normalized
        if value.isEmpty { return .success(nil) }
        guard value.isValidForSubmission else { return .failure(.invalidArgument) }
        return .success(value)
    }

    /// 领域地点 → 请求 DTO：`poiId` 保留空串（MapKit 无原生 poiId，服务端允许）
    private static func requestLocation(from location: CommunityPostLocation) -> CommPostLocationDTO {
        return CommPostLocationDTO(poiId: location.poiId,
                                   name: location.name,
                                   address: location.address,
                                   longitude: location.longitude,
                                   latitude: location.latitude,
                                   coordType: location.coordType)
    }

    /// 预签名上传凭证严格校验（方法 / 绝对地址 / 过期时间），避免用失效凭证直传
    private static func uploadTask(from dto: CommImageUploadTaskDTO) -> CommunityImageUploadTaskViewState? {
        guard dto.isValid, let uploadURL = validRemoteURL(dto.uploadUrl) else { return nil }
        let method = (dto.httpMethod ?? "PUT").trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
        guard method == "PUT" else { return nil }
        var expiresAt: Date?
        if let raw = dto.expiresAt {
            let date = Date(timeIntervalSince1970: TimeInterval(raw) / 1000.0)
            guard date > Date() else { return nil }
            expiresAt = date
        }
        let contentType = (dto.contentType ?? "").trimmingCharacters(in: .whitespacesAndNewlines).lowercased()
        guard CommunityComposeRules.allowedImageContentTypes.contains(contentType) else { return nil }
        return CommunityImageUploadTaskViewState(objectId: dto.objectId,
                                                 objectKey: dto.objectKey,
                                                 uploadURL: uploadURL,
                                                 httpMethod: method,
                                                 contentType: contentType,
                                                 expiresAt: expiresAt)
    }

    /// 仅接受绝对 http(s) 地址（预签名地址与 accessUrl 均为绝对地址）
    private static func validRemoteURL(_ text: String?) -> URL? {
        guard let raw = text?.trimmingCharacters(in: .whitespacesAndNewlines), !raw.isEmpty else { return nil }
        return CommunityViewStateMapper.validRemoteURL(raw)
    }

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
