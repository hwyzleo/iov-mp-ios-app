//
//  CommunityAPI.swift
//  iov
//
//  Created by CR IOS-APP-DSN-CR-036 on 2026/12/22.
//

import Foundation
import Alamofire

/// 社区域端点（IOS-APP-DSN-CR-036）
enum CommunityEndpoint: APIEndpoint {
    case profile(userId: String)
    case userPosts(userId: String, page: Int, size: Int)
    case follow(targetUserId: String)
    case unfollow(targetUserId: String)
    case followers(userId: String, page: Int, size: Int)
    case following(userId: String, page: Int, size: Int)
    case topics(page: Int, size: Int)
    case topicPosts(topicId: String, page: Int, size: Int)
    case postDetail(postId: String)
    case commentReplies(rootId: String, page: Int, size: Int)
    case commentCreate(postId: String, content: String, parentId: String?)
    case commentDelete(commentId: String)
    case groupDetail(groupId: String)
    case groupPosts(groupId: String, page: Int, size: Int)
    case commentList(bizType: String, bizId: String, page: Int, size: Int)
    case commentCreateForBiz(bizType: String, bizId: String, content: String, parentId: String?)
    case interactionStat(bizType: String, bizId: String)
    case like(targetType: String, targetId: String)
    case unlike(targetType: String, targetId: String)
    case postCreate(content: String?, images: [String], location: CommPostLocationDTO?)
    case postUpdate(postId: String, content: String?, images: [String], location: CommPostLocationDTO?)
    case postDelete(postId: String)
    case postRepost(postId: String, content: String?)
    case imageUploadGenerate(originalFilename: String, contentType: String, size: Int64)
    case imageUploadComplete(objectId: String)

    var path: String {
        switch self {
        case let .profile(userId):
            let encoded = userId.addingPercentEncoding(withAllowedCharacters: APIPath.segmentAllowed) ?? userId
            return CommunityAPI.commBasePath + "/user/" + encoded + "/profile"
        case let .userPosts(userId, _, _):
            return CommunityAPI.commBasePath + "/user/" + APIPath.encodePathSegment(userId) + "/posts"
        case .follow:
            return CommunityAPI.commBasePath + "/follow"
        case .topics:
            return CommunityAPI.commBasePath + "/topic"
        case let .topicPosts(topicId, _, _):
            return CommunityAPI.commBasePath + "/topic/" + APIPath.encodePathSegment(topicId) + "/posts"
        case let .unfollow(targetUserId):
            return CommunityAPI.commBasePath + "/follow?targetUserId=" + APIPath.encodePathSegment(targetUserId)
        case let .followers(userId, _, _):
            return CommunityAPI.commBasePath + "/user/" + APIPath.encodePathSegment(userId) + "/followers"
        case let .following(userId, _, _):
            return CommunityAPI.commBasePath + "/user/" + APIPath.encodePathSegment(userId) + "/following"
        case let .postDetail(postId):
            return CommunityAPI.commBasePath + "/post/" + APIPath.encodePathSegment(postId)
        case let .commentReplies(rootId, _, _):
            return CommunityAPI.commBasePath + "/comment/" + APIPath.encodePathSegment(rootId) + "/replies"
        case .commentCreate, .commentCreateForBiz:
            return CommunityAPI.commBasePath + "/comment"
        case let .commentDelete(commentId):
            return CommunityAPI.commBasePath + "/comment/" + APIPath.encodePathSegment(commentId)
        case let .groupDetail(groupId):
            return CommunityAPI.commBasePath + "/group/" + APIPath.encodePathSegment(groupId)
        case let .groupPosts(groupId, _, _):
            return CommunityAPI.commBasePath + "/group/" + APIPath.encodePathSegment(groupId) + "/posts"
        case .commentList:
            return CommunityAPI.commBasePath + "/comment/list"
        case .interactionStat:
            return CommunityAPI.commBasePath + "/interaction/stat"
        case .like:
            return CommunityAPI.commBasePath + "/like"
        case let .unlike(targetType, targetId):
            let type = targetType.addingPercentEncoding(withAllowedCharacters: APIPath.segmentAllowed) ?? targetType
            let id = targetId.addingPercentEncoding(withAllowedCharacters: APIPath.segmentAllowed) ?? targetId
            return CommunityAPI.commBasePath + "/like?targetType=" + type + "&targetId=" + id
        case .postCreate:
            return CommunityAPI.commBasePath + "/post"
        case let .postUpdate(postId, _, _, _):
            return CommunityAPI.commBasePath + "/post/" + APIPath.encodePathSegment(postId)
        case let .postDelete(postId):
            return CommunityAPI.commBasePath + "/post/" + APIPath.encodePathSegment(postId)
        case let .postRepost(postId, _):
            return CommunityAPI.commBasePath + "/post/" + APIPath.encodePathSegment(postId) + "/repost"
        case .imageUploadGenerate:
            return CommunityAPI.commBasePath + "/image/uploads"
        case let .imageUploadComplete(objectId):
            return CommunityAPI.commBasePath + "/image/uploads/" + APIPath.encodePathSegment(objectId) + "/complete"
        }
    }

