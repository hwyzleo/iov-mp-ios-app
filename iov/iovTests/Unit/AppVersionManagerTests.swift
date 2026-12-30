//
//  AppVersionManagerTests.swift
//  iovTests
//
//  Created by CR IOS-APP-DSN-CR-049 on 2026/12/30.
//

import XCTest
@testable import iov

@MainActor
final class AppVersionManagerTests: XCTestCase {

    private let fixedNow = Date(timeIntervalSince1970: 1_800_000_000)

    private func makeManager(service: AppVersionServiceProtocol,
                             defaults: UserDefaults,
                             context: @escaping () -> AppVersionContext? = { makeAppVersionContext() },
                             now: @escaping () -> Date = Date.init) -> AppVersionManager {
        let cache = AppVersionCacheStore(userDefaults: defaults, now: now)
        return AppVersionManager(service: service, cache: cache, contextProvider: context, now: now)
    }

    func testColdStartOnlyRunsOnceAndNoneClearsCache() async {
        let (defaults, suite) = makeIsolatedUserDefaults()
        defer { defaults.removePersistentDomain(forName: suite) }
        let context = makeAppVersionContext()
        let cache = AppVersionCacheStore(userDefaults: defaults, now: { self.fixedNow })
        cache.save(policy: ForceUpdatePolicy(context: context, info: makeAppVersionInfo(), fetchedAt: fixedNow))

        let service = StubAppVersionService(result: .success(makeAppVersionNoneResult()))
        let manager = makeManager(service: service, defaults: defaults, now: { self.fixedNow })

        let task = manager.checkOnColdStartIfNeeded()
        XCTAssertNotNil(task)
        await task?.value
        XCTAssertEqual(service.receivedContexts, [context])
        XCTAssertNil(cache.load(), "成功 NONE 必须清除强制缓存")
        XCTAssertNil(manager.forceUpdate)
        XCTAssertNil(manager.optionalUpdate)
        XCTAssertNil(manager.manualResult)
        XCTAssertNil(manager.transientNotice)
        XCTAssertFalse(manager.isChecking)

        let second = manager.checkOnColdStartIfNeeded()
        XCTAssertNil(second, "同一进程仅冷启动自动检查一次")
        await Task.yield()
        XCTAssertEqual(service.receivedContexts.count, 1)
    }

    func testColdStartOptionalShowsOnceAndIsNotPersistedAcrossProcesses() async {
        let (defaults, suite) = makeIsolatedUserDefaults()
        defer { defaults.removePersistentDomain(forName: suite) }
        let context = makeAppVersionContext()
        let cache = AppVersionCacheStore(userDefaults: defaults, now: { self.fixedNow })
        cache.save(policy: ForceUpdatePolicy(context: context, info: makeAppVersionInfo(), fetchedAt: fixedNow))

        let service = StubAppVersionService(result: .success(makeAppVersionOptionalResult()))
        let manager = makeManager(service: service, defaults: defaults, now: { self.fixedNow })
        await manager.checkOnColdStartIfNeeded()?.value
        XCTAssertEqual(manager.optionalUpdate?.info.versionName, "1.2.3")
        XCTAssertNil(manager.forceUpdate)
        XCTAssertNil(cache.load(), "成功 OPTIONAL 必须清除强制缓存")
        XCTAssertNil(manager.manualResult)

        manager.dismissOptionalUpdate()
        XCTAssertNil(manager.optionalUpdate)
        XCTAssertNil(defaults.data(forKey: AppVersionCacheStore.storageKey), "不得持久化忽略标记")
        XCTAssertNil(manager.checkOnColdStartIfNeeded())

        // 下次冷启动（新进程/新 Manager）：仍可再次提示
        let nextProcessService = StubAppVersionService(result: .success(makeAppVersionOptionalResult()))
        let nextProcessManager = makeManager(service: nextProcessService, defaults: defaults, now: { self.fixedNow })
        await nextProcessManager.checkOnColdStartIfNeeded()?.value
        XCTAssertEqual(nextProcessManager.optionalUpdate?.info.versionName, "1.2.3")
    }

