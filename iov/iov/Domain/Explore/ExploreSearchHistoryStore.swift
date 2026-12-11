//
//  ExploreSearchHistoryStore.swift
//  iov
//
//  Created by CR IOS-APP-DSN-CR-031 on 2026/12/11.
//

import Foundation

/// 本地搜索历史（CR-031）：`UserDefaults` 单键存储。
///
/// 纪律：
/// - 最多 `maxCount` 条，最近搜索在前；
/// - trim 后为空的关键词不入库；
/// - 去重按大小写不敏感比较（保留最近一次输入的原文）；
/// - 不按账号隔离（匿名也可搜索），不落任何服务端数据。
final class ExploreSearchHistoryStore {

    static let defaultStorageKey = "explore_search_history"
    /// 最多保留 10 条
    static let maxCount = 10

    private let defaults: UserDefaults
    private let storageKey: String

    init(defaults: UserDefaults = .standard,
         storageKey: String = ExploreSearchHistoryStore.defaultStorageKey) {
        self.defaults = defaults
        self.storageKey = storageKey
    }

    // MARK: - 读

    func load() -> [String] {
        // 容错旧值（含非字符串 / 空白 / 重复）不抛错，归一后返回
        let raw = (defaults.array(forKey: storageKey) ?? []).compactMap { $0 as? String }
        return normalize(raw)
    }

    // MARK: - 写

    /// 记录一次搜索：置顶 + 去重 + 截断到上限，返回最新列表
    @discardableResult
    func record(_ keyword: String) -> [String] {
        guard let value = Self.normalized(keyword) else { return load() }
        var history = load()
        history.removeAll { $0.compare(value, options: .caseInsensitive) == .orderedSame }
        history.insert(value, at: 0)
        if history.count > Self.maxCount {
            history = Array(history.prefix(Self.maxCount))
        }
        defaults.set(history, forKey: storageKey)
        return history
    }

    /// 清空历史
    @discardableResult
    func clear() -> [String] {
        defaults.removeObject(forKey: storageKey)
        return []
    }

    // MARK: - 归一

    /// 空白 / 超长（> 64）的关键词不入库
    static func normalized(_ keyword: String) -> String? {
        let trimmed = keyword.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty, trimmed.count <= RealExploreService.searchKeywordMaxLength else {
            return nil
        }
        return trimmed
    }

    private func normalize(_ values: [String]) -> [String] {
        var seen = Set<String>()
        var result: [String] = []
        for value in values {
            guard let normalized = Self.normalized(value) else { continue }
            let key = normalized.lowercased()
            guard !seen.contains(key) else { continue }
            seen.insert(key)
            result.append(normalized)
            if result.count == Self.maxCount { break }
        }
        return result
    }
}
