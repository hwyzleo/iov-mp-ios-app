//
//  CommBean.swift
//  iov
//
//  Created by CR IOS-APP-DSN-CR-023 on 2026/12/06.
//

import Foundation

/// 社区个人主页统计（mkt-comm `GET /api/mobile/comm/v1/user/{userId}/profile` 的 `data`，
/// IOS-APP-DSN-CR-023 §2 / MKT-COMM-DSN-CR-001 修订补充 3）。
///
/// 纪律：
/// - 字段与 `CommProfileView` 一一对应，不新增本地推导字段；
/// - 数值走 `TolerantNumber.int64` 容错（服务端可能返回数字或数字字符串），
///   契约保证四类计数恒返回；字段缺失按 `0` 解码，不本地猜测；
/// - `self` 是 Swift 关键字，本地命名为 `isSelf`，线上一律映射为 `self`。
struct CommProfile: Codable, Equatable {

    /// 用户标识（与登录态 userId 同源）
    var userId: String
    /// 发布数（→ `UserManager.postCount`）
    var postCount: Int64
    /// 粉丝数（→ `UserManager.followerCount`）
    var followerCount: Int64
    /// 关注数（→ `UserManager.followingCount`）
    var followeeCount: Int64
    /// 收藏数（→ `UserManager.collectionCount`）
    var favoriteCount: Int64
    /// 主页可见性（PUBLIC / FOLLOWER / PRIVATE），仅透传不参与统计
    var profileVisibility: String?
    /// 收藏可见性（PUBLIC / PRIVATE），仅透传不参与统计
    var favoriteVisibility: String?
    /// 是否为本人主页（本人访问时收藏数恒可见）
    var isSelf: Bool
    /// 当前登录账号是否已关注该用户
    var followed: Bool

    enum CodingKeys: String, CodingKey {
        case userId
        case postCount
        case followerCount
        case followeeCount
        case favoriteCount
        case profileVisibility
        case favoriteVisibility
        case isSelf = "self"
        case followed
    }

    init(userId: String = "",
         postCount: Int64 = 0,
         followerCount: Int64 = 0,
         followeeCount: Int64 = 0,
         favoriteCount: Int64 = 0,
         profileVisibility: String? = nil,
         favoriteVisibility: String? = nil,
         isSelf: Bool = false,
         followed: Bool = false) {
        self.userId = userId
        self.postCount = postCount
        self.followerCount = followerCount
        self.followeeCount = followeeCount
        self.favoriteCount = favoriteCount
        self.profileVisibility = profileVisibility
        self.favoriteVisibility = favoriteVisibility
        self.isSelf = isSelf
        self.followed = followed
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        userId = TolerantNumber.nonEmptyString(container, forKey: .userId) ?? ""
        postCount = TolerantNumber.int64(container, forKey: .postCount) ?? 0
        followerCount = TolerantNumber.int64(container, forKey: .followerCount) ?? 0
        followeeCount = TolerantNumber.int64(container, forKey: .followeeCount) ?? 0
        favoriteCount = TolerantNumber.int64(container, forKey: .favoriteCount) ?? 0
        profileVisibility = TolerantNumber.nonEmptyString(container, forKey: .profileVisibility)
        favoriteVisibility = TolerantNumber.nonEmptyString(container, forKey: .favoriteVisibility)
        isSelf = TolerantNumber.bool(container, forKey: .isSelf) ?? false
        followed = TolerantNumber.bool(container, forKey: .followed) ?? false
    }
}
