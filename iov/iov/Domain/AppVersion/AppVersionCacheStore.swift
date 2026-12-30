//
//  AppVersionCacheStore.swift
//  iov
//
//  Created by CR IOS-APP-DSN-CR-049 on 2026/12/30.
//
//  强制更新策略本地缓存：UserDefaults 单键 JSON（非敏感），TTL 24h 严格 < expiresAt
//

import Foundation

final class AppVersionCacheStore {

    static let storageKey = "app_version_force_policy_v1"

    private let userDefaults: UserDefaults
    private let now: () -> Date

    init(userDefaults: UserDefaults = .standard,
         now: @escaping () -> Date = Date.init) {
        self.userDefaults = userDefaults
        self.now = now
    }

    func save(policy: ForceUpdatePolicy) {
        guard let data = try? JSONEncoder().encode(policy) else { return }
        userDefaults.set(data, forKey: Self.storageKey)
    }

    func load() -> ForceUpdatePolicy? {
        guard let data = userDefaults.data(forKey: Self.storageKey) else { return nil }
        return try? JSONDecoder().decode(ForceUpdatePolicy.self, from: data)
    }

    func clear() {
        userDefaults.removeObject(forKey: Self.storageKey)
    }

    func validForcePolicy(for context: AppVersionContext) -> ForceUpdatePolicy? {
        validForcePolicy(for: context, now: now())
    }

    /// 有效强制缓存：上下文匹配且严格 `now < expiresAt`（恰好 24h 视为过期）
    func validForcePolicy(for context: AppVersionContext, now: Date) -> ForceUpdatePolicy? {
        guard let policy = load(), policy.isValid(for: context, now: now) else {
            return nil
        }
        return policy
    }
}
