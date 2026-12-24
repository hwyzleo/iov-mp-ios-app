//
//  CommunityTestSupport.swift
//  iovTests
//
//  Created by CR IOS-APP-DSN-CR-026 on 2026/12/08.
//

import Foundation
import XCTest
import Combine
import UIKit
@testable import iov

// MARK: - 响应包络

func communityEnvelope(data: Any?, code: String = "000000") -> Data {
    var payload: [String: Any] = [
        "code": code,
        "message": code == "000000" ? "ok" : "error",
        "ts": 1_700_000_000_000,
        "timestamp": 1_700_000_000_000
    ]
    if let data = data {
        payload["data"] = data
    }
    return try! JSONSerialization.data(withJSONObject: payload)
}

func communityJSON(_ payload: Any) -> Data {
    return try! JSONSerialization.data(withJSONObject: payload)
}

// MARK: - 探索页社区条目

func communityFeedComponent(_ componentId: String,
                            items: [Any],
                            hasMore: Bool = false,
                            nextCursor: String? = nil,
                            sort: String? = nil,
                            title: String? = nil) -> [String: Any] {
    var payload: [String: Any] = [
        "type": "COMMUNITY_FEED",
        "componentId": componentId,
        "sortNo": 1,
        "items": items
    ]
    if let title = title { payload["title"] = title }
    if let sort = sort { payload["sort"] = sort }
    if hasMore {
        payload["hasMore"] = true
        payload["nextCursor"] = nextCursor
    }
    return payload
}

func communityGroupComponent(_ componentId: String,
                             items: [Any],
                             total: Int = 0,
                             page: Int = 0,
                             size: Int = 10,
                             hasMore: Bool = false,
                             groupType: String? = nil,
                             columns: Int? = nil,
                             title: String? = nil) -> [String: Any] {
    var payload: [String: Any] = [
        "type": "COMMUNITY_GROUP",
        "componentId": componentId,
        "sortNo": 1,
        "items": items,
        "total": total,
        "page": page,
        "size": size,
        "hasMore": hasMore
    ]
    if let groupType = groupType { payload["groupType"] = groupType }
    if let columns = columns { payload["columns"] = columns }
    if let title = title { payload["title"] = title }
    return payload
}

func communityPostItem(_ postId: String,
                       authorName: String? = "作者",
                       content: String = "帖子正文",
                       images: [Any] = [],
                       imageLayout: String? = nil,
                       topics: [String] = [],
                       groupId: String? = nil,
                       viewCount: Int = 10,
                       likeCount: Int = 2,
                       commentCount: Int = 1,
                       createdAt: String = "2026-12-08T06:25:40.506Z") -> [String: Any] {
    var payload: [String: Any] = [
        "itemType": "POST",
        "postId": postId,
        "userId": "u-\(postId)",
        "content": content,
        "images": images,
        "imageCount": images.count,
        "topics": topics,
        "viewCount": viewCount,
        "likeCount": likeCount,
        "commentCount": commentCount,
        "createdAt": createdAt,
        "target": ["type": "POST", "postId": postId]
    ]
    if let authorName = authorName { payload["authorName"] = authorName }
    if let imageLayout = imageLayout { payload["imageLayout"] = imageLayout }
    if let groupId = groupId { payload["groupId"] = groupId }
    return payload
}

func communityGroupItem(_ groupId: String,
                        name: String = "车友群",
                        groupType: String? = "CAR_FRIEND",
                        description: String? = "群里聊聊车",
                        memberCount: Int = 12,
                        vehicleSeriesName: String? = "XREHC") -> [String: Any] {
    var payload: [String: Any] = [
        "itemType": "GROUP",
        "groupId": groupId,
        "name": name,
        "memberCount": memberCount,
        "target": ["type": "GROUP", "groupId": groupId]
    ]
    if let groupType = groupType { payload["groupType"] = groupType }
    if let description = description { payload["description"] = description }
    if let vehicleSeriesName = vehicleSeriesName { payload["vehicleSeriesName"] = vehicleSeriesName }
    return payload
}

// MARK: - 社区域 DTO

