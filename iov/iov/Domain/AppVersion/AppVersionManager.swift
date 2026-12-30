//
//  AppVersionManager.swift
//  iov
//
//  Created by CR IOS-APP-DSN-CR-049 on 2026/12/30.
//
//  App 版本管理编排：冷启动单次自动检查、手动检查、单飞防重、强制缓存兜底与全局展示状态
//

import Foundation
import Combine

@MainActor
final class AppVersionManager: ObservableObject {

    static let shared = AppVersionManager()

    @Published var forceUpdate: ForceUpdatePresentation?
    @Published var optionalUpdate: OptionalUpdatePresentation?
    @Published var manualResult: ManualCheckResult?
    /// 非阻塞轻提示（值为本地化文案 key）
    @Published var transientNotice: String?
    @Published private(set) var isChecking: Bool = false

    private enum Trigger {
        case coldStart
        case manual
    }

    private let service: AppVersionServiceProtocol
    private let cache: AppVersionCacheStore
    private let contextProvider: () -> AppVersionContext?
    private let now: () -> Date

    private var startupCheckDone = false
    private var autoOptionalPrompted = false
    private var requestGeneration = 0

    init(service: AppVersionServiceProtocol = AppDependencies.shared.appVersionService,
         cache: AppVersionCacheStore = AppVersionCacheStore(),
         contextProvider: @escaping () -> AppVersionContext? = { AppVersionContext.current() },
         now: @escaping () -> Date = Date.init) {
        self.service = service
        self.cache = cache
        self.contextProvider = contextProvider
        self.now = now
    }

    // MARK: - 冷启动自动检查

    /// 进程内只自动检查一次；不阻塞首屏渲染（任务由调用方触发，UI 可忽略返回值）
    @discardableResult
    func checkOnColdStartIfNeeded() -> Task<Void, Never>? {
        guard !startupCheckDone else { return nil }
        startupCheckDone = true
        guard !isChecking else { return nil }
        isChecking = true
        return Task { @MainActor in
            await self.runCheck(trigger: .coldStart)
        }
    }

    // MARK: - 手动检查

    /// 设置页手动检查；检查中直接忽略重复点击（单飞）
    @discardableResult
    func checkManually() -> Task<Void, Never>? {
        guard !isChecking else { return nil }
        isChecking = true
        manualResult = nil
        return Task { @MainActor in
            await self.runCheck(trigger: .manual)
        }
    }

    // MARK: - 用户交互

    /// 关闭可选更新弹窗：不持久化忽略标记；同一次冷启动内自动提示不再触发
    func dismissOptionalUpdate() {
        optionalUpdate = nil
    }

    func clearManualResult() {
        manualResult = nil
    }

    func dismissTransientNotice() {
        transientNotice = nil
    }

    // MARK: - 核心检查流程

    private func runCheck(trigger: Trigger) async {
        defer { isChecking = false }

        requestGeneration += 1
        let generation = requestGeneration

        guard let context = contextProvider(), context.isValid else {
            applyFailure(.invalidLocalVersion, context: nil, trigger: trigger)
            return
        }

        let result = await service.check(context: context)

        // 代次/上下文校验：上下文变化时丢弃迟到响应
        guard generation == requestGeneration,
              let currentContext = contextProvider(),
              currentContext == context else {
            return
        }

        switch result {
        case let .success(checkResult):
            applySuccess(checkResult, context: currentContext, trigger: trigger)
        case let .failure(failure):
            applyFailure(failure, context: currentContext, trigger: trigger)
        }
    }

    private func applySuccess(_ result: AppVersionCheckResult,
                              context: AppVersionContext,
                              trigger: Trigger) {
        transientNotice = nil

        switch result.updateType {
        case .none:
            cache.clear()
            forceUpdate = nil
            if trigger == .manual {
                optionalUpdate = nil
                manualResult = .upToDate
            }

        case .optional:
            guard let info = result.latestVersion else {
                applyFailure(.invalidResponse, context: context, trigger: trigger, keepCache: true)
                return
            }
            cache.clear()
            forceUpdate = nil
            if trigger == .coldStart {
                guard !autoOptionalPrompted else { return }
                autoOptionalPrompted = true
                optionalUpdate = OptionalUpdatePresentation(info: info)
            } else {
                optionalUpdate = OptionalUpdatePresentation(info: info)
                manualResult = nil
            }

        case .force:
            guard let info = result.latestVersion else {
                applyFailure(.invalidResponse, context: context, trigger: trigger, keepCache: true)
                return
            }
            let fetchedAt = now()
            let policy = ForceUpdatePolicy(context: context, info: info, fetchedAt: fetchedAt)
            cache.save(policy: policy)
            optionalUpdate = nil
            manualResult = nil
            forceUpdate = ForceUpdatePresentation(policy: policy, fromCache: false)
        }
    }

    private func applyFailure(_ failure: AppVersionFailure,
                              context: AppVersionContext?,
                              trigger: Trigger,
                              keepCache: Bool = false) {
        if !keepCache, let context = context,
           let cached = cache.validForcePolicy(for: context, now: now()) {
            if trigger == .manual {
                manualResult = nil
            }
            forceUpdate = ForceUpdatePresentation(policy: cached, fromCache: true)
            return
        }
        if trigger == .coldStart {
            transientNotice = AppVersionPresenter.startupFailureNoticeKey
        } else {
            manualResult = .failure(failure)
        }
    }
}
