//
//  CommunityProfileOverlay.swift
//  iov
//
//  Created by CR IOS-APP-DSN-CR-023 on 2026/12/06.
//

import Foundation

/// 社区统计 → 本地资料四项（IOS-APP-DSN-CR-023 §5 唯一映射入口）。
///
/// 字段口径（与 MKT-COMM-DSN-CR-001 修订补充 3 一致）：
/// `followeeCount→followingCount`（关注）、`followerCount→followerCount`（粉丝）、
/// `postCount→postCount`（发布）、`favoriteCount→collectionCount`（收藏）。
/// 计数为负属服务端异常，按 0 归一（不把负数渲染到页面）。
struct CommunityProfileStats: Equatable {

    var followingCount: Int
    var followerCount: Int
    var postCount: Int
    var collectionCount: Int

    init(followingCount: Int, followerCount: Int, postCount: Int, collectionCount: Int) {
        self.followingCount = followingCount
        self.followerCount = followerCount
        self.postCount = postCount
        self.collectionCount = collectionCount
    }

    init(profile: CommProfile) {
        self.init(followingCount: Self.normalize(profile.followeeCount),
                  followerCount: Self.normalize(profile.followerCount),
                  postCount: Self.normalize(profile.postCount),
                  collectionCount: Self.normalize(profile.favoriteCount))
    }

    /// `Int64` → `Int`（负值归 0，溢出钳到 `Int.max`）
    static func normalize(_ value: Int64) -> Int {
        if value <= 0 { return 0 }
        if value > Int64(Int.max) { return Int.max }
        return Int(value)
    }
}

/// 「我的」页社区统计覆盖器（IOS-APP-DSN-CR-023 §5）。
///
/// 职责边界：
/// - 只负责“取数 + 成功覆盖”，不参与视图渲染；
/// - 失败静默降级：不写库、不弹错、不阻塞页面，仅留日志；
/// - 单飞：同一时刻最多一个在途请求（`viewOnAppear` 可能被重复触发）；
/// - 无登录用户或 userId 为空时零请求。
final class CommunityProfileLoader {

    typealias Completion = (Result<CommunityProfileStats, CommProfileError>) -> Void

    private let service: CommunityProfileServiceProtocol
    private let userIdProvider: () -> String?
    /// 覆盖入口（默认写 `UserManager` 四项统计并通知视图刷新）
    private let apply: (CommunityProfileStats) -> Bool
    private let log: (String) -> Void

    private let lock = NSLock()
    private var isRefreshing = false

    init(service: CommunityProfileServiceProtocol = RealCommunityProfileService(),
         userIdProvider: @escaping () -> String? = { UserManager.getUser()?.userId },
         apply: @escaping (CommunityProfileStats) -> Bool = { UserManager.applyCommunityStats($0) },
         log: @escaping (String) -> Void = { SafeLog.log($0) }) {
        self.service = service
        self.userIdProvider = userIdProvider
        self.apply = apply
        self.log = log
    }

    /// 拉取并覆盖社区统计
    ///
    /// - Returns: 是否真正发起了请求（在途 / 无 userId 时为 `false`）
    @discardableResult
    func refresh(completion: Completion? = nil) -> Bool {
        lock.lock()
        if isRefreshing {
            lock.unlock()
            return false
        }
        guard let rawUserId = userIdProvider()?
            .trimmingCharacters(in: .whitespacesAndNewlines), !rawUserId.isEmpty else {
            lock.unlock()
            log("社区统计刷新跳过：当前无登录用户")
            completion?(.failure(.invalidResponse))
            return false
        }
        isRefreshing = true
        lock.unlock()

        service.profile(userId: rawUserId) { [weak self] result in
            guard let self = self else { return }
            self.lock.lock()
            self.isRefreshing = false
            self.lock.unlock()

            switch result {
            case let .success(profile):
                let stats = CommunityProfileStats(profile: profile)
                // 只有成功才覆盖；失败保留登录四字段兜底值与上一次成功值
                _ = self.apply(stats)
                completion?(.success(stats))
            case let .failure(error):
                self.log("社区统计刷新失败（静默降级）：\(error)")
                completion?(.failure(error))
            }
        }
        return true
    }
}
