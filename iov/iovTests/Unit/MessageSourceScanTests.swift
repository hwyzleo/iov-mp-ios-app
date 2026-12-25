//
//  MessageSourceScanTests.swift
//  iovTests
//
//  Created by CR IOS-APP-DSN-CR-022 on 2026/12/05.
//

import XCTest
@testable import iov

/// TC-022-10：纪律扫描（无硬编码分类、无 mock 成功实现、无本地扣减、页面不比较错误码）。
final class MessageSourceScanTests: XCTestCase {

    private static let projectRoot: URL = {
        URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()   // Unit
            .deletingLastPathComponent()   // iovTests
            .deletingLastPathComponent()   // iov（工程根）
    }()

    private func source(_ relativePath: String) throws -> String {
        let url = Self.projectRoot.appendingPathComponent(relativePath)
        return try String(contentsOf: url, encoding: .utf8)
    }

    private func messageSources() throws -> [String] {
        let paths = [
            "iov/Module/My/Sub/Message/MyMessageTypes.swift",
            "iov/Module/My/Sub/Message/Intent/MyMessageIntent.swift",
            "iov/Module/My/Sub/Message/Intent/MyMessageIntentProtocol.swift",
            "iov/Module/My/Sub/Message/Model/MyMessageModel.swift",
            "iov/Module/My/Sub/Message/Model/MyMessageModelProtocol.swift",
            "iov/Module/My/Sub/Message/View/MyMessageView.swift",
            "iov/Module/My/Sub/Message/View/MyMessageView_List.swift",
            "iov/Module/My/Sub/Message/View/MyMessageView_Detail.swift",
            "iov/Module/My/Sub/Message/View/MyMessageView_Components.swift",
            "iov/Module/My/Sub/Message/View/MyMessageView+Build.swift",
            "iov/Domain/Message/MessageError.swift",
            "iov/Domain/Message/MessageDeepLinkResolver.swift",
            "iov/Domain/Message/MessagePresenter.swift",
            "iov/Domain/Message/MessageServiceProtocol.swift",
            "iov/Domain/Message/RealMessageService.swift",
            "iov/Domain/Message/MessageSummaryOverlay.swift",
            "iov/Data/Bean/MessageBean.swift"
        ]
        return try paths.map { try source($0) }
    }

    // MARK: - 硬编码占位已删除

    func testNoHardcodedCategoryPlaceholders() throws {
        let sources = try messageSources().joined(separator: "\n")

        XCTAssertFalse(sources.contains("暂无消息"), "不得保留静态占位文案")
        XCTAssertFalse(sources.contains("MyMessageView.List(icon:"), "不得保留 6 个硬编码分类行")
        for title in ["\"通知\"", "\"购车\"", "\"爱车\"", "\"服务\"", "\"商城\"", "\"互动\""] {
            XCTAssertFalse(sources.contains("title: \(title)"), "硬编码分类 \(title) 未删除")
        }
    }

    // MARK: - 无 mock 成功实现

    func testNoMockMessageServiceImplementation() throws {
        let sources = try messageSources().joined(separator: "\n")

        XCTAssertFalse(sources.contains("MockMessageService"))
        XCTAssertFalse(sources.contains("FakeMessageService"))
        XCTAssertTrue(sources.contains("final class RealMessageService"))
    }

    // MARK: - 未读数不本地扣减

    func testUnreadCountIsNeverDecrementedLocally() throws {
        let intent = try source("iov/Module/My/Sub/Message/Intent/MyMessageIntent.swift")
        let model = try source("iov/Module/My/Sub/Message/Model/MyMessageModel.swift")

        for text in [intent, model] {
            XCTAssertFalse(text.contains("unreadTotal - 1"))
            XCTAssertFalse(text.contains("unreadTotal -= 1"))
            XCTAssertFalse(text.contains("unreadTotal = unreadTotal -"))
        }
    }

    // MARK: - 页面不比较错误码字符串

    func testViewsDoNotCompareRawErrorCodes() throws {
        let viewSources = try [
            "iov/Module/My/Sub/Message/View/MyMessageView.swift",
            "iov/Module/My/Sub/Message/View/MyMessageView_List.swift",
            "iov/Module/My/Sub/Message/View/MyMessageView_Detail.swift",
            "iov/Module/My/Sub/Message/View/MyMessageView_Components.swift"
        ].map { try source($0) }.joined(separator: "\n")

        XCTAssertFalse(viewSources.contains("\"100001\""))
        XCTAssertFalse(viewSources.contains("\"100004\""))
        XCTAssertFalse(viewSources.contains("serverMessage"))
    }

    // MARK: - 账号头不由 App 发送

    func testAppNeverBuildsAccountHeader() throws {
        let sources = try messageSources().joined(separator: "\n")

        // 注释里说明“App 不发送该头”是允许的，但不得出现设置该头的代码
        XCTAssertFalse(sources.contains("headers[\"X-Account-Id\"]"))
        XCTAssertFalse(sources.contains("\"X-Account-Id\": "))
    }

    // MARK: - 文案 key 双语齐全

    func testMessageLocalizationKeysExistInBothLanguages() throws {
        let required = [
            "message_all", "message_mark_all_read", "message_empty", "message_load_more",
            "message_retry", "message_detail", "message_delete", "message_unread",
            "message_open_link", "message_mark_read", "message_read_done", "message_read_all_done",
            "message_deleted", "message_login_required", "message_delete_confirm_title",
            "message_delete_confirm_message", "message_error_unauthorized",
            "message_error_invalid_argument", "message_error_not_found", "message_error_network",
            "message_error_invalid_response", "message_error_default", "message_center_open"
        ]
        let en = try source("en.lproj/Localizable.strings")
        let zh = try source("zh-Hans.lproj/Localizable.strings")

        for key in required {
            XCTAssertTrue(en.contains("\"\(key)\""), "英文缺失 \(key)")
            XCTAssertTrue(zh.contains("\"\(key)\""), "中文缺失 \(key)")
        }
    }
}