    func testColdStartOptionalSuppressedWithinSameProcessAfterAutoPrompt() async {
        let (defaults, suite) = makeIsolatedUserDefaults()
        defer { defaults.removePersistentDomain(forName: suite) }
        let service = StubAppVersionService(results: [
            .success(makeAppVersionOptionalResult(versionName: "1.2.3")),
            .success(makeAppVersionOptionalResult(versionName: "1.2.4"))
        ])
        let manager = makeManager(service: service, defaults: defaults, now: { self.fixedNow })
        await manager.checkOnColdStartIfNeeded()?.value
        XCTAssertEqual(manager.optionalUpdate?.info.versionName, "1.2.3")
        manager.dismissOptionalUpdate()
        // 自动提示不会再次触发（startupCheckDone guard）
        XCTAssertNil(manager.checkOnColdStartIfNeeded())
        XCTAssertNil(manager.optionalUpdate)
        XCTAssertEqual(service.receivedContexts.count, 1)
    }

    func testManualOptionalShowsEvenAfterColdStartAutoPrompt() async {
        let (defaults, suite) = makeIsolatedUserDefaults()
        defer { defaults.removePersistentDomain(forName: suite) }
        let service = StubAppVersionService(results: [
            .success(makeAppVersionOptionalResult(versionName: "1.2.0")),
            .success(makeAppVersionOptionalResult(versionName: "1.2.1"))
        ])
        let manager = makeManager(service: service, defaults: defaults, now: { self.fixedNow })
        await manager.checkOnColdStartIfNeeded()?.value
        XCTAssertEqual(manager.optionalUpdate?.info.versionName, "1.2.0")
        manager.dismissOptionalUpdate()

        await manager.checkManually()?.value
        XCTAssertEqual(manager.optionalUpdate?.info.versionName, "1.2.1")
        XCTAssertNil(manager.manualResult)
        XCTAssertEqual(service.receivedContexts.count, 2)
    }

    func testColdStartForceWritesCacheWithTTLAndPresentsForce() async {
        let (defaults, suite) = makeIsolatedUserDefaults()
        defer { defaults.removePersistentDomain(forName: suite) }
        let service = StubAppVersionService(result: .success(makeAppVersionForceResult()))
        let manager = makeManager(service: service, defaults: defaults, now: { self.fixedNow })
        await manager.checkOnColdStartIfNeeded()?.value

        XCTAssertEqual(manager.forceUpdate?.fromCache, false)
        XCTAssertEqual(manager.forceUpdate?.info.versionName, "1.2.3")
        XCTAssertNil(manager.optionalUpdate)
        let cache = AppVersionCacheStore(userDefaults: defaults, now: { self.fixedNow })
        let policy = cache.load()
        XCTAssertEqual(policy?.fetchedAt, fixedNow)
        XCTAssertEqual(policy?.expiresAt, fixedNow.addingTimeInterval(24 * 60 * 60))
        XCTAssertEqual(policy?.platform, "IOS")
        XCTAssertEqual(policy?.channel, "APP_STORE")
        XCTAssertEqual(policy?.currentVersion, "0.0.4")
        XCTAssertNotNil(cache.validForcePolicy(for: makeAppVersionContext(), now: fixedNow.addingTimeInterval(86399)))
        XCTAssertNil(cache.validForcePolicy(for: makeAppVersionContext(), now: fixedNow.addingTimeInterval(86400)))
    }

    func testFailureWithValidCachePresentsForceFromCacheWithoutModifyingCache() async {
        let (defaults, suite) = makeIsolatedUserDefaults()
        defer { defaults.removePersistentDomain(forName: suite) }
        let context = makeAppVersionContext()
        let cache = AppVersionCacheStore(userDefaults: defaults, now: { self.fixedNow })
        let cached = ForceUpdatePolicy(context: context, info: makeAppVersionInfo(versionId: "cached-v"), fetchedAt: fixedNow)
        cache.save(policy: cached)

        let service = StubAppVersionService(result: .failure(.network))
        let manager = makeManager(service: service, defaults: defaults, now: { self.fixedNow.addingTimeInterval(3600) })
        await manager.checkOnColdStartIfNeeded()?.value

        XCTAssertEqual(manager.forceUpdate?.fromCache, true)
        XCTAssertEqual(manager.forceUpdate?.info.versionId, "cached-v")
        XCTAssertEqual(cache.load(), cached, "失败不得修改缓存")
        XCTAssertNil(manager.transientNotice)
        XCTAssertNil(manager.optionalUpdate)
    }

