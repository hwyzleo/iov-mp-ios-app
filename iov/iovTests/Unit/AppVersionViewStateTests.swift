//
//  AppVersionViewStateTests.swift
//  iovTests
//
//  Created by CR IOS-APP-DSN-CR-049 on 2026/12/30.
//

import XCTest
@testable import iov

final class AppVersionViewStateTests: XCTestCase {

    private static let projectRoot: URL = {
        URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
    }()

    func testStoreURLValidation() {
        XCTAssertNotNil(AppVersionStoreURL.validatedHTTPSURL(from: "https://apps.apple.com/app/id123"))
        XCTAssertNotNil(AppVersionStoreURL.validatedHTTPSURL(from: "  https://apps.apple.com/app/id123  "))
        XCTAssertNil(AppVersionStoreURL.validatedHTTPSURL(from: nil))
        XCTAssertNil(AppVersionStoreURL.validatedHTTPSURL(from: ""))
        XCTAssertNil(AppVersionStoreURL.validatedHTTPSURL(from: "http://apps.apple.com/app/id123"))
        XCTAssertNil(AppVersionStoreURL.validatedHTTPSURL(from: "apps.apple.com/app/id123"))
        XCTAssertNil(AppVersionStoreURL.validatedHTTPSURL(from: "itms-apps://apps.apple.com/app/id123"))
        XCTAssertNil(AppVersionStoreURL.validatedHTTPSURL(from: "https://"))
    }

    func testFailureMessageKeysMapToLocalizedKeysWithoutRawCode() {
        let failures: [(AppVersionFailure, String)] = [
            (.invalidLocalVersion, "app_version_check_failed_local_version"),
            (.network, "app_version_check_failed_network"),
            (.service(httpStatus: 500, code: "105035"), "app_version_check_failed_service"),
            (.invalidResponse, "app_version_check_failed_invalid"),
            (.storeUnavailable, "app_version_store_unavailable")
        ]
        for (failure, key) in failures {
            XCTAssertEqual(failure.messageKey, key)
            XCTAssertFalse(failure.messageKey.contains("105"))
        }
    }

    func testReleaseNotesPreferZhCNAndFallback() {
        let info = makeAppVersionInfo()
        XCTAssertEqual(AppVersionPresenter.releaseNotes(for: info), "修复已知问题，优化体验")
        let fallback = AppVersionInfo(versionId: "v", versionName: "1.2.3",
                                      releaseNotes: ["en": "English notes"], storeUrl: "https://apps.apple.com/app/id1")
        XCTAssertEqual(AppVersionPresenter.releaseNotes(for: fallback), "English notes")
        let empty = AppVersionInfo(versionId: "v", versionName: "1.2.3", releaseNotes: nil, storeUrl: "https://apps.apple.com/app/id1")
        XCTAssertEqual(AppVersionPresenter.releaseNotes(for: empty), "")
    }

    func testPresentationIdentifiersRemainStable() {
        let policy = ForceUpdatePolicy(context: makeAppVersionContext(), info: makeAppVersionInfo(), fetchedAt: Date(timeIntervalSince1970: 100))
        let force = ForceUpdatePresentation(policy: policy, fromCache: true)
        XCTAssertEqual(force.id, ForceUpdatePresentation(policy: policy, fromCache: true).id)
        XCTAssertEqual(force.info.versionName, "1.2.3")
        XCTAssertEqual(force.policy.currentVersion, "0.0.4")

        let optional = OptionalUpdatePresentation(info: makeAppVersionInfo())
        XCTAssertEqual(optional.id, OptionalUpdatePresentation(info: makeAppVersionInfo()).id)
        XCTAssertTrue(optional.id.contains("1.2.3"))
    }

    func testManualResultEquatableMapping() {
        XCTAssertEqual(AppVersionManualResult.upToDate, .upToDate)
        XCTAssertEqual(AppVersionManualResult.failure(.network), .failure(.network))
        XCTAssertNotEqual(AppVersionManualResult.upToDate, .failure(.network))
    }

    func testLocalizationKeysAreSymmetricAndContainRequiredAppVersionKeys() throws {
        let zh = try strings(at: "zh-Hans.lproj/Localizable.strings")
        let en = try strings(at: "en.lproj/Localizable.strings")
        XCTAssertEqual(Set(zh.keys), Set(en.keys), "中英文 key 集合必须完全一致")
        let required = [
            "app_version_check_update", "app_version_checking", "app_version_up_to_date",
            "app_version_current_version", "app_version_optional_title", "app_version_force_title",
            "app_version_new_version", "app_version_go_update", "app_version_later",
            "app_version_store_unavailable", "app_version_check_failed_network",
            "app_version_check_failed_service", "app_version_check_failed_invalid",
            "app_version_startup_check_failed_notice"
        ]
        for key in required {
            XCTAssertFalse((zh[key] ?? "").isEmpty, "zh 缺少 key: \(key)")
            XCTAssertFalse((en[key] ?? "").isEmpty, "en 缺少 key: \(key)")
        }
        XCTAssertNil(zh["app_version_exit_app"])
        XCTAssertNil(en["app_version_exit_app"])
        XCTAssertNil(zh["app_version_exit_confirm"])
        XCTAssertNil(en["app_version_exit_confirm"])
    }

    private func strings(at relativePath: String) throws -> [String: String] {
        let url = Self.projectRoot.appendingPathComponent(relativePath)
        let content = try String(contentsOf: url, encoding: .utf8)
        var result: [String: String] = [:]
        for line in content.split(separator: "\n") {
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            guard trimmed.hasPrefix("\""), trimmed.contains("\" = \"") else { continue }
            let parts = trimmed.split(separator: "\"", maxSplits: 3, omittingEmptySubsequences: false)
            guard parts.count >= 4 else { continue }
            let key = String(parts[1])
            var value = String(parts[3])
            if value.hasSuffix(";") { value.removeLast() }
            result[key] = value
        }
        return result
    }
}
