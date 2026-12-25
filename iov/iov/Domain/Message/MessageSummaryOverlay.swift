//
//  MessageSummaryOverlay.swift
//  iov
//
//  Created by hwyz_leo on 2026/12/25.
//

import Foundation

/// 消息中心摘要 → 「我的」页未读数与最新消息标题。
///
/// 口径（与 UMR `/api/mobile/message/v1` 契约一致）：
/// - 未读数取 `GET /unread-count` 的 `total`（与 `categories` 求和一致，仅统计可见且 `read_time IS NULL` 的记录）；
/// - 未读为 0 时无需标题，直接跳过 `/page` 并清空旧标题（展示层也一律显示「暂无新消息」）；
/// - 未读为正时再取 `GET /page?pageSize=1` 的首条 `title`（`publish_time DESC, id DESC`，不传 `categoryCode`，
///   因此包含全部有效分类，空列表为空串）。
struct MessageSummary: Equatable {

    var unreadCount: Int
    var latestTitle: String

    init(unreadCount: Int, latestTitle: String) {
        self.unreadCount = unreadCount
        self.latestTitle = latestTitle
    }

    init(unread: MessageUnreadCount, latestPage: MessagePage) {
        self.init(unreadCount: Self.normalizeUnread(unread.total),
                  latestTitle: Self.latestTitle(from: latestPage))
    }

    /// `Int64` 未读总数 → `Int`（负值归 0，溢出钳到 `Int.max`）
    static func normalizeUnread(_ total: Int64) -> Int {
        if total <= 0 { return 0 }
        if total > Int64(Int.max) { return Int.max }
        return Int(total)
    }

    /// 最新消息标题：空列表为空串，标题去首尾空白
    static func latestTitle(from page: MessagePage) -> String {
        guard let first = page.items.first else { return "" }
        return first.title.trimmingCharacters(in: .whitespacesAndNewlines)
    }
}

/// 「我的」页消息摘要加载器（复用 IOS-APP-DSN-CR-022 消息中心能力）。
///
/// 职责边界：
/// - 只负责“取数 + 成功覆盖”，不参与视图渲染；
/// - 失败静默降级：不写库、不弹错、不阻塞页面，仅留日志，保留上一次成功值；
/// - 单飞 + 尾随合并：同一时刻最多一个在途请求；在途期间再次触发会合并为完成后再补拉一次，
///   避免已读/删除/返回页面的刷新请求被直接丢弃而留下旧摘要；
/// - 无登录用户或 userId 为空时零请求；
/// - 账号切换 / 登出后丢弃旧账号的迟到响应，避免串号覆盖。
final class MessageSummaryLoader {

    static let shared = MessageSummaryLoader()

    typealias Completion = (Result<MessageSummary, MessageError>) -> Void

    private let service: MessageServiceProtocol
    private let userIdProvider: () -> String?
    /// 覆盖入口（默认写 `UserManager` 未读数/最新标题并通知视图刷新）
    private let apply: (MessageSummary) -> Bool
    private let log: (String) -> Void

    private let lock = NSLock()
    private var isRefreshing = false
    private var pendingRefresh = false
    private var generation: UInt64 = 0

    init(service: MessageServiceProtocol = RealMessageService(),
         userIdProvider: @escaping () -> String? = { UserManager.getUser()?.userId },
         apply: @escaping (MessageSummary) -> Bool = {
             UserManager.applyMessageSummary(unreadMsgCount: $0.unreadCount,
                                             latestMsgTitle: $0.latestTitle)
         },
         log: @escaping (String) -> Void = { SafeLog.log($0) }) {
        self.service = service
        self.userIdProvider = userIdProvider
        self.apply = apply
        self.log = log
    }

    /// 拉取并覆盖消息摘要
    ///
    /// - Returns: 是否真正发起了请求（在途 / 无 userId 时为 `false`）
    @discardableResult
    func refresh(completion: Completion? = nil) -> Bool {
        lock.lock()
        if isRefreshing {
            // 在途期间的刷新请求合并为当前请求完成后再补拉一次
            pendingRefresh = true
            lock.unlock()
            return false
        }
        guard let rawUserId = normalizedUserId() else {
            lock.unlock()
            log("消息摘要刷新跳过：当前无登录用户")
            completion?(.failure(.unauthorized))
            return false
        }
        isRefreshing = true
        pendingRefresh = false
        generation &+= 1
        let requestGeneration = generation
        lock.unlock()

        start(userId: rawUserId, generation: requestGeneration, completion: completion)
        return true
    }

    // MARK: - 请求链路

    private func start(userId: String, generation: UInt64, completion: Completion?) {
        service.unreadCount { [weak self] unreadResult in
            guard let self = self else { return }
            switch unreadResult {
            case let .failure(error):
                self.finishFailure(error, completion: completion)
            case let .success(unread):
                let unreadCount = MessageSummary.normalizeUnread(unread.total)
                // 未读为 0 时展示层固定「暂无新消息」，无需再拉最新标题；
                // 直接以空标题覆盖可避免 0→>0 前残留旧标题，也少一次网络请求。
                guard unreadCount > 0 else {
                    self.finishSuccess(MessageSummary(unreadCount: 0, latestTitle: ""),
                                       requestedUserId: userId,
                                       generation: generation,
                                       completion: completion)
                    return
                }
                self.service.page(cursor: nil, pageSize: 1, categoryCode: nil) { [weak self] pageResult in
                    guard let self = self else { return }
                    switch pageResult {
                    case let .failure(error):
                        self.finishFailure(error, completion: completion)
                    case let .success(page):
                        let summary = MessageSummary(unread: unread, latestPage: page)
                        self.finishSuccess(summary,
                                           requestedUserId: userId,
                                           generation: generation,
                                           completion: completion)
                    }
                }
            }
        }
    }

    // MARK: - 完成处理

    private func finishSuccess(_ summary: MessageSummary,
                               requestedUserId: String,
                               generation: UInt64,
                               completion: Completion?) {
        let state = finishState(for: generation)

        guard state.generationMatches,
              normalizedUserId() == requestedUserId else {
            log("消息摘要丢弃：登录用户已切换或响应已过期")
            completion?(.failure(.unauthorized))
            schedulePendingRefreshIfNeeded(state.shouldRerun)
            return
        }
        _ = apply(summary)
        completion?(.success(summary))
        schedulePendingRefreshIfNeeded(state.shouldRerun)
    }

    private func finishFailure(_ error: MessageError, completion: Completion?) {
        let state = finishState(for: nil)

        log("消息摘要刷新失败（静默降级）：\(error)")
        completion?(.failure(error))
        schedulePendingRefreshIfNeeded(state.shouldRerun)
    }

    private func finishState(for generation: UInt64?) -> (generationMatches: Bool, shouldRerun: Bool) {
        lock.lock()
        let generationMatches = generation == nil || self.generation == generation
        isRefreshing = false
        let shouldRerun = pendingRefresh
        pendingRefresh = false
        lock.unlock()
        return (generationMatches, shouldRerun)
    }

    private func schedulePendingRefreshIfNeeded(_ shouldRerun: Bool) {
        guard shouldRerun else { return }
        DispatchQueue.main.async { [weak self] in
            _ = self?.refresh()
        }
    }

    private func normalizedUserId() -> String? {
        guard let rawUserId = userIdProvider()?
            .trimmingCharacters(in: .whitespacesAndNewlines), !rawUserId.isEmpty else {
            return nil
        }
        return rawUserId
    }
}