    func testFailureWithoutValidCacheDoesNotBlockColdStartAndShowsNotice() async {
        let (defaults, suite) = makeIsolatedUserDefaults()
        defer { defaults.removePersistentDomain(forName: suite) }
        let cache = AppVersionCacheStore(userDefaults: defaults, now: { self.fixedNow })
        let expired = ForceUpdatePolicy(platform: "IOS",
                                        channel: "APP_STORE",
                                        currentVersion: "0.0.4",
                                        info: makeAppVersionInfo(),
                                        fetchedAt: fixedNow.addingTimeInterval(-90000),
                                        expiresAt: fixedNow.addingTimeInterval(-1))
        cache.save(policy: expired)

        let service = StubAppVersionService(result: .failure(.service(httpStatus: 503, code: "105035")))
        let manager = makeManager(service: service, defaults: defaults, now: { self.fixedNow })
        await manager.checkOnColdStartIfNeeded()?.value

        XCTAssertNil(manager.forceUpdate)
        XCTAssertNil(manager.optionalUpdate)
        XCTAssertNil(manager.manualResult)
        XCTAssertEqual(manager.transientNotice, "app_version_startup_check_failed_notice")
        XCTAssertEqual(cache.load(), expired, "失败不清缓存")
    }

    func testManualFailureWithoutCacheShowsFailureAndKeepsCacheEmpty() async {
        let (defaults, suite) = makeIsolatedUserDefaults()
        defer { defaults.removePersistentDomain(forName: suite) }
        let service = StubAppVersionService(result: .failure(.service(httpStatus: 500, code: "105035")))
        let manager = makeManager(service: service, defaults: defaults, now: { self.fixedNow })
        await manager.checkManually()?.value

        XCTAssertEqual(manager.manualResult, .failure(.service(httpStatus: 500, code: "105035")))
        XCTAssertNil(manager.forceUpdate)
        XCTAssertNil(manager.optionalUpdate)
        XCTAssertNil(manager.transientNotice)
        let cache = AppVersionCacheStore(userDefaults: defaults, now: { self.fixedNow })
        XCTAssertNil(cache.load())
    }

    func testManualFailureWithValidCacheShowsForceNotFailure() async {
        let (defaults, suite) = makeIsolatedUserDefaults()
        defer { defaults.removePersistentDomain(forName: suite) }
        let context = makeAppVersionContext()
        let cache = AppVersionCacheStore(userDefaults: defaults, now: { self.fixedNow })
        cache.save(policy: ForceUpdatePolicy(context: context, info: makeAppVersionInfo(versionId: "cached-v"), fetchedAt: fixedNow))

        let service = StubAppVersionService(result: .failure(.network))
        let manager = makeManager(service: service, defaults: defaults, now: { self.fixedNow })
        await manager.checkManually()?.value

        XCTAssertEqual(manager.forceUpdate?.fromCache, true)
        XCTAssertEqual(manager.forceUpdate?.info.versionId, "cached-v")
        XCTAssertNil(manager.manualResult)
    }

    func testManualNoneAndOptionalClearCacheAndPresentExpectedState() async {
        let (defaults, suite) = makeIsolatedUserDefaults()
        defer { defaults.removePersistentDomain(forName: suite) }
        let context = makeAppVersionContext()
        let cache = AppVersionCacheStore(userDefaults: defaults, now: { self.fixedNow })
        cache.save(policy: ForceUpdatePolicy(context: context, info: makeAppVersionInfo(), fetchedAt: fixedNow))

        let noneService = StubAppVersionService(result: .success(makeAppVersionNoneResult()))
        let noneManager = makeManager(service: noneService, defaults: defaults, now: { self.fixedNow })
        await noneManager.checkManually()?.value
        XCTAssertEqual(noneManager.manualResult, .upToDate)
        XCTAssertNil(cache.load())
        XCTAssertNil(noneManager.forceUpdate)

        cache.save(policy: ForceUpdatePolicy(context: context, info: makeAppVersionInfo(), fetchedAt: fixedNow))
        let optionalService = StubAppVersionService(result: .success(makeAppVersionOptionalResult()))
        let optionalManager = makeManager(service: optionalService, defaults: defaults, now: { self.fixedNow })
        await optionalManager.checkManually()?.value
        XCTAssertNil(optionalManager.manualResult)
        XCTAssertEqual(optionalManager.optionalUpdate?.info.versionName, "1.2.3")
        XCTAssertNil(cache.load())
    }

