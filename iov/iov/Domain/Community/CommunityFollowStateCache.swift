//
//  CommunityFollowStateCache.swift
//  iov
//
//  Created by CR IOS-APP-DSN-CR-034 on 2026/12/12.
//

import Foundation

/// 会话内作者关注态缓存（IOS-APP-DSN-CR-034）。
///
/// 背景：CMS 探索页社区流 / 搜索结果的帖子条目**不含个性化关注状态**，客户端对已登录用户按作者
/// 调用 `GET /user/{userId}/profile` 初始化卡片上的关注按钮状态——同一作者在本会话内只解析一次。
/// 缓存仅存内存（非敏感、不落盘），按 `viewerId` 隔离（切换账号即失效）；上游契约补齐 `followed`
/// 字段后可直接移除本兜底。
final class CommunityFollowStateCache {

    static let shared = CommunityFollowStateCache()

    private let lock = NSLock()
    private var viewerId: String?
    private var states: [String: Bool] = [:]

    init() {}

    /// 读取某作者在当前查看者下的关注态（`viewerId` 变化时自动清空旧账号缓存）
    func followed(userId: String, viewerId: String) -> Bool? {
        lock.lock()
        defer { lock.unlock() }
        resetIfViewerChanged(viewerId)
        return states[userId]
    }

    /// 记录服务端确认的关注态
    func store(userId: String, followed: Bool, viewerId: String) {
        lock.lock()
        defer { lock.unlock() }
        resetIfViewerChanged(viewerId)
        states[userId] = followed
    }

    func clear() {
        lock.lock()
        defer { lock.unlock() }
        viewerId = nil
        states = [:]
    }

    private func resetIfViewerChanged(_ current: String) {
        guard viewerId != current else { return }
        viewerId = current
        states = [:]
    }
}
