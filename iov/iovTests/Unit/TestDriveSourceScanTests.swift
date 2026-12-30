//
//  TestDriveSourceScanTests.swift
//  iovTests
//
//  Created by CR IOS-APP-DSN-CR-043 on 2026/12/24.
//

import XCTest
@testable import iov

/// TC-043-9：源码纪律（无 mock 成功实现、错误码集中分类、深链登记、文案 key 成对）。
final class TestDriveSourceScanTests: XCTestCase {

    private static let sourceRoot: URL = {
        URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()   // Unit
            .deletingLastPathComponent()   // iovTests
            .deletingLastPathComponent()   // iov（工程根）
    }()

    private func source(_ relativePath: String) throws -> String {
        let url = Self.sourceRoot.appendingPathComponent(relativePath)
        return try String(contentsOf: url, encoding: .utf8)
    }

    private func swiftFiles(under relativeDir: String) throws -> [URL] {
        let dir = Self.sourceRoot.appendingPathComponent(relativeDir)
        let files = FileManager.default.enumerator(at: dir, includingPropertiesForKeys: nil) ?? FileManager.default.enumerator(at: dir, includingPropertiesForKeys: nil)!
        var result: [URL] = []
        for case let url as URL in files where url.pathExtension == "swift" {
            result.append(url)
        }
        return result
    }

    func testNoMockSuccessImplementationInCrmDomain() throws {
        for url in try swiftFiles(under: "iov/Domain/Crm") {
            let text = try String(contentsOf: url, encoding: .utf8)
            XCTAssertFalse(text.contains("class MockCrmService"), "禁止 mock 成功实现: \(url.lastPathComponent)")
            XCTAssertFalse(text.contains("isMock"), "CRM 链路不得依赖 isMock: \(url.lastPathComponent)")
        }
        let bean = try source("iov/Data/Bean/CrmBean.swift")
        XCTAssertFalse(bean.contains("isMock"))
    }

    func testPagesDoNotCompareRawErrorCodes() throws {
        for url in try swiftFiles(under: "iov/Module/My/Sub/TestDrive") {
            let text = try String(contentsOf: url, encoding: .utf8)
            let codeLines = text.split(separator: "\n").map { $0.trimmingCharacters(in: .whitespaces) }
                .filter { !$0.hasPrefix("//") && !$0.hasPrefix("///") }
            XCTAssertFalse(codeLines.joined(separator: "\n").contains("10300"),
                           "页面/模块不得比较或展示原始错误码: \(url.lastPathComponent)")
        }
    }

    func testDeepLinkRegisteredInProductionTable() throws {
        let registry = try source("iov/Base/Router/AppNativeRouteRegistry.swift")
        XCTAssertTrue(registry.contains("marketing.testdrive.appointment"))
        XCTAssertTrue(registry.contains("appointmentNo"))
        XCTAssertTrue(registry.contains(".testDriveAppointmentDetail"))
    }

    func testRoutesWiredIntoMyRouteAndContentView() throws {
        let route = try source("iov/Module/My/MyRoute.swift")
        XCTAssertTrue(route.contains("case testDriveAppointment"))
        XCTAssertTrue(route.contains("case testDriveAppointmentCreate"))
        XCTAssertTrue(route.contains("case testDriveAppointmentDetail"))
        XCTAssertTrue(route.contains("case testDriveAppointmentReschedule"))

        let contentView = try source("iov/ContentView.swift")
        XCTAssertTrue(contentView.contains("TestDriveListView.build()"))
        XCTAssertTrue(contentView.contains("TestDriveFormView.build(mode: .create)"))
        XCTAssertTrue(contentView.contains("TestDriveDetailView.build(appointmentNo:"))
        XCTAssertTrue(contentView.contains("TestDriveFormView.build(mode: .reschedule(appointmentNo:"))
    }

    func testEntryPointsWired() throws {
        let myPageLogin = try source("iov/Module/My/Page/MyPage_Login.swift")
        XCTAssertTrue(myPageLogin.contains("labelKey: \"my_booking\", action: tapTestDriveAppointmentsAction"))

        let reportView = try source("iov/Module/My/Sub/TestDriveReport/View/TestDriveReportView.swift")
        XCTAssertTrue(reportView.contains("intent.onTapBookTestDrive()"))
        XCTAssertTrue(reportView.contains("intent.onTapMyAppointments()"))
    }

    func testTargetPageLoginGateReusesExistingLoginFlow() throws {
        let intent = try source("iov/Module/My/Sub/TestDrive/Intent/TestDriveFormIntent.swift")
        XCTAssertTrue(intent.contains("loginGate: LoginGateProviding = AppLoginGate.shared"),
                      "目标页门禁复用 LoginGateProviding / AppLoginGate")
        XCTAssertTrue(intent.contains("sessionExpiryHandler"), "会话失效复用既有回调")
        XCTAssertTrue(intent.contains("handleUnauthorized"), "401 走统一登录门禁")
        XCTAssertTrue(intent.contains("loadInitial()"), "登录成功 / 重登后按场景加载初始数据")

        let model = try source("iov/Module/My/Sub/TestDrive/Model/TestDriveFormModel.swift")
        XCTAssertTrue(model.contains("AppRouter.shared.push(.login)"),
                      "登录页复用既有 AppRoute.login")

        let contentView = try source("iov/ContentView.swift")
        XCTAssertTrue(contentView.contains("case .login:"))
        XCTAssertTrue(contentView.contains("LoginPage.buildMobileLogin()"))
    }

    func testExploreEntryViewsDoNotInterceptTestDriveCreateLogin() throws {
        for path in ["iov/Module/Community/Page/CommunityPage.swift",
                     "iov/Module/Community/Sub/Card/View/CommunityCardView.swift",
                     "iov/Module/Community/Sub/Article/View/CommunityArticleView.swift"] {
            let text = try source(path)
            XCTAssertFalse(text.contains("testDriveAppointmentCreate"),
                           "入口层不做预约试驾登录拦截: \(path)")
        }
    }

    func testLocalizationKeysExistInBothLanguages() throws {
        func keys(_ path: String) throws -> Set<String> {
            let content = try source(path)
            var result = Set<String>()
            for line in content.split(separator: "\n") {
                let trimmed = line.trimmingCharacters(in: .whitespaces)
                guard trimmed.hasPrefix("\""), trimmed.contains("\" = \"") else { continue }
                let parts = trimmed.split(separator: "\"", maxSplits: 3, omittingEmptySubsequences: false)
                if parts.count >= 4 { result.insert(String(parts[1])) }
            }
            return result
        }
        let zh = try keys("zh-Hans.lproj/Localizable.strings")
        let en = try keys("en.lproj/Localizable.strings")
        let required = [
            "crm_book_test_drive", "crm_my_appointments", "crm_list_title", "crm_list_empty",
            "crm_status_pending_confirm", "crm_status_confirmed", "crm_status_completed",
            "crm_status_no_show", "crm_status_cancelled", "crm_status_rescheduled", "crm_status_unknown",
            "crm_form_error_phone", "crm_form_error_license",
            "crm_error_slot_full", "crm_error_duplicate_appointment_with_no",
            "crm_error_too_late", "crm_error_terminal", "crm_error_invalid_response"
        ]
        for key in required {
            XCTAssertTrue(zh.contains(key), "zh 缺失 key: \(key)")
            XCTAssertTrue(en.contains(key), "en 缺失 key: \(key)")
        }
        XCTAssertEqual(zh, en, "中英文 key 集合必须一致")
    }
}