    func testManualForceSavesCacheAndClearsManualResult() async {
        let (defaults, suite) = makeIsolatedUserDefaults()
        defer { defaults.removePersistentDomain(forName: suite) }
        let service = StubAppVersionService(result: .success(makeAppVersionForceResult()))
        let manager = makeManager(service: service, defaults: defaults, now: { self.fixedNow })
        await manager.checkManually()?.value
        XCTAssertEqual(manager.forceUpdate?.fromCache, false)
        XCTAssertNil(manager.manualResult)
        let cache = AppVersionCacheStore(userDefaults: defaults, now: { self.fixedNow })
        XCTAssertEqual(cache.load()?.expiresAt, fixedNow.addingTimeInterval(24 * 60 * 60))
    }

    func testInvalidLocalVersionCausesZeroRequestsForColdStartAndManual() async {
        let (defaults, suite) = makeIsolatedUserDefaults()
        defer { defaults.removePersistentDomain(forName: suite) }
        let service = StubAppVersionService(result: .success(makeAppVersionNoneResult()))
        let manager = makeManager(service: service, defaults: defaults, context: { nil }, now: { self.fixedNow })

        await manager.checkOnColdStartIfNeeded()?.value
        XCTAssertEqual(service.receivedContexts.count, 0)
        XCTAssertNil(manager.forceUpdate)
        XCTAssertNil(manager.optionalUpdate)
        XCTAssertEqual(manager.transientNotice, "app_version_startup_check_failed_notice")

        let manualService = StubAppVersionService(result: .success(makeAppVersionNoneResult()))
        let manualManager = makeManager(service: manualService,
                                        defaults: defaults,
                                        context: { makeAppVersionContext(currentVersion: "bad") },
                                        now: { self.fixedNow })
        await manualManager.checkManually()?.value
        XCTAssertEqual(manualService.receivedContexts.count, 0)
        XCTAssertEqual(manualManager.manualResult, .failure(.invalidLocalVersion))
        XCTAssertNil(manualManager.transientNotice)
    }

    func testIsCheckingGuardsDuplicateManualChecks() async {
        let (defaults, suite) = makeIsolatedUserDefaults()
        defer { defaults.removePersistentDomain(forName: suite) }
        let service = HoldingAppVersionService()
        let manager = makeManager(service: service, defaults: defaults, now: { self.fixedNow })

        let first = manager.checkManually()
        XCTAssertNotNil(first)
        XCTAssertTrue(manager.isChecking)
        let second = manager.checkManually()
        XCTAssertNil(second, "检查中重复点击必须被忽略")
        try? await Task.sleep(nanoseconds: 50_000_000)
        XCTAssertEqual(service.callCount, 1)

        service.resume(.success(makeAppVersionNoneResult()))
        await first?.value
        XCTAssertFalse(manager.isChecking)
        XCTAssertEqual(manager.manualResult, .upToDate)
    }

    func testLateResponseIsDiscardedWhenContextChanges() async {
        let (defaults, suite) = makeIsolatedUserDefaults()
        defer { defaults.removePersistentDomain(forName: suite) }
        var current: AppVersionContext? = makeAppVersionContext(currentVersion: "0.0.4")
        let service = HoldingAppVersionService()
        let manager = makeManager(service: service,
                                  defaults: defaults,
                                  context: { current },
                                  now: { self.fixedNow })

        let task = manager.checkManually()
        try? await Task.sleep(nanoseconds: 50_000_000)
        XCTAssertEqual(service.callCount, 1)
        current = makeAppVersionContext(currentVersion: "0.0.5")
        service.resume(.success(makeAppVersionForceResult()))
        await task?.value

        XCTAssertNil(manager.forceUpdate, "上下文变化后迟到响应必须丢弃")
        XCTAssertNil(manager.manualResult)
        let cache = AppVersionCacheStore(userDefaults: defaults, now: { self.fixedNow })
        XCTAssertNil(cache.load(), "迟到响应不得写入缓存")
        XCTAssertFalse(manager.isChecking)
    }
}
