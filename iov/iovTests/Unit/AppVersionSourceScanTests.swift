//
//  AppVersionSourceScanTests.swift
//  iovTests
//
//  Created by CR IOS-APP-DSN-CR-049 on 2026/12/30.
//

import XCTest
@testable import iov

final class AppVersionSourceScanTests: XCTestCase {

    private static let projectRoot: URL = {
        URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
    }()

    private static let appSourceRoot = projectRoot.appendingPathComponent("iov")

    private func read(_ relativePath: String) throws -> String {
        try String(contentsOf: Self.appSourceRoot.appendingPathComponent(relativePath), encoding: .utf8)
    }

    private func appSwiftSources() throws -> [String: String] {
        var result: [String: String] = [:]
        guard let enumerator = FileManager.default.enumerator(at: Self.appSourceRoot, includingPropertiesForKeys: nil) else {
            return result
        }
        for case let url as URL in enumerator where url.pathExtension == "swift" {
            result[url.path] = try String(contentsOf: url, encoding: .utf8)
        }
        return result
    }

    func testAppVersionAPIPathAndAnonymousAuthMode() throws {
        let api = try read("Data/Http/API/AppVersionAPI.swift")
        XCTAssertTrue(api.contains("/api/mobile/app/version/v1/check"))
        XCTAssertTrue(api.contains("/api/mobile/app/version/v1"))
        XCTAssertTrue(api.contains("case check"))
        XCTAssertTrue(api.contains(".anonymous"))
        XCTAssertTrue(api.contains("logResponseBody: Bool { false }"))
        XCTAssertTrue(api.contains("AppVersionAPIError.invalidParameters"))

        let client = try read("Data/Http/APIClient.swift")
        XCTAssertTrue(client.contains("case anonymous"))
        XCTAssertTrue(client.contains("case .anonymous"))

        let deps = try read("Data/Http/AppDependencies.swift")
        XCTAssertTrue(deps.contains("appVersionAPI"))
        XCTAssertTrue(deps.contains("appVersionService"))
        XCTAssertTrue(deps.contains("AppVersionAPI(client: apiClient)"))
        XCTAssertTrue(deps.contains("RealAppVersionService(api: appVersionAPI)"))
    }

    func testNoProcessExitAndNoExitButtonInAppVersionSources() throws {
        let force = try read("Module/My/Sub/AppVersion/AppVersionForceUpdateView.swift")
        XCTAssertTrue(force.contains("interactiveDismissDisabled(true)"))
        XCTAssertTrue(force.contains("app_version_force_title"))
        XCTAssertTrue(force.contains("app_version_go_update"))
        XCTAssertFalse(force.contains("app_version_later"), "强制页不提供稍后/跳过")
        XCTAssertFalse(force.contains("app_version_exit"), "强制页不提供退出 App 按钮")
        XCTAssertFalse(force.contains("dismiss"), "强制页不得主动关闭")

        let optional = try read("Module/My/Sub/AppVersion/AppVersionOptionalUpdateView.swift")
        XCTAssertTrue(optional.contains("app_version_later"))
        XCTAssertFalse(optional.contains("interactiveDismissDisabled"))

        for (path, content) in try appSwiftSources() {
            XCTAssertFalse(content.contains("exit(0)"), "禁止 \(path) 调用退出进程")
        }
        let zh = try String(contentsOf: Self.projectRoot.appendingPathComponent("zh-Hans.lproj/Localizable.strings"), encoding: .utf8)
        let en = try String(contentsOf: Self.projectRoot.appendingPathComponent("en.lproj/Localizable.strings"), encoding: .utf8)
        XCTAssertFalse(zh.contains("app_version_exit"))
        XCTAssertFalse(en.contains("app_version_exit"))
        XCTAssertFalse(zh.contains("退出 App"))
        XCTAssertFalse(en.contains("Exit App"))
    }