func communityPostDTO(_ postId: String,
                      authorName: String? = "作者",
                      content: String = "帖子正文",
                      images: [String] = [],
                      topics: [String] = [],
                      groupId: String? = nil,
                      location: [String: Any]? = nil,
                      viewCount: Int64 = 10,
                      likeCount: Int64 = 2,
                      commentCount: Int64 = 1,
                      createdAt: String = "2026-12-08T06:25:40.506Z") -> [String: Any] {
    var payload: [String: Any] = [
        "postId": postId,
        "userId": "u-\(postId)",
        "content": content,
        "images": images,
        "topics": topics,
        "status": "PUBLISHED",
        "stat": [
            "viewCount": viewCount,
            "likeCount": likeCount,
            "commentCount": commentCount,
            "favoriteCount": 0,
            "shareCount": 0
        ],
        "createdAt": createdAt
    ]
    if let authorName = authorName { payload["authorName"] = authorName }
    if let groupId = groupId { payload["groupId"] = groupId }
    if let location = location { payload["location"] = location }
    return payload
}

func communityCommentDTO(_ commentId: String,
                         postId: String = "post-1",
                         authorName: String? = "评论者",
                         content: String = "评论内容",
                         rootId: String? = "0",
                         parentId: String? = "0",
                         replyToUserId: String? = nil,
                         replyCount: Int64 = 0,
                         likeCount: Int64 = 0,
                         createdAt: String = "2026-12-08T07:25:40.506Z") -> [String: Any] {
    var payload: [String: Any] = [
        "commentId": commentId,
        "postId": postId,
        "userId": "u-\(commentId)",
        "content": content,
        "likeCount": likeCount,
        "replyCount": replyCount,
        "createdAt": createdAt
    ]
    if let authorName = authorName { payload["authorName"] = authorName }
    if let rootId = rootId { payload["rootId"] = rootId }
    if let parentId = parentId { payload["parentId"] = parentId }
    if let replyToUserId = replyToUserId { payload["replyToUserId"] = replyToUserId }
    return payload
}

func communityPage(_ items: [Any], total: Int, page: Int, size: Int) -> [String: Any] {
    return ["items": items, "total": total, "page": page, "size": size]
}

func communityGroupDTO(_ groupId: String,
                       name: String = "车友群",
                       groupType: String = "CAR_FRIEND",
                       vehicleSeriesName: String? = "XREHC",
                       description: String? = "群里聊聊车",
                       memberCount: Int = 12,
                       relation: String? = nil) -> [String: Any] {
    var payload: [String: Any] = [
        "groupId": groupId,
        "name": name,
        "groupType": groupType,
        "memberLimit": 500,
        "memberCount": memberCount,
        "joinMode": "FREE",
        "status": "ACTIVE"
    ]
    if let vehicleSeriesName = vehicleSeriesName { payload["vehicleSeriesName"] = vehicleSeriesName }
    if let description = description { payload["description"] = description }
    if let relation = relation { payload["relation"] = relation }
    return payload
}

// MARK: - 社区域替身

final class FakeCommunityService: CommunityServiceProtocol {

    struct RepliesCall: Equatable {
        let rootId: String
        let page: Int
        let size: Int
    }

    struct GroupPostsCall: Equatable {
        let groupId: String
        let page: Int
        let size: Int
    }

    struct CreateCall: Equatable {
        let postId: String
        let content: String
        let parentId: String?
    }

    var detailResults: [Result<CommunityPostDetailViewState, CommunityFailure>] = []
    var repliesResults: [Result<CommunityReplyPageViewState, CommunityFailure>] = []
    var createResults: [Result<CommunityCommentViewState, CommunityFailure>] = []
    var deleteResults: [Result<Void, CommunityFailure>] = []
    var groupResults: [Result<CommunityGroupViewState, CommunityFailure>] = []
    var groupPostsResults: [Result<CommunityGroupPostsViewState, CommunityFailure>] = []
    var commentsPageResults: [Result<CommunityCommentPageViewState, CommunityFailure>] = []
    var bizCreateResults: [Result<CommunityCommentViewState, CommunityFailure>] = []
    var statResults: [Result<CommunityInteractionStatViewState, CommunityFailure>] = []
    var likeResults: [Result<CommunityLikeResultViewState, CommunityFailure>] = []


    private(set) var detailCalls: [String] = []
    private(set) var repliesCalls: [RepliesCall] = []
    private(set) var createCalls: [CreateCall] = []
    private(set) var deleteCalls: [String] = []
    private(set) var groupCalls: [String] = []
    private(set) var groupPostsCalls: [GroupPostsCall] = []

    func loadPostDetail(postId: String,
                        completion: @escaping (Result<CommunityPostDetailViewState, CommunityFailure>) -> Void) {
        detailCalls.append(postId)
        guard !detailResults.isEmpty else {
            completion(.failure(.invalidResponse))
            return
        }
        completion(detailResults.removeFirst())
    }