    var method: APIHTTPMethod {
        switch self {
        case .profile, .userPosts, .followers, .following, .topics, .topicPosts, .postDetail, .commentReplies,
             .groupDetail, .groupPosts, .commentList, .interactionStat:
            return .get
        case .unfollow, .commentDelete, .unlike, .postDelete:
            return .delete
        case .postUpdate:
            return .put
        case .follow, .commentCreate, .commentCreateForBiz, .like, .postCreate, .postRepost, .imageUploadGenerate, .imageUploadComplete:
            return .post
        }
    }

    static func postBody(content: String?, images: [String], location: CommPostLocationDTO? = nil) -> [String: Any] {
        var body: [String: Any] = ["images": images]
        if let content = content, !content.isEmpty {
            body["content"] = content
        }
        if let location = location {
            let object = location.jsonObject()
            // 仅当地点存在（非空对象）时编码；空对象不伪造 location
            if !object.isEmpty {
                body["location"] = object
            }
        }
        return body
    }

    var parameters: Parameters {
        switch self {
        case .profile, .postDetail, .groupDetail, .imageUploadComplete:
            return [:]
        case let .userPosts(_, page, size), let .followers(_, page, size), let .following(_, page, size),
             let .topics(page, size),
             let .topicPosts(_, page, size),
             let .commentReplies(_, page, size), let .groupPosts(_, page, size):
            return ["page": max(page, 0), "size": max(size, 1)]
        case let .follow(targetUserId):
            return ["targetUserId": targetUserId]
        case .unfollow:
            return [:]
        case let .commentCreate(postId, content, parentId):
            var body: [String: Any] = ["postId": postId, "content": content]
            if let parentId = parentId, !parentId.isEmpty {
                body["parentId"] = parentId
            }
            return body
        case .commentDelete:
            return [:]
        case let .commentList(bizType, bizId, page, size):
            return [
                "bizType": bizType,
                "bizId": bizId,
                "page": max(page, 0),
                "size": max(size, 1)
            ]
        case let .commentCreateForBiz(bizType, bizId, content, parentId):
            var body: [String: Any] = ["bizType": bizType, "bizId": bizId, "content": content]
            if let parentId = parentId, !parentId.isEmpty {
                body["parentId"] = parentId
            }
            return body
        case let .interactionStat(bizType, bizId):
            return ["bizType": bizType, "bizId": bizId]
        case let .like(targetType, targetId):
            return ["targetType": targetType, "targetId": targetId]
        case .unlike:
            return [:]
        case let .postCreate(content, images, location):
            return Self.postBody(content: content, images: images, location: location)
        case let .postUpdate(_, content, images, location):
            return Self.postBody(content: content, images: images, location: location)
        case .postDelete:
            return [:]
        case let .postRepost(_, content):
            var body: [String: Any] = [:]
            if let content = content, !content.isEmpty {
                body["content"] = content
            }
            return body
        case let .imageUploadGenerate(originalFilename, contentType, size):
            return [
                "originalFilename": originalFilename,
                "contentType": contentType,
                "size": size
            ]
        }
    }
}

