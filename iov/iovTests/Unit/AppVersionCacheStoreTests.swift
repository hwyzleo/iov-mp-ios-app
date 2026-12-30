//
//  AppVersionCacheStoreTests.swift
//  iovTests
//
//  Created by CR IOS-APP-DSN-CR-049 on 2026/12/30.
//

import XCTest
@testable import iov

final class AppVersionCacheStoreTests: XCTestCase {

    private let fixedNow = Date(timeIntervalSince1970: 1_800_000_000)

    func testSaveLoadClearRoundTrip() {
        let (defaults, suite) = makeIsolatedUserDefaults()
        defer { defaults.removePersistentDomain(forName: suite) }
        let store = AppVersionCacheStore(userDefaults: defaults, now: { self.fixedNow })
        XCTAssertNil(store.load())

        let context = makeAppVersionContext()
        let policy = ForceUpdatePolicy(context: context, info: makeAppVersionInfo(), fetchedAt: fixedNow)
        store.save(policy: policy)
        XCTAssertEqual(store.load(), policy)
        XCTAssertEqual(store.validForcePolicy(for: context), policy)
        XCTAssertNotNil(defaults.data(forKey: AppVersionCacheStore.storageKey))

        store.clear()
        XCTAssertNil(store.load())
        XCTAssertNil(defaults.data(forKey: AppVersionCacheStore.storageKey))
    }

    func testTTLStrictlyLessThanExpiresAt() {
        let (defaults, suite) = makeIsolatedUserDefaults()
        defer { defaults.removePersistentDomain(forName: suite) }
        let store = AppVersionCacheStore(userDefaults: defaults, now: { self.fixedNow })
        let context = makeAppVersionContext()
        let policy = ForceUpdatePolicy(context: context, info: makeAppVersionInfo(), fetchedAt: fixedNow)
        XCTAssertEqual(policy.expiresAt, fixedNow.addingTimeInterval(24 * 60 * 60))
        store.save(policy: policy)

        XCTAssertNotNil(store.validForcePolicy(for: context, now: fixedNow.addingTimeInterval(23 * 3600 + 59 * 60 + 59)))
        XCTAssertNil(store.validForcePolicy(for: context, now: fixedNow.addingTimeInterval(24 * 60 * 60)),
                     "恰好 24h 视为过期")
        XCTAssertNil(store.validForcePolicy(for: context, now: fixedNow.addingTimeInterval(24 * 60 * 60 + 1)))
    }

    func testContextMismatchMakesPolicyInvalid() {
        let (defaults, suite) = makeIsolatedUserDefaults()
        defer { defaults.removePersistentDomain(forName: suite) }
        let store = AppVersionCacheStore(userDefaults: defaults, now: { self.fixedNow })
        let context = makeAppVersionContext()
        store.save(policy: ForceUpdatePolicy(context: context, info: makeAppVersionInfo(), fetchedAt: fixedNow))

        XCTAssertNil(store.validForcePolicy(for: makeAppVersionContext(currentVersion: "0.0.5"), now: fixedNow))
        XCTAssertNil(store.validForcePolicy(for: makeAppVersionContext(platform: "ANDROID"), now: fixedNow))
        XCTAssertNil(store.validForcePolicy(for: makeAppVersionContext(channel: "TESTFLIGHT"), now: fixedNow))
        XCTAssertNotNil(store.validForcePolicy(for: makeAppVersionContext(buildNumber: "999"), now: fixedNow),
                        "适用性只比较 platform/channel/currentVersion，buildNumber 不参与")
    }

    func testInjectedClockDrivesValidity() {
        let (defaults, suite) = makeIsolatedUserDefaults()
        defer { defaults.removePersistentDomain(forName: suite) }
        var clockNow = fixedNow
        let store = AppVersionCacheStore(userDefaults: defaults, now: { clockNow })
        let context = makeAppVersionContext()
        store.save(policy: ForceUpdatePolicy(context: context, info: makeAppVersionInfo(), fetchedAt: fixedNow))
        XCTAssertNotNil(store.validForcePolicy(for: context))
        clockNow = fixedNow.addingTimeInterval(24 * 60 * 60)
        XCTAssertNil(store.validForcePolicy(for: context))
    }
}