    func loadReplies(rootId: String,
                     page: Int,
                     size: Int,
                     completion: @escaping (Result<CommunityReplyPageViewState, CommunityFailure>) -> Void) {
        repliesCalls.append(RepliesCall(rootId: rootId, page: page, size: size))
        guard !repliesResults.isEmpty else {
            completion(.failure(.invalidResponse))
            return
        }
        completion(repliesResults.removeFirst())
    }

    func createComment(postId: String,
                       content: String,
                       parentId: String?,
                       completion: @escaping (Result<CommunityCommentViewState, CommunityFailure>) -> Void) {
        createCalls.append(CreateCall(postId: postId, content: content, parentId: parentId))
        guard !createResults.isEmpty else {
            completion(.failure(.invalidResponse))
            return
        }
        completion(createResults.removeFirst())
    }

    func deleteComment(commentId: String,
                       completion: @escaping (Result<Void, CommunityFailure>) -> Void) {
        deleteCalls.append(commentId)
        guard !deleteResults.isEmpty else {
            completion(.failure(.invalidResponse))
            return
        }
        completion(deleteResults.removeFirst())
    }

    func loadGroup(groupId: String,
                   completion: @escaping (Result<CommunityGroupViewState, CommunityFailure>) -> Void) {
        groupCalls.append(groupId)
        guard !groupResults.isEmpty else {
            completion(.failure(.invalidResponse))
            return
        }
        completion(groupResults.removeFirst())
    }

    func loadGroupPosts(groupId: String,
                        page: Int,
                        size: Int,
                        completion: @escaping (Result<CommunityGroupPostsViewState, CommunityFailure>) -> Void) {
        groupPostsCalls.append(GroupPostsCall(groupId: groupId, page: page, size: size))
        guard !groupPostsResults.isEmpty else {
            completion(.failure(.invalidResponse))
            return
        }
        completion(groupPostsResults.removeFirst())
    }

    // MARK: - 用户帖子分页（CR-033）

    struct UserPostsCall: Equatable {
        let userId: String
        let page: Int
        let size: Int
    }

    var userPostsResults: [Result<CommunityUserPostsViewState, CommunityFailure>] = []
    private(set) var userPostsCalls: [UserPostsCall] = []
    /// 延迟完成模式：为 true 时把结果挂起，由用例调 `flushUserPosts(at:)` 触发（迟到响应用例）
    var defersUserPostsCompletion = false
    private(set) var pendingUserPosts: [(result: Result<CommunityUserPostsViewState, CommunityFailure>,
                                        completion: (Result<CommunityUserPostsViewState, CommunityFailure>) -> Void)] = []

    func loadUserPosts(userId: String,
                       page: Int,
                       size: Int,
                       completion: @escaping (Result<CommunityUserPostsViewState, CommunityFailure>) -> Void) {
        userPostsCalls.append(UserPostsCall(userId: userId, page: page, size: size))
        guard !userPostsResults.isEmpty else {
            completion(.failure(.invalidResponse))
            return
        }
        let result = userPostsResults.removeFirst()
        if defersUserPostsCompletion {
            pendingUserPosts.append((result: result, completion: completion))
            return
        }
        completion(result)
    }

    /// 手动触发挂起的用户帖子响应（按挂起顺序下标）
    func flushUserPosts(at index: Int = 0) {
        guard pendingUserPosts.indices.contains(index) else { return }
        let pending = pendingUserPosts.remove(at: index)
        pending.completion(pending.result)
    }

    // MARK: - 通用互动（CR-027）

    struct BizCommentsCall: Equatable {
        let bizType: String
        let bizId: String
        let page: Int
        let size: Int
    }

    struct BizCreateCall: Equatable {
        let bizType: String
        let bizId: String
        let content: String
        let parentId: String?
    }

    struct LikeCall: Equatable {
        let liked: Bool
        let targetType: String
        let targetId: String
    }

    private(set) var bizCommentsCalls: [BizCommentsCall] = []
    private(set) var bizCreateCalls: [BizCreateCall] = []
    private(set) var statCalls: [(bizType: String, bizId: String)] = []
    private(set) var likeCalls: [LikeCall] = []

    func loadComments(bizType: String,
                      bizId: String,
                      page: Int,
                      size: Int,
                      completion: @escaping (Result<CommunityCommentPageViewState, CommunityFailure>) -> Void) {
        bizCommentsCalls.append(BizCommentsCall(bizType: bizType, bizId: bizId, page: page, size: size))
        guard !commentsPageResults.isEmpty else {
            completion(.failure(.invalidResponse))
            return
        }
        completion(commentsPageResults.removeFirst())
    }

