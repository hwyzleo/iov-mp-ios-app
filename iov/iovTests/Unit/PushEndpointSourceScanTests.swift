//
//  PushEndpointSourceScanTests.swift
//  iovTests
//
//  Created by CR IOS-APP-DSN-CR-015 on 2026/12/1.
//
//  TC-015-10 触发点接线与源码纪律（IOS-APP-DSN-CR-015 §23.5 / D-015-3 / D-015-9）：
//  1) 四个触发点确实接线（登录成功 / 前台复活 / 登出清除 / 通知权限结果）；
//  2) 上报代码不出现第二份客户端标识或设备标识字面量；
//  3) 日志只出现脱敏后的 token；
//  4) 上报链路不带 userId（身份只取认证上下文）。
//
//  2026-12-06 作用域修正（IOS-APP-DSN-CR-023 裁决）：
//  第 4 条针对的是「推送上报不得用 userId 代替认证身份」。`TspApi.swift` 是共享 API 层，
//  社区主页统计 `GET /api/mobile/comm/v1/user/{userId}/profile` 的 userId 由服务端契约
//  强制要求（服务端只把它当目标资源 ID，身份仍来自 CIAM Token），因此第 4 条在
//  `TspApi.swift` 上收窄为「仅推送端点段」，其余文件保持全文件断言。
//

import XCTest
@testable import iov

final class PushEndpointSourceScanTests: XCTestCase {

    /// 仓库根：<repo>/（含 iov/ 工作区目录与 AGENTS.md）
    static let repoRoot: URL = {
        URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()   // Unit
            .deletingLastPathComponent()   // iovTests
            .deletingLastPathComponent()   // iov（工作区）
            .deletingLastPathComponent()   // 仓库根
    }()

    /// App 源码根：<repo>/iov/iov
    static let appRoot: URL = repoRoot.appendingPathComponent("iov").appendingPathComponent("iov")

    private func source(_ relativePath: String) throws -> String {
        return try String(contentsOf: Self.appRoot.appendingPathComponent(relativePath), encoding: .utf8)
    }

    /// 去掉注释行，避免注释里的措辞掩盖或误伤断言
    private func codeOnly(_ text: String) -> String {
        return text
            .split(separator: "\n", omittingEmptySubsequences: false)
            .filter { line in
                let trimmed = line.trimmingCharacters(in: .whitespaces)
                return !trimmed.hasPrefix("//") && !trimmed.hasPrefix("/*") && !trimmed.hasPrefix("*")
            }
            .joined(separator: "\n")
    }

    // MARK: - 触发点接线

    func testLoginTriggersReport() throws {
        let code = codeOnly(try source("Module/Login/Intent/LoginIntent.swift"))
        XCTAssertTrue(code.contains("pushReporter.reportIfNeeded(.login)"),
                      "登录成功必须上报推送端点")
    }

    func testForegroundAndPermissionTriggersWired() throws {
        let code = codeOnly(try source("IovApp.swift"))
        XCTAssertTrue(code.contains("reportIfNeeded(.foreground)"), "前台复活必须校验/补发")
        XCTAssertTrue(code.contains("handlePermissionResult(granted: granted)"),
                      "通知权限结果必须同步一次（FR-IOS-015-10）")
    }

    func testLogoutClearsEndpointBeforeLogout() throws {
        let code = codeOnly(try source("Module/My/Intent/SettingIntent.swift"))
        XCTAssertTrue(code.contains("clearBeforeLogout(timeout: 3)"), "登出前必须清除端点并设超时上限")
    }

    func testReporterIsExposedThroughServiceContainer() throws {
        let code = codeOnly(try source("Utils/ServiceContainer.swift"))
        XCTAssertTrue(code.contains("pushEndpointReporter: PushEndpointReporting"))
    }

    // MARK: - 单一标识来源（D-015-3）