/// 社区域 API 客户端（23 个接口）
struct CommunityAPI {

    static let commBasePath = "/api/mobile/comm/v1"

    private let client: any APIClientProtocol

    init(client: any APIClientProtocol = AppDependencies.shared.apiClient) {
        self.client = client
    }

    /// 社区个人主页统计（成功码 `000000`，`data` 为 `CommProfile`）
    func commProfile(userId: String) async -> Result<TspManager.MetadataEnvelope<CommProfile>, Error> {
        await client.sendWithMetadata(CommunityEndpoint.profile(userId: userId), as: CommProfile.self)
    }

    /// 用户发布的帖子分页（`GET /user/{userId}/posts`，page 0 基）
    ///
    /// 契约（MKT-COMM 已实现，IOS-APP-DSN-CR-033）：返回 `CommPageView<CommPostView>`，
    /// 仅含已发布帖子、排除拉黑关系；查看本人帖子需登录，账号由 SGW 从 Token 解析。
    /// `userId` 作为路径段严格编码（`/` 不改变路由层级）。
    func commUserPosts(userId: String, page: Int, size: Int) async -> Result<TspManager.MetadataEnvelope<CommPageDTO<CommPostDTO>>, Error> {
        await client.sendWithMetadata(CommunityEndpoint.userPosts(userId: userId, page: page, size: size),
                                      as: CommPageDTO<CommPostDTO>.self)
    }

    // MARK: - 社区关注 / 粉丝（IOS-APP-DSN-CR-034 §42.2，MKT-COMM-DSN-CR-009/010）

    /// 关注（幂等，需登录）
    func commFollow(targetUserId: String) async -> Result<TspManager.MetadataEnvelope<CommFollowDTO>, Error> {
        await client.sendWithMetadata(CommunityEndpoint.follow(targetUserId: targetUserId), as: CommFollowDTO.self)
    }

    /// 取消关注（幂等，需登录；服务端为 query 参数）
    func commUnfollow(targetUserId: String) async -> Result<TspManager.MetadataEnvelope<CommFollowDTO>, Error> {
        await client.sendWithMetadata(CommunityEndpoint.unfollow(targetUserId: targetUserId), as: CommFollowDTO.self)
    }

    /// 粉丝列表分页（匿名可读，page 0 基）
    func commFollowers(userId: String, page: Int, size: Int) async -> Result<TspManager.MetadataEnvelope<CommPageDTO<CommUserRefDTO>>, Error> {
        await client.sendWithMetadata(CommunityEndpoint.followers(userId: userId, page: page, size: size),
                                      as: CommPageDTO<CommUserRefDTO>.self)
    }

    /// 关注列表分页（匿名可读，page 0 基）
    func commFollowing(userId: String, page: Int, size: Int) async -> Result<TspManager.MetadataEnvelope<CommPageDTO<CommUserRefDTO>>, Error> {
        await client.sendWithMetadata(CommunityEndpoint.following(userId: userId, page: page, size: size),
                                      as: CommPageDTO<CommUserRefDTO>.self)
    }

    // MARK: - 话题列表（IOS-APP-DSN-CR-040 §48.2）

    /// 话题列表分页（`GET /topic`，置顶优先；`page` 从 0 起）
    func commTopics(page: Int, size: Int) async -> Result<TspManager.MetadataEnvelope<CommPageDTO<CommTopicDTO>>, Error> {
        await client.sendWithMetadata(CommunityEndpoint.topics(page: page, size: size),
                                      as: CommPageDTO<CommTopicDTO>.self)
    }

    /// 话题下帖子列表分页（IOS-APP-DSN-CR-041，`GET /topic/{topicId}/posts`，匿名可读，`page` 从 0 起）
    ///
    /// `topicId` 作为路径段严格百分号编码（`/` 不改变路由层级）；
    /// 响应复用 `CommPageView<CommPostView>` → `CommPageDTO<CommPostDTO>`。
    func commTopicPosts(topicId: String, page: Int, size: Int) async -> Result<TspManager.MetadataEnvelope<CommPageDTO<CommPostDTO>>, Error> {
        await client.sendWithMetadata(CommunityEndpoint.topicPosts(topicId: topicId, page: page, size: size),
                                      as: CommPageDTO<CommPostDTO>.self)
    }