    func createComment(bizType: String,
                       bizId: String,
                       content: String,
                       parentId: String?,
                       completion: @escaping (Result<CommunityCommentViewState, CommunityFailure>) -> Void) {
        bizCreateCalls.append(BizCreateCall(bizType: bizType, bizId: bizId, content: content, parentId: parentId))
        guard !bizCreateResults.isEmpty else {
            completion(.failure(.invalidResponse))
            return
        }
        completion(bizCreateResults.removeFirst())
    }

    func loadInteractionStat(bizType: String,
                             bizId: String,
                             completion: @escaping (Result<CommunityInteractionStatViewState, CommunityFailure>) -> Void) {
        statCalls.append((bizType, bizId))
        guard !statResults.isEmpty else {
            completion(.failure(.invalidResponse))
            return
        }
        completion(statResults.removeFirst())
    }

    func like(targetType: String,
              targetId: String,
              completion: @escaping (Result<CommunityLikeResultViewState, CommunityFailure>) -> Void) {
        likeCalls.append(LikeCall(liked: true, targetType: targetType, targetId: targetId))
        guard !likeResults.isEmpty else {
            completion(.failure(.invalidResponse))
            return
        }
        completion(likeResults.removeFirst())
    }

    func unlike(targetType: String,
                targetId: String,
                completion: @escaping (Result<CommunityLikeResultViewState, CommunityFailure>) -> Void) {
        likeCalls.append(LikeCall(liked: false, targetType: targetType, targetId: targetId))
        guard !likeResults.isEmpty else {
            completion(.failure(.invalidResponse))
            return
        }
        completion(likeResults.removeFirst())
    }

    // MARK: - 发帖 / 编辑 / 删除 / 转发与图片上传（CR-032）

    struct CreatePostCall: Equatable {
        let content: String?
        let images: [String]
        let location: CommunityPostLocation?
    }

    struct UpdatePostCall: Equatable {
        let postId: String
        let content: String?
        let images: [String]
        let location: CommunityPostLocation?
    }

    struct RepostCall: Equatable {
        let postId: String
        let content: String?
    }

    struct ImageUploadRequestCall: Equatable {
        let filename: String
        let contentType: String
        let size: Int64
    }

    var createPostResults: [Result<ExplorePostItemViewState, CommunityFailure>] = []
    var updatePostResults: [Result<ExplorePostItemViewState, CommunityFailure>] = []
    var deletePostResults: [Result<Void, CommunityFailure>] = []
    var repostResults: [Result<ExplorePostItemViewState, CommunityFailure>] = []
    var imageUploadTaskResults: [Result<CommunityImageUploadTaskViewState, CommunityFailure>] = []
    var imageUploadBinaryResults: [Result<Void, CommunityFailure>] = []
    var imageCompleteResults: [Result<CommunityImageUploadResultViewState, CommunityFailure>] = []

    private(set) var createPostCalls: [CreatePostCall] = []
    private(set) var updatePostCalls: [UpdatePostCall] = []
    private(set) var deletePostCalls: [String] = []
    private(set) var repostCalls: [RepostCall] = []
    private(set) var imageUploadRequestCalls: [ImageUploadRequestCall] = []
    private(set) var imageUploadBinaryCalls: [String] = []
    private(set) var imageCompleteCalls: [String] = []

    func createPost(content: String?,
                    images: [String],
                    location: CommunityPostLocation?,
                    completion: @escaping (Result<ExplorePostItemViewState, CommunityFailure>) -> Void) {
        createPostCalls.append(CreatePostCall(content: content, images: images, location: location))
        guard !createPostResults.isEmpty else {
            completion(.failure(.invalidResponse))
            return
        }
        completion(createPostResults.removeFirst())
    }

    func updatePost(postId: String,
                    content: String?,
                    images: [String],
                    location: CommunityPostLocation?,
                    completion: @escaping (Result<ExplorePostItemViewState, CommunityFailure>) -> Void) {
        updatePostCalls.append(UpdatePostCall(postId: postId, content: content, images: images, location: location))
        guard !updatePostResults.isEmpty else {
            completion(.failure(.invalidResponse))
            return
        }
        completion(updatePostResults.removeFirst())
    }

