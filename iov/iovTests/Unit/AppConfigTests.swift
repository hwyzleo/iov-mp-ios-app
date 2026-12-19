//
//  AppConfigTests.swift
//  iovTests
//
//  Created by CR IOS-APP-DSN-CR-035 on 2026/12/16.
//

import XCTest
@testable import iov

/// §43.4 / §43.5：服务网关地址与极光 AppKey 的 Info.plist 注入与缺省回落。
final class AppConfigTests: XCTestCase {

    private static let workspaceRoot: URL = {
        URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()   // Unit
            .deletingLastPathComponent()   // iovTests
            .deletingLastPathComponent()   // 工程根
    }()

    // MARK: - 解析规则

    func testResolveStringReturnsInjectedValue() {
        let info: [String: Any] = ["TSPBaseURL": "https://sgw.example.com"]
        XCTAssertEqual(AppConfig.resolveString(key: "TSPBaseURL", info: info), "https://sgw.example.com")
    }

    func testResolveStringRejectsMissingEmptyAndPlaceholder() {
        XCTAssertNil(AppConfig.resolveString(key: "TSPBaseURL", info: [:]))
        XCTAssertNil(AppConfig.resolveString(key: "TSPBaseURL", info: nil))
        XCTAssertNil(AppConfig.resolveString(key: "TSPBaseURL", info: ["TSPBaseURL": ""]))
        XCTAssertNil(AppConfig.resolveString(key: "TSPBaseURL", info: ["TSPBaseURL": "$(TSP_BASE_URL)"]))
        XCTAssertNil(AppConfig.resolveString(key: "TSPBaseURL", info: ["TSPBaseURL": 42]))
    }

    func testBaseURLFallsBackToDefaultWhenNotInjected() {
        XCTAssertEqual(AppConfig.defaultBaseURL, "https://sgw.openiov.top")
        let resolved = AppConfig.resolveString(key: "TSPBaseURL", info: [:]) ?? AppConfig.defaultBaseURL
        XCTAssertEqual(resolved, "https://sgw.openiov.top")
    }

    func testJPushAppKeyFallsBackToEmptyWhenNotInjected() {
        let resolved = AppConfig.resolveString(key: "JPushAppKey", info: [:]) ?? ""
        XCTAssertEqual(resolved, "")
    }

    // MARK: - Info.plist 注入

    func testBundleMainExposesInjectedConfiguration() {
        XCTAssertEqual(AppConfig.baseURL, "https://sgw.openiov.top")
        XCTAssertEqual(AppConfig.jpushAppKey, "13e96ce8c7949a5d7d51d497")
    }

    // MARK: - 源码级注入守卫

    func testInfoPlistDeclaresBuildSettingPlaceholders() throws {
        let plist = try String(
            contentsOf: Self.workspaceRoot.appendingPathComponent("iov/Info.plist"),
            encoding: .utf8
        )
        XCTAssertTrue(plist.contains("<key>TSPBaseURL</key>"))
        XCTAssertTrue(plist.contains("<string>$(TSP_BASE_URL)</string>"))
        XCTAssertTrue(plist.contains("<key>JPushAppKey</key>"))
        XCTAssertTrue(plist.contains("<string>$(JPUSH_APP_KEY)</string>"))
    }

    func testBuildSettingsInjectConfigurationForDebugAndRelease() throws {
        let pbx = try String(
            contentsOf: Self.workspaceRoot.appendingPathComponent("iov.xcodeproj/project.pbxproj"),
            encoding: .utf8
        )
        XCTAssertEqual(pbx.components(separatedBy: "TSP_BASE_URL = \"https://sgw.openiov.top\";").count - 1, 2,
                       "Debug / Release 两处 build settings 均需注入 TSP_BASE_URL")
        XCTAssertEqual(pbx.components(separatedBy: "JPUSH_APP_KEY = \"13e96ce8c7949a5d7d51d497\";").count - 1, 2,
                       "Debug / Release 两处 build settings 均需注入 JPUSH_APP_KEY")
    }
}