    func testVersionSourceComesFromBundleAndNoHardcodedCurrentVersionInAppSources() throws {
        let models = try read("Domain/AppVersion/AppVersionModels.swift")
        XCTAssertTrue(models.contains("CFBundleShortVersionString"))
        XCTAssertTrue(models.contains("CFBundleVersion"))
        XCTAssertTrue(models.contains("APP_STORE"))
        XCTAssertTrue(models.contains("\"IOS\""))

        let viewFiles = [
            try read("Module/My/Sub/AppVersion/AppVersionForceUpdateView.swift"),
            try read("Module/My/Sub/AppVersion/AppVersionOptionalUpdateView.swift")
        ].joined(separator: "\n")
        for fakeVersion in ["0.0.4", "1.0.0", "1.2.3"] {
            XCTAssertFalse(viewFiles.contains(fakeVersion), "视图不得硬编码版本号: \(fakeVersion)")
        }
        let manager = try read("Domain/AppVersion/AppVersionManager.swift")
        XCTAssertFalse(manager.contains("0.0.4"))
        XCTAssertFalse(manager.contains("105031"))
        XCTAssertFalse(manager.contains("105032"))
    }

    func testRootContentViewHostsForceFullScreenAndOptionalSheetAndColdStart() throws {
        let content = try read("ContentView.swift")
        XCTAssertTrue(content.contains("AppVersionManager.shared"))
        XCTAssertTrue(content.contains(".fullScreenCover(item: $appVersionManager.forceUpdate)"))
        XCTAssertTrue(content.contains("AppVersionForceUpdateView(presentation: presentation)"))
        XCTAssertTrue(content.contains(".sheet(item: $appVersionManager.optionalUpdate)"))
        XCTAssertTrue(content.contains("AppVersionOptionalUpdateView(presentation: presentation)"))
        XCTAssertTrue(content.contains("appVersionManager.checkOnColdStartIfNeeded()"))
        XCTAssertTrue(content.contains("AppVersionTransientNoticeBanner"))

        let setting = try read("Module/My/Page/SettingPage.swift")
        XCTAssertTrue(setting.contains("app_version_check_update"))
        XCTAssertTrue(setting.contains("app_version_checking"))
        XCTAssertTrue(setting.contains("appVersionManager.checkManually()"))
        XCTAssertTrue(setting.contains("appVersionManager.isChecking"))
        XCTAssertTrue(setting.contains("app_version_retry"))
    }

    func testCacheStoreUsesUserDefaultsSingleKeyAnd24HourTTL() throws {
        let cache = try read("Domain/AppVersion/AppVersionCacheStore.swift")
        XCTAssertTrue(cache.contains("app_version_force_policy_v1"))
        XCTAssertTrue(cache.contains("UserDefaults"))
        let models = try read("Domain/AppVersion/AppVersionModels.swift")
        XCTAssertTrue(models.contains("24 * 60 * 60"))
        XCTAssertTrue(models.contains("now < expiresAt"))
    }

    func testNoRawErrorCodesDisplayedInAppVersionUIAndManager() throws {
        let uiAndManager = [
            try read("Module/My/Sub/AppVersion/AppVersionForceUpdateView.swift"),
            try read("Module/My/Sub/AppVersion/AppVersionOptionalUpdateView.swift"),
            try read("Domain/AppVersion/AppVersionManager.swift"),
            try read("Module/My/Page/SettingPage.swift")
        ].joined(separator: "\n")
        for rawCode in ["105031", "105032", "105033", "105034", "105035"] {
            XCTAssertFalse(uiAndManager.contains(rawCode), "不展示原始错误码: \(rawCode)")
        }
        let apiSources = try appSwiftSources().filter { $0.key.contains("AppVersion") }
        for (path, content) in apiSources where path.hasSuffix(".swift") {
            XCTAssertFalse(content.contains("第三方更新库"), "不得引入第三方更新库")
        }
    }
}