    func deletePost(postId: String,
                    completion: @escaping (Result<Void, CommunityFailure>) -> Void) {
        deletePostCalls.append(postId)
        guard !deletePostResults.isEmpty else {
            completion(.failure(.invalidResponse))
            return
        }
        completion(deletePostResults.removeFirst())
    }

    func repostPost(postId: String,
                    content: String?,
                    completion: @escaping (Result<ExplorePostItemViewState, CommunityFailure>) -> Void) {
        repostCalls.append(RepostCall(postId: postId, content: content))
        guard !repostResults.isEmpty else {
            completion(.failure(.invalidResponse))
            return
        }
        completion(repostResults.removeFirst())
    }

    func requestImageUpload(filename: String,
                            contentType: String,
                            size: Int64,
                            completion: @escaping (Result<CommunityImageUploadTaskViewState, CommunityFailure>) -> Void) {
        imageUploadRequestCalls.append(ImageUploadRequestCall(filename: filename,
                                                            contentType: contentType,
                                                            size: size))
        guard !imageUploadTaskResults.isEmpty else {
            completion(.failure(.invalidResponse))
            return
        }
        completion(imageUploadTaskResults.removeFirst())
    }

    func uploadImageBinary(task: CommunityImageUploadTaskViewState,
                           data: Data,
                           completion: @escaping (Result<Void, CommunityFailure>) -> Void) {
        imageUploadBinaryCalls.append(task.objectId)
        guard !imageUploadBinaryResults.isEmpty else {
            completion(.success(()))
            return
        }
        completion(imageUploadBinaryResults.removeFirst())
    }

    func completeImageUpload(objectId: String,
                             completion: @escaping (Result<CommunityImageUploadResultViewState, CommunityFailure>) -> Void) {
        imageCompleteCalls.append(objectId)
        guard !imageCompleteResults.isEmpty else {
            completion(.failure(.invalidResponse))
            return
        }
        completion(imageCompleteResults.removeFirst())
    }

    // MARK: - 关注 / 粉丝 / 他人主页（CR-034）

    struct FollowCall: Equatable {
        let targetUserId: String
        /// true = 关注，false = 取关
        let follow: Bool
    }

    struct FollowPageCall: Equatable {
        let userId: String
        let page: Int
        let size: Int
    }

    var followResults: [Result<CommunityFollowResultViewState, CommunityFailure>] = []
    var profileResults: [Result<CommunityUserProfileViewState, CommunityFailure>] = []
    var followersResults: [Result<CommunityFollowPageViewState, CommunityFailure>] = []
    var followingResults: [Result<CommunityFollowPageViewState, CommunityFailure>] = []

    private(set) var followCalls: [FollowCall] = []
    private(set) var profileCalls: [String] = []
    private(set) var followersCalls: [FollowPageCall] = []
    private(set) var followingCalls: [FollowPageCall] = []

    /// 延迟完成模式：为 true 时把关注 / 取关结果挂起，由用例手动触发（防重复 / 迟到响应用例）
    var defersFollowCompletion = false
    private(set) var pendingFollows: [(result: Result<CommunityFollowResultViewState, CommunityFailure>,
                                       completion: (Result<CommunityFollowResultViewState, CommunityFailure>) -> Void)] = []

    /// 延迟完成模式：为 true 时把主页头部结果挂起
    var defersProfileCompletion = false
    private(set) var pendingProfiles: [(result: Result<CommunityUserProfileViewState, CommunityFailure>,
                                         completion: (Result<CommunityUserProfileViewState, CommunityFailure>) -> Void)] = []

    func follow(targetUserId: String,
                completion: @escaping (Result<CommunityFollowResultViewState, CommunityFailure>) -> Void) {
        followCalls.append(FollowCall(targetUserId: targetUserId, follow: true))
        guard !followResults.isEmpty else {
            completion(.failure(.invalidResponse))
            return
        }
        let result = followResults.removeFirst()
        if defersFollowCompletion {
            pendingFollows.append((result, completion))
            return
        }
        completion(result)
    }

    func unfollow(targetUserId: String,
                  completion: @escaping (Result<CommunityFollowResultViewState, CommunityFailure>) -> Void) {
        followCalls.append(FollowCall(targetUserId: targetUserId, follow: false))
        guard !followResults.isEmpty else {
            completion(.failure(.invalidResponse))
            return
        }
        let result = followResults.removeFirst()
        if defersFollowCompletion {
            pendingFollows.append((result, completion))
            return
        }
        completion(result)
    }

