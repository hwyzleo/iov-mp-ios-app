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

    func testReporterIsExposedAsSharedSingleton() throws {
        let code = codeOnly(try source("Data/Http/PushEndpointReporter.swift"))
        XCTAssertTrue(code.contains("static let shared"), "推送上报器必须作为单例暴露")
    }

    // MARK: - APNs 注册与 JPush 回调

    func testAppDelegateAPNsRegistrationCallbackSignature() throws {
        let code = codeOnly(try source("AppDelegate.swift"))
        XCTAssertTrue(code.contains("func application(_ application: UIApplication,"),
                      "APNs 回调必须使用 _ application 标签")
        XCTAssertTrue(code.contains("didRegisterForRemoteNotificationsWithDeviceToken deviceToken: Data)"),
                      "deviceToken 参数类型必须为 Data")
        XCTAssertFalse(code.contains("private func application"),
                       "UIApplicationDelegate 回调不得声明为 private")
        XCTAssertFalse(code.contains("didRegisterForRemoteNotificationsWithDeviceToken deviceToken: NSData"),
                       "不得使用旧版 NSData 参数类型")
        XCTAssertFalse(code.contains("application(application: UIApplication"),
                       "不得使用旧版 application 参数标签")
        XCTAssertFalse(code.contains("\\(deviceToken)"),
                       "不得输出 deviceToken 明文日志")
    }

    func testAppDelegateForwardsDeviceTokenToJPush() throws {
        let code = codeOnly(try source("AppDelegate.swift"))
        XCTAssertTrue(code.contains("JPUSHService.registerDeviceToken(deviceToken)"),
                      "必须把 APNs deviceToken 转交 JPush")
    }

    func testAppDelegateImplementsRegistrationFailureCallback() throws {
        let code = codeOnly(try source("AppDelegate.swift"))
        XCTAssertTrue(code.contains("didFailToRegisterForRemoteNotificationsWithError error: Error"),
                      "必须实现远程通知注册失败回调")
        XCTAssertFalse(code.contains("func application(_ application: UIApplication, didFailToRegisterForRemoteNotificationsWithError error: NSData"),
                       "失败回调参数必须为 Error")
    }

    func testAppDelegateRegistersAlertSoundBadgeOnce() throws {
        let code = codeOnly(try source("AppDelegate.swift"))
        XCTAssertTrue(code.contains(".alert"), "通知类型必须包含 alert")
        XCTAssertTrue(code.contains(".sound"), "通知类型必须包含 sound")
        XCTAssertTrue(code.contains(".badge"), "通知类型必须包含 badge")
        XCTAssertEqual(code.components(separatedBy: ".badge").count - 1, 1,
                       "不得重复拼接 badge 掩码")
        XCTAssertFalse(code.contains("UIUserNotificationType.badge.rawValue | UIUserNotificationType.badge.rawValue"),
                       "旧版重复 badge 位掩码必须移除")
        XCTAssertTrue(code.contains("JPUSHService.register(forRemoteNotificationTypes: types.rawValue"),
                      "通知类型掩码应通过 JPush 注册")
        guard let setupRange = code.range(of: "JPUSHService.setup(withOption:"),
              let registerRange = code.range(of: "JPUSHService.register(forRemoteNotificationTypes:") else {
            return XCTFail("AppDelegate 必须调用 JPush setup 与 register")
        }
        XCTAssertLessThan(setupRange.lowerBound, registerRange.lowerBound,
                          "JPush setup 应在注册通知类型之前完成")
    }

    func testAppDelegateAPNsEnvironmentFollowsBuildConfiguration() throws {
        let code = codeOnly(try source("AppDelegate.swift"))
        XCTAssertTrue(code.contains("#if DEBUG"), "Debug 构建需走 APNs 沙盒")
        XCTAssertTrue(code.contains("let apsForProduction = false"), "Debug 配置 apsForProduction 应为 false")
        XCTAssertTrue(code.contains("let apsForProduction = true"), "Release 配置 apsForProduction 应为 true")
        XCTAssertFalse(code.contains("apsForProduction: true"), "不得硬编码生产环境")
        XCTAssertTrue(code.contains("apsForProduction: apsForProduction"), "setup 应使用按构建配置的值")
    }

    func testIovAppRegistersForRemoteNotificationsInsideGrantedBranch() throws {
        let code = codeOnly(try source("IovApp.swift"))
        let compact = code.split(whereSeparator: { $0.isWhitespace }).joined(separator: " ")
        XCTAssertTrue(compact.contains("DispatchQueue.main.async {"), "注册远程通知需切回主队列")
        XCTAssertTrue(compact.contains("if granted { UIApplication.shared.registerForRemoteNotifications() }"),
                      "仅在通知权限 granted 分支内注册远程通知")
        XCTAssertEqual(code.components(separatedBy: "application.registerForRemoteNotifications").count - 1, 0)
        XCTAssertEqual(code.components(separatedBy: "UIApplication.shared.registerForRemoteNotifications()").count - 1, 1,
                       "远程通知注册调用应唯一且位于 granted 分支")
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

        // 共享 API 层：PushAPI 为推送端点唯一出口（IOS-APP-DSN-CR-036）
        let pushSection = codeOnly(try source("Data/Http/API/PushAPI.swift"))
        XCTAssertFalse(pushSection.isEmpty, "PushAPI.swift 定位失败，作用域断言失效")
        XCTAssertTrue(pushSection.contains("reportDevicePush"), "推送端点段必须包含上报函数")
        XCTAssertFalse(pushSection.contains("\"iphone-capp\""), "推送端点不得硬编码 clientId")
        XCTAssertFalse(pushSection.contains("DEV_"), "推送端点不得自行生成设备标识")
        XCTAssertFalse(pushSection.contains("UUID()"), "推送端点不得另生成设备标识")
        XCTAssertFalse(pushSection.contains("userId"),
                       "推送端点不得携带 userId（身份只取认证上下文）")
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
        let code = codeOnly(try source("Data/Http/API/PushAPI.swift"))
        XCTAssertTrue(code.contains("\"/api/mobile/account/v1/devices/push\""))
        XCTAssertTrue(code.contains("func reportDevicePush"))
    }

    func testRequestDtoKeepsChannelConstant() throws {
        let code = codeOnly(try source("Data/Bean/HttpBean.swift"))
        XCTAssertTrue(code.contains("struct DevicePushReportRequest"))
        XCTAssertTrue(code.contains("channelJPush = \"JPUSH\""))
    }
}
