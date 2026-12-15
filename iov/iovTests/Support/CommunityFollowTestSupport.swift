//
//  CommunityFollowTestSupport.swift
//  iovTests
//
//  Created by CR IOS-APP-DSN-CR-034 on 2026/12/12.
//

import Foundation
import XCTest
@testable import iov

// MARK: - JSON 夹具

/// 关注 / 取关响应（`{followed, followerCount}`）
func commFollowJSON(followed: Any = true, followerCount: Any = 9) -> [String: Any] {
    return ["followed": followed, "followerCount": followerCount]
}

/// 用户引用条目（粉丝 / 关注列表）
func commUserRefJSON(userId: String = "u-1",
                     nickname: Any? = "昵称",
                     avatarUrl: Any? = "https://cdn.example.com/a.png",
                     followed: Any = false) -> [String: Any] {
    var payload: [String: Any] = ["userId": userId, "followed": followed]
    if let nickname = nickname { payload["nickname"] = nickname }
    if let avatarUrl = avatarUrl { payload["avatarUrl"] = avatarUrl }
    return payload
}

/// 分页包络体（`CommPageView`）
func commUserRefPageJSON(items: [Any],
                         total: Any = 1,
                         page: Any = 0,
                         size: Any = 20) -> [String: Any] {
    return ["items": items, "total": total, "page": page, "size": size]
}

// MARK: - 视图状态构造

func commUserProfileState(userId: String = "u-1",
                          nickname: String? = "昵称",
                          followerCount: Int = 4,
                          followeeCount: Int = 5,
                          postCount: Int = 6,
                          followed: Bool = false,
                          isSelf: Bool = false,
                          profileVisible: Bool = true) -> CommunityUserProfileViewState {
    return CommunityUserProfileViewState(userId: userId,
                                         nickname: nickname,
                                         avatarURL: URL(string: "https://cdn.example.com/a.png"),
                                         followerCount: followerCount,
                                         followeeCount: followeeCount,
                                         postCount: postCount,
                                         followed: followed,
                                         isSelf: isSelf,
                                         profileVisible: profileVisible)
}

func commUserRefState(_ userId: String = "u-1",
                      nickname: String? = "昵称",
                      followed: Bool = false) -> CommunityUserRefViewState {
    return CommunityUserRefViewState(userId: userId,
                                     nickname: nickname,
                                     avatarURL: URL(string: "https://cdn.example.com/a.png"),
                                     followed: followed)
}

func commFollowPageState(userId: String = "u-1",
                         items: [CommunityUserRefViewState],
                         total: Int = 1,
                         page: Int = 0,
                         size: Int = 20,
                         hasMore: Bool = false) -> CommunityFollowPageViewState {
    return CommunityFollowPageViewState(userId: userId,
                                        items: items,
                                        total: total,
                                        page: page,
                                        size: size,
                                        hasMore: hasMore)
}

/// 用户帖子分页（他人主页帖子列表）
func commUserPostsState(userId: String = "u-1",
                        postIds: [String],
                        total: Int = 1,
                        page: Int = 0,
                        size: Int = 20,
                        hasMore: Bool = false) -> CommunityUserPostsViewState {
    return CommunityUserPostsViewState(userId: userId,
                                       items: postIds.map { communityPostState($0) },
                                       total: total,
                                       page: page,
                                       size: size,
                                       hasMore: hasMore)
}