    func profile(userId: String,
                 completion: @escaping (Result<CommunityUserProfileViewState, CommunityFailure>) -> Void) {
        profileCalls.append(userId)
        guard !profileResults.isEmpty else {
            completion(.failure(.invalidResponse))
            return
        }
        let result = profileResults.removeFirst()
        if defersProfileCompletion {
            pendingProfiles.append((result, completion))
            return
        }
        completion(result)
    }

    func loadFollowers(userId: String,
                       page: Int,
                       size: Int,
                       completion: @escaping (Result<CommunityFollowPageViewState, CommunityFailure>) -> Void) {
        followersCalls.append(FollowPageCall(userId: userId, page: page, size: size))
        guard !followersResults.isEmpty else {
            completion(.failure(.invalidResponse))
            return
        }
        completion(followersResults.removeFirst())
    }

    func loadFollowing(userId: String,
                       page: Int,
                       size: Int,
                       completion: @escaping (Result<CommunityFollowPageViewState, CommunityFailure>) -> Void) {
        followingCalls.append(FollowPageCall(userId: userId, page: page, size: size))
        guard !followingResults.isEmpty else {
            completion(.failure(.invalidResponse))
            return
        }
        completion(followingResults.removeFirst())
    }

    /// 手动触发挂起的关注 / 取关响应
    func flushFollow(at index: Int = 0) {
        guard pendingFollows.indices.contains(index) else { return }
        let pending = pendingFollows.remove(at: index)
        pending.completion(pending.result)
    }

    /// 手动触发挂起的主页头部响应
    func flushProfile(at index: Int = 0) {
        guard pendingProfiles.indices.contains(index) else { return }
        let pending = pendingProfiles.remove(at: index)
        pending.completion(pending.result)
    }

    // MARK: - 话题列表（CR-040）

    struct TopicsCall: Equatable {
        let page: Int
        let size: Int
    }

    var topicsResults: [Result<CommunityTopicPageViewState, CommunityFailure>] = []
    private(set) var topicsCalls: [TopicsCall] = []
    /// 延迟完成模式：为 true 时把话题分页结果挂起，由用例调 `flushTopics(at:)` 触发
    var defersTopicsCompletion = false
    private(set) var pendingTopics: [(result: Result<CommunityTopicPageViewState, CommunityFailure>,
                                      completion: (Result<CommunityTopicPageViewState, CommunityFailure>) -> Void)] = []

    func loadTopics(page: Int,
                    size: Int,
                    completion: @escaping (Result<CommunityTopicPageViewState, CommunityFailure>) -> Void) {
        topicsCalls.append(TopicsCall(page: page, size: size))
        guard !topicsResults.isEmpty else {
            completion(.failure(.invalidResponse))
            return
        }
        let result = topicsResults.removeFirst()
        if defersTopicsCompletion {
            pendingTopics.append((result, completion))
            return
        }
        completion(result)
    }

    /// 手动触发挂起的话题分页响应
    func flushTopics(at index: Int = 0) {
        guard pendingTopics.indices.contains(index) else { return }
        let pending = pendingTopics.remove(at: index)
        pending.completion(pending.result)
    }

    // MARK: - 话题下帖子列表（CR-041）

    struct TopicPostsCall: Equatable {
        let topicId: String
        let page: Int
        let size: Int
    }

    var topicPostsResults: [Result<CommunityTopicPostsViewState, CommunityFailure>] = []
    private(set) var topicPostsCalls: [TopicPostsCall] = []
    /// 延迟完成模式：为 true 时把话题帖子分页结果挂起，由用例调 `flushTopicPosts(at:)` 触发
    var defersTopicPostsCompletion = false
    private(set) var pendingTopicPosts: [(result: Result<CommunityTopicPostsViewState, CommunityFailure>,
                                          completion: (Result<CommunityTopicPostsViewState, CommunityFailure>) -> Void)] = []

    func loadTopicPosts(topicId: String,
                        page: Int,
                        size: Int,
                        completion: @escaping (Result<CommunityTopicPostsViewState, CommunityFailure>) -> Void) {
        topicPostsCalls.append(TopicPostsCall(topicId: topicId, page: page, size: size))
        guard !topicPostsResults.isEmpty else {
            completion(.failure(.invalidResponse))
            return
        }
        let result = topicPostsResults.removeFirst()
        if defersTopicPostsCompletion {
            pendingTopicPosts.append((result, completion))
            return
        }
        completion(result)
    }

    /// 手动触发挂起的话题帖子分页响应
    func flushTopicPosts(at index: Int = 0) {
        guard pendingTopicPosts.indices.contains(index) else { return }
        let pending = pendingTopicPosts.remove(at: index)
        pending.completion(pending.result)
    }
}

