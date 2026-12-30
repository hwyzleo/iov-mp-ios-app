//
//  MockRemovalSourceScanTests.swift
//  iovTests
//
//  Created by CR IOS-APP-DSN-CR-035 on 2026/12/16.
//

import XCTest
@testable import iov

/// §43.5：上线安全与工程卫生专项纪律扫描（生产 Mock 移除 + 配置外置）。
final class MockRemovalSourceScanTests: XCTestCase {

    private static let workspaceRoot: URL = {
        URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()   // Unit
            .deletingLastPathComponent()   // iovTests
            .deletingLastPathComponent()   // 工程根
    }()

    private static let appSourceRoot = workspaceRoot.appendingPathComponent("iov")

    private func appSources() throws -> [String: String] {
        var result: [String: String] = [:]
        guard let enumerator = FileManager.default.enumerator(
            at: Self.appSourceRoot,
            includingPropertiesForKeys: nil
        ) else {
            XCTFail("无法枚举 App 源码目录")
            return result
        }
        for case let url as URL in enumerator where url.pathExtension == "swift" {
            result[url.path] = try String(contentsOf: url, encoding: .utf8)
        }
        return result
    }

    private func testSources() throws -> [String: String] {
        var result: [String: String] = [:]
        let root = Self.workspaceRoot.appendingPathComponent("iovTests")
        guard let enumerator = FileManager.default.enumerator(
            at: root,
            includingPropertiesForKeys: nil
        ) else {
            XCTFail("无法枚举测试源码目录")
            return result
        }
        for case let url as URL in enumerator where url.pathExtension == "swift" {
            result[url.path] = try String(contentsOf: url, encoding: .utf8)
        }
        return result
    }

    // MARK: - Mock 标识清零

    func testNoMockIdentifiersRemainInAppSources() throws {
        let forbidden = [
            "isMock",
            "MockBean",
            "MockMarketingService",
            "MockIndicatorModifier",
            "mockVehicleSaleOrderList",
            "mockArticle",
            "mockLoginResponse",
            "getContentBlock",
            "getArticle",
            "getSubject",
            "getTopic",
            "likeArticle",
            "ContentBlock",
            "BaseContent",
            "ArticleComment",
            "Mock API["
        ]
        let sources = try appSources()
        XCTAssertFalse(sources.isEmpty)
        for (path, content) in sources {
            for token in forbidden {
                XCTAssertFalse(content.contains(token),
                               "App 源码不得保留 mock 标识 \(token)：\(path)")
            }
        }
    }

    func testLegacyBeanTypesAreRemoved() throws {
        let httpBean = try String(contentsOf: Self.appSourceRoot.appendingPathComponent("Data/Bean/HttpBean.swift"), encoding: .utf8)
        for pattern in [#"struct Article\b"#, #"struct Subject\b"#, #"struct Topic\b"#] {
            XCTAssertNil(httpBean.range(of: pattern, options: .regularExpression),
                         "旧类型定义必须删除：\(pattern)")
        }
    }

    func testDeletedFilesAndModuleAreAbsent() {
        let fm = FileManager.default
        XCTAssertFalse(fm.fileExists(atPath: Self.appSourceRoot.appendingPathComponent("Data/Bean/MockBean.swift").path),
                       "MockBean.swift 必须删除")
        XCTAssertFalse(fm.fileExists(atPath: Self.appSourceRoot.appendingPathComponent("Component/Tip/MockIndicatorModifier.swift").path),
                       "MockIndicatorModifier.swift 必须删除")
        XCTAssertFalse(fm.fileExists(atPath: Self.appSourceRoot.appendingPathComponent("Module/Community/Sub/Subject").path),
                       "Community/Sub/Subject 模块必须删除")
    }

    // MARK: - 网络层无 mock 分支（IOS-APP-DSN-CR-036：TspApi → APIClient + 分域客户端；CR-043 新增 CrmAPI）