    // MARK: - 社区帖子 / 评论 / 社群（IOS-APP-DSN-CR-026 §34.4）

    /// 帖子详情（返回 post + 根评论一页）
    func commPostDetail(postId: String) async -> Result<TspManager.MetadataEnvelope<CommPostDetailDTO>, Error> {
        await client.sendWithMetadata(CommunityEndpoint.postDetail(postId: postId), as: CommPostDetailDTO.self)
    }

    /// 楼中楼回复分页（`page` 从 0 起）
    func commCommentReplies(rootId: String, page: Int, size: Int) async -> Result<TspManager.MetadataEnvelope<CommPageDTO<CommCommentDTO>>, Error> {
        await client.sendWithMetadata(CommunityEndpoint.commentReplies(rootId: rootId, page: page, size: size),
                                      as: CommPageDTO<CommCommentDTO>.self)
    }

    /// 发表评论 / 回复（需登录）
    func commCommentCreate(postId: String,
                           content: String,
                           parentId: String?) async -> Result<TspManager.MetadataEnvelope<CommCommentDTO>, Error> {
        await client.sendWithMetadata(CommunityEndpoint.commentCreate(postId: postId, content: content, parentId: parentId),
                                      as: CommCommentDTO.self)
    }

    /// 删除自己的评论（需登录）
    func commCommentDelete(commentId: String) async -> Result<TspManager.MetadataEnvelope<NoReply>, Error> {
        await client.sendWithMetadata(CommunityEndpoint.commentDelete(commentId: commentId), as: NoReply.self)
    }

    /// 群详情（公开只读）
    func commGroupDetail(groupId: String) async -> Result<TspManager.MetadataEnvelope<CommGroupDTO>, Error> {
        await client.sendWithMetadata(CommunityEndpoint.groupDetail(groupId: groupId), as: CommGroupDTO.self)
    }

    /// 群内帖子分页（公开只读，`page` 从 0 起）
    func commGroupPosts(groupId: String, page: Int, size: Int) async -> Result<TspManager.MetadataEnvelope<CommPageDTO<CommPostDTO>>, Error> {
        await client.sendWithMetadata(CommunityEndpoint.groupPosts(groupId: groupId, page: page, size: size),
                                      as: CommPageDTO<CommPostDTO>.self)
    }

    // MARK: - 通用互动（活动评论 / 点赞 / 计数，IOS-APP-DSN-CR-027 §35.5）

    /// 按互动目标取一级评论（`page` 从 0 起）
    func commCommentList(bizType: String,
                         bizId: String,
                         page: Int,
                         size: Int) async -> Result<TspManager.MetadataEnvelope<CommPageDTO<CommCommentDTO>>, Error> {
        await client.sendWithMetadata(CommunityEndpoint.commentList(bizType: bizType, bizId: bizId, page: page, size: size),
                                      as: CommPageDTO<CommCommentDTO>.self)
    }

    /// 按互动目标发表评论 / 回复（需登录）
    func commCommentCreate(bizType: String,
                           bizId: String,
                           content: String,
                           parentId: String?) async -> Result<TspManager.MetadataEnvelope<CommCommentDTO>, Error> {
        await client.sendWithMetadata(CommunityEndpoint.commentCreateForBiz(bizType: bizType,
                                                                            bizId: bizId,
                                                                            content: content,
                                                                            parentId: parentId),
                                      as: CommCommentDTO.self)
    }

    /// 互动计数与点赞状态（匿名可读；`liked` 匿名恒 false）
    func commInteractionStat(bizType: String,
                             bizId: String) async -> Result<TspManager.MetadataEnvelope<CommInteractionStatDTO>, Error> {
        await client.sendWithMetadata(CommunityEndpoint.interactionStat(bizType: bizType, bizId: bizId),
                                      as: CommInteractionStatDTO.self)
    }