final class CommunityFakeLoginGate: LoginGateProviding {

    var isLoggedIn: Bool
    private let subject = CurrentValueSubject<Bool, Never>(false)

    init(isLoggedIn: Bool = false) {
        self.isLoggedIn = isLoggedIn
        subject.send(isLoggedIn)
    }

    var loginState: AnyPublisher<Bool, Never> {
        subject.eraseToAnyPublisher()
    }

    func completeLogin() {
        isLoggedIn = true
        subject.send(true)
    }

    func logout() {
        isLoggedIn = false
        subject.send(false)
    }
}

// MARK: - 视图状态构造

func communityPostState(_ postId: String,
                        commentCount: Int? = 3,
                        groupId: String? = nil,
                        followed: Bool? = nil) -> ExplorePostItemViewState {
    ExplorePostItemViewState(id: postId,
                             postId: postId,
                             userId: "u-1",
                             authorName: "作者",
                             authorAvatarURL: nil,
                             content: "帖子正文",
                             cover: nil,
                             images: [],
                             imageCount: 0,
                             imageLayout: nil,
                             topics: ["话题"],
                             groupId: groupId,
                             viewCount: 10,
                             likeCount: 2,
                             commentCount: commentCount,
                             createdAt: Date(timeIntervalSince1970: 1_700_000_000),
                             target: .post(postId: postId),
                             followed: followed)
}

func communityCommentState(_ commentId: String,
                           rootId: String? = "0",
                           replyCount: Int = 0,
                           authorName: String? = "评论者") -> CommunityCommentViewState {
    CommunityCommentViewState(id: commentId,
                              postId: "post-1",
                              userId: "u-\(commentId)",
                              authorName: authorName,
                              authorAvatarURL: nil,
                              content: "评论内容",
                              rootId: rootId,
                              parentId: rootId,
                              replyToUserId: nil,
                              likeCount: 0,
                              replyCount: replyCount,
                              status: "VISIBLE",
                              createdAt: Date(timeIntervalSince1970: 1_700_000_100))
}

func communityDetailState(_ postId: String,
                          comments: [CommunityCommentViewState] = [],
                          commentTotal: Int = 0,
                          commentCount: Int = 3) -> CommunityPostDetailViewState {
    CommunityPostDetailViewState(post: communityPostState(postId, commentCount: commentCount),
                                 comments: comments,
                                 commentTotal: commentTotal,
                                 commentPage: 0,
                                 commentSize: 20)
}

func communityReplyPage(_ rootId: String,
                        items: [CommunityCommentViewState],
                        total: Int,
                        page: Int,
                        size: Int,
                        hasMore: Bool) -> CommunityReplyPageViewState {
    CommunityReplyPageViewState(rootId: rootId,
                                items: items,
                                total: total,
                                page: page,
                                size: size,
                                hasMore: hasMore)
}

func communityGroupState(_ groupId: String) -> CommunityGroupViewState {
    CommunityGroupViewState(groupId: groupId,
                            name: "车友群",
                            groupType: "CAR_FRIEND",
                            vehicleSeriesName: "XREHC",
                            description: "群里聊聊车",
                            avatarURL: nil,
                            memberCount: 12,
                            joinMode: "FREE",
                            relation: nil)
}

func communityGroupPostsState(_ groupId: String,
                              items: [ExplorePostItemViewState],
                              total: Int,
                              page: Int,
                              size: Int,
                              hasMore: Bool) -> CommunityGroupPostsViewState {
    CommunityGroupPostsViewState(groupId: groupId,
                                 items: items,
                                 total: total,
                                 page: page,
                                 size: size,
                                 hasMore: hasMore)
}

// MARK: - 话题帖子列表夹具（CR-041）

func communityPostWithTopicRefs(_ postId: String,
                                topics: [String],
                                topicRefs: [[String: Any]]) -> [String: Any] {
    var payload = communityPostDTO(postId, topics: topics)
    payload["topicRefs"] = topicRefs
    return payload
}

func communityTopicPostsState(_ topicId: String = "t-1",
                              items: [ExplorePostItemViewState],
                              total: Int,
                              page: Int,
                              size: Int,
                              hasMore: Bool) -> CommunityTopicPostsViewState {
    CommunityTopicPostsViewState(topicId: topicId,
                                 items: items,
                                 total: total,
                                 page: page,
                                 size: size,
                                 hasMore: hasMore)
}

// MARK: - 用户帖子分页夹具（CR-033）