    func testNoHardcodedClientIdOrDeviceLiteralInPushFiles() throws {
        for file in ["Data/Http/PushEndpointReporter.swift",
                     "Data/Http/PushEndpointRegistration.swift"] {
            let code = codeOnly(try source(file))
            XCTAssertFalse(code.contains("\"iphone-capp\""), "\(file) 不得硬编码 clientId")
            XCTAssertFalse(code.contains("DEV_"), "\(file) 不得自行生成设备标识")
            XCTAssertFalse(code.contains("UUID()"), "\(file) 不得另生成设备标识")
            XCTAssertFalse(code.contains("userId"), "\(file) 请求不得携带 userId（身份只取认证上下文）")
        }

        // 共享 API 层：只对推送端点段断言（IOS-APP-DSN-CR-023 裁决）
        let api = try source("Data/Http/TspApi.swift")
        let pushSection = codeOnly(tspApiPushSection(api))
        XCTAssertFalse(pushSection.isEmpty, "TspApi 推送端点段定位失败，作用域断言失效")
        XCTAssertTrue(pushSection.contains("reportDevicePush"), "推送端点段必须包含上报函数")
        XCTAssertFalse(pushSection.contains("\"iphone-capp\""), "TspApi 推送端点不得硬编码 clientId")
        XCTAssertFalse(pushSection.contains("DEV_"), "TspApi 推送端点不得自行生成设备标识")
        XCTAssertFalse(pushSection.contains("UUID()"), "TspApi 推送端点不得另生成设备标识")
        XCTAssertFalse(pushSection.contains("userId"),
                       "TspApi 推送端点不得携带 userId（身份只取认证上下文）")
    }

    /// 截取 `TspApi.swift` 的「设备推送端点」段（MARK 起至下一个 MARK 前）
    private func tspApiPushSection(_ source: String) -> String {
        guard let start = source.range(of: "// MARK: - 设备推送端点") else { return "" }
        let rest = source[start.lowerBound...]
        if let end = rest.range(of: "// MARK: - MDM 车体图渲染清单") {
            return String(rest[..<end.lowerBound])
        }
        return String(rest)
    }

    func testReporterUsesSingleSourcesForIdentity() throws {
        let code = codeOnly(try source("Data/Http/PushEndpointReporter.swift"))
        XCTAssertTrue(code.contains("deviceId: { getDeviceId() }"), "deviceId 必须来自 getDeviceId()")
        XCTAssertTrue(code.contains("appId: { AppConfig.tspClientId }"), "appId 必须来自 AppConfig")
        XCTAssertTrue(code.contains("channelJPush"), "通道必须固定 JPUSH")
    }

    // MARK: - 日志脱敏（D-015-9）

    func testReporterLogsMaskedTokenOnly() throws {
        let code = codeOnly(try source("Data/Http/PushEndpointReporter.swift"))
        XCTAssertTrue(code.contains("SafeLog.maskPushToken"), "日志必须使用 token 掩码")
        XCTAssertFalse(code.contains("SafeLog.log(\"[push] 端点\\(action)成功 suffix=\\(registrationID)"),
                       "不得输出完整 registrationID")
    }

    func testSafeLogProvidesPushTokenMask() throws {
        let code = codeOnly(try source("Utils/SafeLog.swift"))
        XCTAssertTrue(code.contains("static func maskPushToken"))
        XCTAssertTrue(code.contains("value.suffix(4)"), "掩码只保留后 4 位")
    }

    // MARK: - 请求契约（D-015-4）

    func testTspApiUsesNewEndpointPath() throws {
        let code = codeOnly(try source("Data/Http/TspApi.swift"))
        XCTAssertTrue(code.contains("\"/api/mobile/account/v1/devices/push\""))
        XCTAssertTrue(code.contains("func reportDevicePush"))
    }

    func testRequestDtoKeepsChannelConstant() throws {
        let code = codeOnly(try source("Data/Bean/HttpBean.swift"))
        XCTAssertTrue(code.contains("struct DevicePushReportRequest"))
        XCTAssertTrue(code.contains("channelJPush = \"JPUSH\""))
    }
}
