//
//  CommTestSupport.swift
//  iovTests
//
//  Created by CR IOS-APP-DSN-CR-023 on 2026/12/06.
//

import Foundation
import XCTest
@testable import iov

// MARK: - 响应包络 / JSON

/// mkt-comm 包络（成功 `code=000000`；失败可携带业务码）
func commEnvelope(data: Any? = nil, code: String = "000000", message: String? = nil) -> Data {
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

/// 个人主页统计夹具（任意字段可传字符串 / 数字，用于容错用例）
func commProfileJSON(userId: String = "user-1",
                     postCount: Any = 3,
                     followerCount: Any = 4,
                     followeeCount: Any = 5,
                     favoriteCount: Any = 6,
                     profileVisibility: Any? = "PUBLIC",
                     favoriteVisibility: Any? = "PUBLIC",
                     isSelf: Any = true,
                     followed: Any = false) -> [String: Any] {
    var payload: [String: Any] = [
        "userId": userId,
        "postCount": postCount,
        "followerCount": followerCount,
        "followeeCount": followeeCount,
        "favoriteCount": favoriteCount,
        "self": isSelf,
        "followed": followed
    ]
    if let profileVisibility = profileVisibility { payload["profileVisibility"] = profileVisibility }
    if let favoriteVisibility = favoriteVisibility { payload["favoriteVisibility"] = favoriteVisibility }
    return payload
}

func makeCommProfile(userId: String = "user-1",
                     postCount: Int64 = 3,
                     followerCount: Int64 = 4,
                     followeeCount: Int64 = 5,
                     favoriteCount: Int64 = 6,
                     isSelf: Bool = true,
                     followed: Bool = false) -> CommProfile {
    return CommProfile(userId: userId,
                       postCount: postCount,
                       followerCount: followerCount,
                       followeeCount: followeeCount,
                       favoriteCount: favoriteCount,
                       profileVisibility: "PUBLIC",
                       favoriteVisibility: "PUBLIC",
                       isSelf: isSelf,
                       followed: followed)
}

func decodeCommProfile(_ payload: [String: Any]) throws -> CommProfile {
    let data = try JSONSerialization.data(withJSONObject: payload)
    return try JSONDecoder().decode(CommProfile.self, from: data)
}

// MARK: - 服务替身（仅 Loader / Intent 单测；生产链路无 mock 实现）

final class CommProfileStubService: CommunityProfileServiceProtocol {

    private(set) var requestedUserIds: [String] = []

    /// nil 表示「不立即完成」，由 `finish(_:)` 驱动（单飞用例）
    var handler: ((String) -> Result<CommProfile, CommProfileError>)?

    private var pending: ((Result<CommProfile, CommProfileError>) -> Void)?

    var hasPendingRequest: Bool { pending != nil }

    init(handler: ((String) -> Result<CommProfile, CommProfileError>)? = { _ in .success(makeCommProfile()) }) {
        self.handler = handler
    }

    func profile(userId: String, completion: @escaping (Result<CommProfile, CommProfileError>) -> Void) {
        requestedUserIds.append(userId)
        if let handler = handler {
            completion(handler(userId))
        } else {
            pending = completion
        }
    }

    func finish(_ result: Result<CommProfile, CommProfileError>) {
        let callback = pending
        pending = nil
        callback?(result)
    }
}

// MARK: - Loader 组装

func makeCommLoader(service: CommProfileStubService,
                    userId: String? = "user-1",
                    applied: @escaping (CommunityProfileStats) -> Void = { _ in }) -> CommunityProfileLoader {
    return CommunityProfileLoader(service: service,
                                  userIdProvider: { userId },
                                  apply: { stats in
                                      applied(stats)
                                      return true
                                  },
                                  log: { _ in })
}
