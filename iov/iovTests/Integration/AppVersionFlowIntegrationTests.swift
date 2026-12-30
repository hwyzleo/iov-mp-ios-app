//
//  AppVersionFlowIntegrationTests.swift
//  iovTests
//
//  Created by CR IOS-APP-DSN-CR-049 on 2026/12/30.
//

import XCTest
import Alamofire
@testable import iov

@MainActor
final class AppVersionFlowIntegrationTests: XCTestCase {

    private let fixedNow = Date(timeIntervalSince1970: 1_800_000_000)

    override func setUp() {
        super.setUp()
        AuthEnvironment.shared.sessionRepository.clearSession()
        StubURLProtocol.reset()
    }

    override func tearDown() {
        AuthEnvironment.shared.sessionRepository.clearSession()
        StubURLProtocol.reset()
        super.tearDown()
    }

    private func makeManager(defaults: UserDefaults,
                             now: @escaping () -> Date,
                             context: @escaping () -> AppVersionContext? = { makeAppVersionContext() },
                             client: APIClientProtocol? = nil) -> AppVersionManager {
        let client = client ?? makeStubbedAPIClient()
        let api = AppVersionAPI(client: client)
        let service = RealAppVersionService(api: api)
        let cache = AppVersionCacheStore(userDefaults: defaults, now: now)
        return AppVersionManager(service: service, cache: cache, contextProvider: context, now: now)
    }

    func testColdStartForceWritesCacheAndNextProcessNetworkFailureUsesCachedForce() async {
        let (defaults, suite) = makeIsolatedUserDefaults()
        defer { defaults.removePersistentDomain(forName: suite) }

        StubURLProtocol.handler = { _ in
            .json(appVersionResponseData(appVersionCheckJSON(latestVersion: appVersionLatestJSON())))
        }
        let first = makeManager(defaults: defaults, now: { self.fixedNow })
        await first.checkOnColdStartIfNeeded()?.value
        XCTAssertEqual(first.forceUpdate?.fromCache, false)
        XCTAssertEqual(first.forceUpdate?.info.versionName, "1.2.3")
        XCTAssertEqual(StubURLProtocol.requests.count, 1)
        XCTAssertEqual(StubURLProtocol.requests.first?.url?.path, "/api/mobile/app/version/v1/check")
        XCTAssertNil(StubURLProtocol.requests.first?.value(forHTTPHeaderField: "Authorization"))

        // 下一进程（新 Manager），服务不可用但本地缓存仍在 24h 内
        StubURLProtocol.reset()
        StubURLProtocol.handler = { _ in
            StubURLProtocol.StubResponse(status: 503, body: appVersionResponseData(nil, code: "105035"))
        }
        let second = makeManager(defaults: defaults, now: { self.fixedNow.addingTimeInterval(3600) })
        await second.checkOnColdStartIfNeeded()?.value
        XCTAssertEqual(second.forceUpdate?.fromCache, true)
        XCTAssertEqual(second.forceUpdate?.info.versionName, "1.2.3")
        XCTAssertEqual(second.forceUpdate?.info.storeUrl, "https://apps.apple.com/app/id1234567890")
        XCTAssertNil(second.transientNotice)
        XCTAssertEqual(StubURLProtocol.requests.count, 1)
    }

    func testExpiredCacheAndNetworkFailureDoesNotBlockColdStart() async {
        let (defaults, suite) = makeIsolatedUserDefaults()
        defer { defaults.removePersistentDomain(forName: suite) }
        let context = makeAppVersionContext()
        let cache = AppVersionCacheStore(userDefaults: defaults, now: { self.fixedNow })
        let expired = ForceUpdatePolicy(platform: "IOS",
                                        channel: "APP_STORE",
                                        currentVersion: context.currentVersion,
                                        info: makeAppVersionInfo(),
                                        fetchedAt: fixedNow.addingTimeInterval(-86400),
                                        expiresAt: fixedNow)
        cache.save(policy: expired)

        let manager = makeManager(defaults: defaults,
                                  now: { self.fixedNow },
                                  client: FailingAppVersionAPIClient(error: URLError(.notConnectedToInternet)))
        await manager.checkOnColdStartIfNeeded()?.value
        XCTAssertNil(manager.forceUpdate)
        XCTAssertNil(manager.optionalUpdate)
        XCTAssertEqual(manager.transientNotice, "app_version_startup_check_failed_notice")
        XCTAssertEqual(cache.load(), expired, "失败不得清除缓存")
    }

    func testManualFullFlowNoneForceAndCachedFallback() async {
        let (defaults, suite) = makeIsolatedUserDefaults()
        defer { defaults.removePersistentDomain(forName: suite) }
        let manager = makeManager(defaults: defaults, now: { self.fixedNow })

        StubURLProtocol.handler = { _ in
            .json(appVersionResponseData(appVersionCheckJSON(hasUpdate: false, updateType: "NONE", latestVersion: nil)))
        }
        await manager.checkManually()?.value
        XCTAssertEqual(manager.manualResult, .upToDate)
        XCTAssertNil(manager.forceUpdate)

        StubURLProtocol.reset()
        StubURLProtocol.handler = { _ in
            .json(appVersionResponseData(appVersionCheckJSON(latestVersion: appVersionLatestJSON())))
        }
        await manager.checkManually()?.value
        XCTAssertEqual(manager.forceUpdate?.fromCache, false)
        XCTAssertNil(manager.manualResult)

        StubURLProtocol.reset()
        StubURLProtocol.handler = { _ in
            StubURLProtocol.StubResponse(status: 503, body: appVersionResponseData(nil, code: "105035"))
        }
        let restarted = makeManager(defaults: defaults, now: { self.fixedNow.addingTimeInterval(60) })
        await restarted.checkManually()?.value
        XCTAssertEqual(restarted.forceUpdate?.fromCache, true)
        XCTAssertEqual(restarted.forceUpdate?.info.versionName, "1.2.3")
        XCTAssertNil(restarted.manualResult)
    }

    func testAnonymousRequestSucceedsWithExpiringTokenAndNoRefresh() async {
        try? AuthEnvironment.shared.sessionRepository.saveSession(makeSession(accessToken: "expiring-token", expiresIn: 60))
        StubURLProtocol.handler = { _ in
            .json(appVersionResponseData(appVersionCheckJSON(hasUpdate: false, updateType: "NONE", latestVersion: nil)))
        }
        let (defaults, suite) = makeIsolatedUserDefaults()
        defer { defaults.removePersistentDomain(forName: suite) }
        let manager = makeManager(defaults: defaults, now: { self.fixedNow })
        await manager.checkOnColdStartIfNeeded()?.value
        XCTAssertNil(manager.forceUpdate)
        XCTAssertNil(manager.transientNotice)
        let paths = StubURLProtocol.requests.compactMap { $0.url?.path }
        XCTAssertEqual(paths, ["/api/mobile/app/version/v1/check"])
        XCTAssertNil(StubURLProtocol.requests.first?.value(forHTTPHeaderField: "Authorization"))
    }
}
