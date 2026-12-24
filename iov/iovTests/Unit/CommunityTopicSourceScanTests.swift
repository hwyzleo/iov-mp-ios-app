//
//  CommunityTopicSourceScanTests.swift
//  iovTests
//
//  Created by CR IOS-APP-DSN-CR-040 on 2026/12/23.
//

import XCTest
@testable import iov

/// §48.7：纪律扫描（无 mock 成功实现、端点集中、入口经 Intent、UITextView 包装、repost 不展示、双语文案齐全）。
final class CommunityTopicSourceScanTests: XCTestCase {

    private static let projectRoot: URL = {
        URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()   // Unit
            .deletingLastPathComponent()   // iovTests
            .deletingLastPathComponent()   // 工程根
    }()

    private func source(_ relativePath: String) throws -> String {
        let url = Self.projectRoot.appendingPathComponent(relativePath)
        return try String(contentsOf: url, encoding: .utf8)
    }

    func testTopicsEndpointLivesInCommunityAPIAndServiceHasNoMock() throws {
        let api = try source("iov/Data/Http/API/CommunityAPI.swift")
        XCTAssertTrue(api.contains("case topics(page: Int, size: Int)"))
        XCTAssertTrue(api.contains("commTopics(page:size:)") || api.contains("func commTopics(page: Int, size: Int)"))
        XCTAssertTrue(api.contains("CommPageDTO<CommTopicDTO>"))

        let protocolSource = try source("iov/Domain/Community/CommunityServiceProtocol.swift")
        let realSource = try source("iov/Domain/Community/RealCommunityService.swift")
        XCTAssertTrue(protocolSource.contains("func loadTopics(page: Int,"))
        XCTAssertTrue(realSource.contains("func loadTopics(page: Int,"))

        let combined = protocolSource + realSource
        XCTAssertFalse(combined.contains("MockCommunityService"), "无 mock 成功实现")
        XCTAssertFalse(combined.contains("FakeCommunityService"), "无 mock 成功实现")
        XCTAssertFalse(realSource.contains("\"1040"), "服务层不比较业务码字符串（错误分类走 CommunityFailure）")
    }

    func testComposeViewUsesWrappedTextViewAndTopicEntryBelowLocation() throws {
        let view = try source("iov/Module/Community/Sub/Compose/View/CommunityComposeView.swift")
        XCTAssertFalse(view.contains("TextEditor(text:"), "正文输入改为 UITextView 包装以暴露 selectedRange")
        XCTAssertTrue(view.contains("CommunityComposeTextView(text: textBinding"), "使用 UITextView 包装组件")
        XCTAssertTrue(view.contains("cursorOffset: cursorBinding"), "绑定光标位置")
        XCTAssertTrue(view.contains("state.mode.allowsTopics"), "仅 create / edit 展示话题入口")
        XCTAssertTrue(view.contains("intent.onOpenTopicPicker()"), "话题入口经 Intent")
        XCTAssertTrue(view.contains("CommunityTopicPickerView("), "sheet 呈现话题选择器")
        XCTAssertTrue(view.contains("L10n.community_topic_add"), "话题入口文案")
        XCTAssertTrue(view.contains("Text(\"#\")"), "话题入口使用 # 图标")

        // 话题区块位于地点区块下方
        let locationRange = try XCTUnwrap(view.range(of: "if state.mode.allowsLocation"))
        let topicRange = try XCTUnwrap(view.range(of: "if state.mode.allowsTopics",
                                                  range: locationRange.upperBound..<view.endIndex))
        XCTAssertLessThan(view.distance(from: view.startIndex, to: locationRange.lowerBound),
                          view.distance(from: view.startIndex, to: topicRange.lowerBound),
                          "话题区块必须位于地点区块之后")

        let textView = try source("iov/Module/Community/Sub/Compose/View/CommunityComposeTextView.swift")
        XCTAssertTrue(textView.contains("UIViewRepresentable"))
        XCTAssertTrue(textView.contains("UITextView"))
        XCTAssertTrue(textView.contains("selectedRange"))
    }

    func testSourceScanComposeViewHasNoNetworkOrBusinessCode() throws {
        let view = try source("iov/Module/Community/Sub/Compose/View/CommunityComposeView.swift")
        XCTAssertFalse(view.contains("TspApi."), "Compose 视图不得直接访问网络层")
        XCTAssertFalse(view.contains("\"1040"), "Compose 视图不得比较业务码")
    }

    func testTopicPickerShowsAddedStateAndSupportsRetryAndLoadMore() throws {
        let picker = try source("iov/Module/Community/Sub/Compose/View/CommunityTopicPickerView.swift")
        XCTAssertTrue(picker.contains("isAdded(topic.name)"))
        XCTAssertTrue(picker.contains("L10n.community_topic_added"))
        XCTAssertTrue(picker.contains(".disabled(added)"), "已添加话题置灰不可选")
        XCTAssertTrue(picker.contains("L10n.community_topic_pinned"))
        XCTAssertTrue(picker.contains("L10n.community_topic_load_more"))
        XCTAssertTrue(picker.contains("L10n.community_topic_empty"))
        XCTAssertTrue(picker.contains("insertionFailure"))
        XCTAssertTrue(picker.contains("onRetry"))
        XCTAssertTrue(picker.contains("loadMoreError"))
    }

    func testIntentGuardsTopicsByModeAndGeneration() throws {
        let intent = try source("iov/Module/Community/Sub/Compose/Intent/CommunityComposeIntent.swift")
        XCTAssertTrue(intent.contains("guard mode.allowsTopics else { return }"))
        XCTAssertTrue(intent.contains("guard generation == self.topicsGeneration"))
        XCTAssertTrue(intent.contains("state.isLoadingMoreTopics"))
        XCTAssertTrue(intent.contains("state.topicsHasMore"))
        XCTAssertTrue(intent.contains("CommunityTopicInsertion.insert("))
    }

    func testLocalizationKeysExistInBothLanguages() throws {
        let l10n = try source("iov/Theme/L10n.swift")
        let zh = try source("zh-Hans.lproj/Localizable.strings")
        let en = try source("en.lproj/Localizable.strings")
        let keys = [
            "community_topic_section_title",
            "community_topic_add",
            "community_topic_title",
            "community_topic_close",
            "community_topic_empty",
            "community_topic_load_more",
            "community_topic_added",
            "community_topic_pinned",
            "community_topic_post_count",
            "community_topic_insert_too_long",
            "community_topic_insert_invalid_name",
            "community_topic_insert_already_added"
        ]
        for key in keys {
            XCTAssertTrue(l10n.contains("LocalizedStringKey(\"\(key)\")"), "L10n 缺少 \(key)")
            XCTAssertTrue(zh.contains("\"\(key)\""), "zh-Hans 缺少 \(key)")
            XCTAssertTrue(en.contains("\"\(key)\""), "en 缺少 \(key)")
        }
    }
}