    /// 点赞（`targetType=ACTIVITY`，幂等，需登录）
    func commLike(targetType: String,
                  targetId: String) async -> Result<TspManager.MetadataEnvelope<CommLikeDTO>, Error> {
        await client.sendWithMetadata(CommunityEndpoint.like(targetType: targetType, targetId: targetId),
                                      as: CommLikeDTO.self)
    }

    /// 取消点赞（服务端为 query 参数，DELETE 不走 JSON body）
    func commUnlike(targetType: String,
                    targetId: String) async -> Result<TspManager.MetadataEnvelope<CommLikeDTO>, Error> {
        await client.sendWithMetadata(CommunityEndpoint.unlike(targetType: targetType, targetId: targetId),
                                      as: CommLikeDTO.self)
    }

    // MARK: - 社区帖子写操作与图片上传（IOS-APP-DSN-CR-032 §40.3）

    /// 发帖（`content` 可空：仅图片；`location` 可选，nil 不编码）
    func commPostCreate(content: String?,
                        images: [String],
                        location: CommPostLocationDTO? = nil) async -> Result<TspManager.MetadataEnvelope<CommPostDTO>, Error> {
        await client.sendWithMetadata(CommunityEndpoint.postCreate(content: content, images: images, location: location),
                                      as: CommPostDTO.self)
    }

    /// 编辑帖子（重新进入待审核；`location` 为 nil 表示清除位置）
    func commPostUpdate(postId: String,
                        content: String?,
                        images: [String],
                        location: CommPostLocationDTO? = nil) async -> Result<TspManager.MetadataEnvelope<CommPostDTO>, Error> {
        await client.sendWithMetadata(CommunityEndpoint.postUpdate(postId: postId,
                                                                   content: content,
                                                                   images: images,
                                                                   location: location),
                                      as: CommPostDTO.self)
    }

    /// 删除自己的帖子
    func commPostDelete(postId: String) async -> Result<TspManager.MetadataEnvelope<NoReply>, Error> {
        await client.sendWithMetadata(CommunityEndpoint.postDelete(postId: postId), as: NoReply.self)
    }

    /// 转发帖子（仅附言，不传图片）
    func commPostRepost(postId: String,
                        content: String?) async -> Result<TspManager.MetadataEnvelope<CommPostDTO>, Error> {
        await client.sendWithMetadata(CommunityEndpoint.postRepost(postId: postId, content: content),
                                      as: CommPostDTO.self)
    }

    /// 申请图片上传（返回 EDD-OSS 预签名 PUT 地址）
    func commImageUploadGenerate(originalFilename: String,
                                 contentType: String,
                                 size: Int64) async -> Result<TspManager.MetadataEnvelope<CommImageUploadTaskDTO>, Error> {
        await client.sendWithMetadata(CommunityEndpoint.imageUploadGenerate(originalFilename: originalFilename,
                                                                            contentType: contentType,
                                                                            size: size),
                                      as: CommImageUploadTaskDTO.self)
    }

    /// 完成图片上传确认（返回可访问地址 accessUrl）
    func commImageUploadComplete(objectId: String) async -> Result<TspManager.MetadataEnvelope<CommImageUploadedImageDTO>, Error> {
        await client.sendWithMetadata(CommunityEndpoint.imageUploadComplete(objectId: objectId),
                                      as: CommImageUploadedImageDTO.self)
    }

    /// 预签名地址直传（IOS-APP-DSN-CR-003 RD-003-3 / CR-032 §40.3）
    ///
    /// - 使用**绝对** `uploadUrl` 原值，不做 `baseURL` 拼接、不改写 query；
    /// - 不经 `TspManager`，不携带 `Authorization` / `X-Client-Id` / `X-Device-Id`；
    /// - 仅发送 `Content-Type`（与申请响应值一致），非 2xx 由调用方判定为失败。
    func commImagePutBinary(url: String,
                            data: Data,
                            contentType: String) async -> Result<Int, Error> {
        await client.putBinary(url: url, data: data, contentType: contentType)
    }

}