    func testTspApiHasNoMockBranchOrLegacyBaseUrl() throws {
        let apiClient = try String(contentsOf: Self.appSourceRoot.appendingPathComponent("Data/Http/APIClient.swift"), encoding: .utf8)
        XCTAssertFalse(apiClient.contains("isMock"), "APIClient 不得出现 isMock 分支")
        XCTAssertFalse(apiClient.contains("Mock API["), "APIClient 不得保留 mock 响应日志")
        XCTAssertFalse(apiClient.contains("AppGlobalState.shared.tspUrl"), "APIClient 不得再读 AppGlobalState.tspUrl")
        XCTAssertEqual(apiClient.components(separatedBy: "AppConfig.baseURL").count - 1, 1,
                       "APIClient 唯一 baseURL 入口统一走 AppConfig.baseURL")
        let deps = try String(contentsOf: Self.appSourceRoot.appendingPathComponent("Data/Http/AppDependencies.swift"), encoding: .utf8)
        XCTAssertEqual(deps.components(separatedBy: "AppConfig.baseURL").count - 1, 1,
                       "组合根装配 APIClient 时统一读 AppConfig.baseURL")
        let apiDirectory = Self.appSourceRoot.appendingPathComponent("Data/Http/API")
        let apiFiles = (try? FileManager.default.contentsOfDirectory(at: apiDirectory, includingPropertiesForKeys: nil)) ?? []
        XCTAssertEqual(apiFiles.filter { $0.pathExtension == "swift" }.count, 17, "分域 API 客户端必须为 17 个（CR-036 12 个 + CR-043 CRM + CR-044 Service + CR-046 Feedback + CR-048 AfterSales + CR-049 AppVersion）")
        for url in apiFiles where url.pathExtension == "swift" {
            let content = try String(contentsOf: url, encoding: .utf8)
            XCTAssertFalse(content.contains("AppConfig.baseURL"), "\(url.lastPathComponent) 不得自行拼接 baseURL")
            XCTAssertFalse(content.contains("isMock"), "\(url.lastPathComponent) 不得出现 isMock 分支")
        }
    }

    // MARK: - 配置外置

    func testAppSourcesUseAppConfigBaseURL() throws {
        let sources = try appSources()
        for (path, content) in sources {
            XCTAssertFalse(content.contains("AppGlobalState.shared.tspUrl"), "\(path) 仍在读 AppGlobalState.tspUrl")
            XCTAssertFalse(content.contains("AppGlobalState.tspUrl"), "\(path) 仍在引用 AppGlobalState.tspUrl")
        }
        let tspManager = try String(contentsOf: Self.appSourceRoot.appendingPathComponent("Data/Http/TspManager.swift"), encoding: .utf8)
        XCTAssertEqual(tspManager.components(separatedBy: "AppConfig.baseURL").count - 1, 0,
                       "TspManager 仅保留解码/日期工具，不再发起请求（请求统一收口 APIClient）")
        let avatar = try String(contentsOf: Self.appSourceRoot.appendingPathComponent("Domain/Avatar/AvatarRemoteAPI.swift"), encoding: .utf8)
        XCTAssertTrue(avatar.contains("AppConfig.baseURL"), "AvatarRemoteAPI baseURL 闭包改读 AppConfig.baseURL")
    }

    func testAppDelegateUsesAppConfigJPushKey() throws {
        let delegate = try String(contentsOf: Self.appSourceRoot.appendingPathComponent("AppDelegate.swift"), encoding: .utf8)
        XCTAssertTrue(delegate.contains("AppConfig.jpushAppKey"), "JPush 初始化必须读 AppConfig.jpushAppKey")
        XCTAssertFalse(delegate.contains("13e96ce8c7949a5d7d51d497"), "AppDelegate 不得硬编码极光 AppKey")
    }

    func testAppGlobalStateAndSettingPageHaveNoMockToggle() throws {
        let state = try String(contentsOf: Self.appSourceRoot.appendingPathComponent("AppGlobalState.swift"), encoding: .utf8)
        for field in ["isMock", "isFirstActive", "isSecondActive", "tspUrl"] {
            XCTAssertFalse(state.contains(field), "AppGlobalState 不得保留 \(field)")
        }
        let setting = try String(contentsOf: Self.appSourceRoot.appendingPathComponent("Module/My/Page/SettingPage.swift"), encoding: .utf8)
        for token in ["isMock", "showMock", "mockCount", "apiUrl", "(Mock)"] {
            XCTAssertFalse(setting.contains(token), "SettingPage 不得保留 \(token)")
        }
    }

    func testTestSetUpsDoNotSetMockFlag() throws {
        let sources = try testSources()
        for (path, content) in sources where !path.hasSuffix("MockRemovalSourceScanTests.swift") {
            XCTAssertFalse(content.contains("AppGlobalState.shared.isMock = true"),
                           "测试 setUp 不得再设置 isMock：\(path)")
        }
    }
}