func communityUserPostsState(_ userId: String = "u-1",
                             items: [ExplorePostItemViewState],
                             total: Int,
                             page: Int,
                             size: Int,
                             hasMore: Bool) -> CommunityUserPostsViewState {
    CommunityUserPostsViewState(userId: userId,
                                items: items,
                                total: total,
                                page: page,
                                size: size,
                                hasMore: hasMore)
}

// MARK: - 发帖 / 图片上传夹具（CR-032）

func communityImageUploadTask(objectId: String = "obj-1",
                              uploadURL: String = "https://cos.example.com/upload/obj-1?sig=abc",
                              httpMethod: String = "PUT",
                              contentType: String = "image/jpeg",
                              expiresAt: Date? = Date().addingTimeInterval(600)) -> CommunityImageUploadTaskViewState {
    return CommunityImageUploadTaskViewState(objectId: objectId,
                                             objectKey: "comm/images/obj-1.jpg",
                                             uploadURL: URL(string: uploadURL)!,
                                             httpMethod: httpMethod,
                                             contentType: contentType,
                                             expiresAt: expiresAt)
}

func communityImageUploadResult(objectId: String = "obj-1",
                                accessURL: String = "https://cdn.example.com/comm/images/obj-1.jpg") -> CommunityImageUploadResultViewState {
    return CommunityImageUploadResultViewState(objectId: objectId,
                                              objectKey: "comm/images/obj-1.jpg",
                                              accessURL: URL(string: accessURL)!,
                                              contentType: "image/jpeg",
                                              size: 12_345,
                                              status: "READY")
}

func communityComposeImage(id: String,
                           state: CommunityComposeImageState,
                           data: Data = Data([0x01])) -> CommunityComposeImageViewState {
    return CommunityComposeImageViewState(id: id,
                                          data: data,
                                          filename: "\(id).jpg",
                                          contentType: "image/jpeg",
                                          state: state)
}

/// 本地图片字节（真实可解码 PNG，供选图 / 上传链路用例使用）
func communityImageData(size: Int = 8) -> Data {
    let renderer = UIGraphicsImageRenderer(size: CGSize(width: size, height: size))
    let image = renderer.image { context in
        UIColor.systemTeal.setFill()
        context.fill(CGRect(x: 0, y: 0, width: size, height: size))
    }
    return image.pngData() ?? Data([0x89, 0x50, 0x4E, 0x47, 0x0D, 0x0A, 0x1A, 0x0A])
}


// MARK: - 话题夹具（CR-040）

func communityTopicViewState(_ topicId: String,
                             name: String,
                             postCount: Int? = 3,
                             top: Bool = false,
                             description: String? = nil) -> CommunityTopicViewState {
    return CommunityTopicViewState(id: topicId,
                                   topicId: topicId,
                                   name: name,
                                   description: description,
                                   iconURL: nil,
                                   postCount: postCount,
                                   top: top,
                                   status: "NORMAL",
                                   createdAt: Date(timeIntervalSince1970: 1_766_000_000))
}

func communityTopicPage(_ items: [CommunityTopicViewState],
                        total: Int? = nil,
                        page: Int = 0,
                        size: Int = 20,
                        hasMore: Bool? = nil) -> CommunityTopicPageViewState {
    let resolvedTotal = total ?? items.count
    let resolvedHasMore = hasMore ?? ((page + 1) * size < resolvedTotal)
    return CommunityTopicPageViewState(items: items,
                                       total: resolvedTotal,
                                       page: page,
                                       size: size,
                                       hasMore: resolvedHasMore)
}

func communityTopicJSON(_ topicId: String,
                        name: String,
                        postCount: Any? = 3,
                        top: Any? = false,
                        description: String? = nil,
                        icon: String? = nil,
                        status: String? = "NORMAL",
                        createdAt: Any? = "2026-12-23T06:25:40.506Z") -> [String: Any] {
    var payload: [String: Any] = ["topicId": topicId, "name": name]
    if let postCount = postCount { payload["postCount"] = postCount }
    if let top = top { payload["top"] = top }
    if let description = description { payload["description"] = description }
    if let icon = icon { payload["icon"] = icon }
    if let status = status { payload["status"] = status }
    if let createdAt = createdAt { payload["createdAt"] = createdAt }
    return payload
}

func communityTopicPageJSON(_ items: [Any],
                            total: Int,
                            page: Int,
                            size: Int) -> [String: Any] {
    return ["items": items, "total": total, "page": page, "size": size]
}
