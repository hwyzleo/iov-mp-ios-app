//
//  FeedbackSourceScanTests.swift
//  iovTests
//
//  Created by CR IOS-APP-DSN-CR-046 on 2026/12/29.
//

import XCTest
@testable import iov

/// IOS-APP-DSN-CR-046 §4 / §5：源码纪律（无 mock、无敏感日志、安全展示、入口接线、双语文案对称）。
final class FeedbackSourceScanTests: XCTestCase {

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

    private func feedbackProductionPaths() -> [String] {
        [
            "iov/Data/Bean/FeedbackBean.swift",
            "iov/Data/Http/API/FeedbackAPI.swift",
            "iov/Domain/Feedback/FeedbackFailure.swift",
            "iov/Domain/Feedback/FeedbackImageProcessor.swift",
            "iov/Domain/Feedback/FeedbackLoginCoordinator.swift",
            "iov/Domain/Feedback/FeedbackPolicy.swift",
            "iov/Domain/Feedback/FeedbackServiceProtocol.swift",
            "iov/Domain/Feedback/FeedbackViewStateMapper.swift",
            "iov/Domain/Feedback/RealFeedbackService.swift",
            "iov/Module/My/Sub/Feedback/FeedbackTypes.swift",
            "iov/Module/My/Sub/Feedback/Intent/FeedbackDetailIntent.swift",
            "iov/Module/My/Sub/Feedback/Intent/FeedbackDetailIntentProtocol.swift",
            "iov/Module/My/Sub/Feedback/Intent/FeedbackFormIntent.swift",
            "iov/Module/My/Sub/Feedback/Intent/FeedbackFormIntentProtocol.swift",
            "iov/Module/My/Sub/Feedback/Intent/FeedbackListIntent.swift",
            "iov/Module/My/Sub/Feedback/Intent/FeedbackListIntentProtocol.swift",
            "iov/Module/My/Sub/Feedback/Model/FeedbackDetailModel.swift",
            "iov/Module/My/Sub/Feedback/Model/FeedbackDetailModelProtocol.swift",
            "iov/Module/My/Sub/Feedback/Model/FeedbackFormModel.swift",
            "iov/Module/My/Sub/Feedback/Model/FeedbackFormModelProtocol.swift",
            "iov/Module/My/Sub/Feedback/Model/FeedbackListModel.swift",
            "iov/Module/My/Sub/Feedback/Model/FeedbackListModelProtocol.swift",
            "iov/Module/My/Sub/Feedback/View/FeedbackComponents.swift",
            "iov/Module/My/Sub/Feedback/View/FeedbackDetailView+Build.swift",
            "iov/Module/My/Sub/Feedback/View/FeedbackDetailView.swift",
            "iov/Module/My/Sub/Feedback/View/FeedbackFormView+Build.swift",
            "iov/Module/My/Sub/Feedback/View/FeedbackFormView.swift",
            "iov/Module/My/Sub/Feedback/View/FeedbackListView+Build.swift",
            "iov/Module/My/Sub/Feedback/View/FeedbackListView.swift"
        ]
    }

    // MARK: - 架构 / 无 mock

    func testNoMockFeedbackServiceAndAPIWiring() throws {
        let protocolSource = try source("iov/Domain/Feedback/FeedbackServiceProtocol.swift")
        let realSource = try source("iov/Domain/Feedback/RealFeedbackService.swift")
        let apiSource = try source("iov/Data/Http/API/FeedbackAPI.swift")
        let domainAndModule = try feedbackProductionPaths()
            .filter { !$0.contains("/FeedbackAPI.swift") && !$0.contains("/FeedbackBean.swift") }
            .map { try source($0) }
            .joined(separator: "\n")

        XCTAssertTrue(protocolSource.contains("protocol FeedbackServiceProtocol"))
        XCTAssertTrue(realSource.contains("final class RealFeedbackService"))
        XCTAssertFalse(domainAndModule.contains("MockFeedbackService"), "生产链路不得提供 mock 服务")
        XCTAssertFalse(domainAndModule.contains("FakeFeedbackService"), "生产链路不得提供 fake 服务")

        XCTAssertTrue(apiSource.contains("static let feedbackBasePath = \"/api/mobile/crm/v1/feedback\""))
        XCTAssertTrue(apiSource.contains("enum FeedbackEndpoint: APIEndpoint"))
        for symbol in ["feedbackImageUploadGenerate", "feedbackImageUploadComplete", "feedbackImageDelete",
                       "feedbackCreate", "feedbackList", "feedbackDetail", "feedbackImagePutBinary"] {
            XCTAssertTrue(apiSource.contains(symbol), "FeedbackAPI 缺少 \(symbol)")
        }
        XCTAssertTrue(apiSource.contains("Idempotency-Key"))
        XCTAssertTrue(apiSource.contains("APIPath.encodePathSegment"))

        let deps = try source("iov/Data/Http/AppDependencies.swift")
        XCTAssertTrue(deps.contains("let feedbackAPI: FeedbackAPI"))
        XCTAssertTrue(deps.contains("let feedbackService: FeedbackServiceProtocol"))
        XCTAssertTrue(deps.contains("self.feedbackAPI = FeedbackAPI(client: apiClient)"))
        XCTAssertTrue(deps.contains("self.feedbackService = RealFeedbackService(api: feedbackAPI)"))
    }

    // MARK: - 安全 / 日志 / 持久化 / 业务码

    func testFeedbackSourceSecurityAndDiscipline() throws {
        let allSources = try feedbackProductionPaths().map { try source($0) }.joined(separator: "\n")
        let views = try [
            "iov/Module/My/Sub/Feedback/View/FeedbackComponents.swift",
            "iov/Module/My/Sub/Feedback/View/FeedbackDetailView.swift",
            "iov/Module/My/Sub/Feedback/View/FeedbackFormView.swift",
            "iov/Module/My/Sub/Feedback/View/FeedbackListView.swift"
        ].map { try source($0) }.joined(separator: "\n")

        // 普通文本展示，不注入 HTML / WebView
        for forbidden in ["WKWebView", "UIWebView", "loadHTMLString", "v-html", "innerHTML", "evaluateJavaScript"] {
            XCTAssertFalse(allSources.contains(forbidden), "反馈实现不得包含 \(forbidden)")
        }
        let detailView = try source("iov/Module/My/Sub/Feedback/View/FeedbackDetailView.swift")
        XCTAssertTrue(detailView.contains("Text(detail.content)"), "完整内容按普通 Text 原样展示")
        XCTAssertTrue(detailView.contains("Text(result)"), "处理结果按普通 Text 原样展示")

        // 不打印日志（尤其正文/联系方式/URL/幂等键）
        for forbidden in ["SafeLog", "print(", "NSLog(", "debugPrint(", "os_log"] {
            XCTAssertFalse(allSources.contains(forbidden), "反馈实现不得输出日志：\(forbidden)")
        }
        let api = try source("iov/Data/Http/API/FeedbackAPI.swift")
        XCTAssertTrue(api.contains("var logResponseBody: Bool"))
        XCTAssertTrue(api.contains("var logRequestDetails: Bool"))
        XCTAssertTrue(api.contains("false"), "响应体/请求详情日志必须关闭")

        // 不持久化草稿 / 签名 URL（仅内存态）
        for forbidden in ["UserDefaults", "FileManager", "write(to:", "NSKeyedArchiver", "Realm"] {
            XCTAssertFalse(allSources.contains(forbidden), "反馈实现不得持久化：\(forbidden)")
        }

        // 业务码比较只允许集中在 FeedbackFailure
        let nonClassifier = try feedbackProductionPaths()
            .filter { !$0.hasSuffix("FeedbackFailure.swift") }
            .map { try source($0) }
            .joined(separator: "\n")
        for code in ["\"103000\"", "\"103003\"", "\"103013\"", "\"103023\"", "\"103024\"",
                     "\"103025\"", "\"103026\"", "\"103027\"", "\"103028\"", "\"103029\"",
                     "\"103030\"", "\"701304\""] {
            XCTAssertFalse(nonClassifier.contains(code), "业务码 \(code) 只能在 FeedbackFailure 中映射")
        }

        // 视图不得直接访问网络层
        for forbidden in ["TspManager", "APIClient", "URLSession", "FeedbackEndpoint", "Alamofire"] {
            XCTAssertFalse(views.contains(forbidden), "反馈视图不得直接访问网络层：\(forbidden)")
        }
    }

    // MARK: - 主题 / 表单与详情关键元素

    func testFeedbackViewsUseThemeTokensAndRequiredControls() throws {
        let views = try [
            "iov/Module/My/Sub/Feedback/View/FeedbackComponents.swift",
            "iov/Module/My/Sub/Feedback/View/FeedbackDetailView.swift",
            "iov/Module/My/Sub/Feedback/View/FeedbackFormView.swift",
            "iov/Module/My/Sub/Feedback/View/FeedbackListView.swift"
        ].map { try source($0) }.joined(separator: "\n")

        XCTAssertTrue(views.contains("AppTheme.colors"))
        XCTAssertTrue(views.contains("AppTheme.layout"))
        let colorInit = try NSRegularExpression(pattern: "(?<![A-Za-z])Color\\s*\\(")
        let colorRange = NSRange(views.startIndex..<views.endIndex, in: views)
        XCTAssertNil(colorInit.firstMatch(in: views, range: colorRange), "不得写死颜色")
        XCTAssertFalse(views.contains("UIColor"))
        for literal in [".foregroundColor(.", ".background(.", "Color.red", "Color.black", "Color.white"] {
            XCTAssertFalse(views.contains(literal), "不得写死颜色：\(literal)")
        }
        XCTAssertFalse(views.contains(".cornerRadius("), "圆角必须使用 AppTheme.layout token")
        XCTAssertFalse(views.contains("RoundedRectangle(cornerRadius: 1"))

        let form = try source("iov/Module/My/Sub/Feedback/View/FeedbackFormView.swift")
        XCTAssertTrue(form.contains("TopBackTitleBar(titleLocal: L10n.feedback"))
        XCTAssertTrue(form.contains("intent.onTapMyFeedback()"))
        XCTAssertTrue(form.contains("TextEditor(text:"))
        XCTAssertTrue(form.contains("PhotosPicker(selection:"))
        XCTAssertTrue(form.contains("feedback_content_count_format"))
        XCTAssertTrue(form.contains("\"feedback_submit\""))
        XCTAssertTrue(form.contains("state.canSubmit"))
        XCTAssertTrue(form.contains("state.isSubmitting"))
        XCTAssertTrue(form.contains("intent.onRemoveImage(id:"))
        XCTAssertTrue(form.contains("intent.onRetryImage(id:"))
        XCTAssertTrue(form.contains("feedback_submit_success_title"))
        XCTAssertTrue(form.contains("feedback_result_unknown"))
        XCTAssertFalse(form.contains("mobile"), "不得自动回填账号手机号")

        let list = try source("iov/Module/My/Sub/Feedback/View/FeedbackListView.swift")
        XCTAssertTrue(list.contains("L10n.feedback_my_list"))
        XCTAssertTrue(list.contains(".refreshable"))
        XCTAssertTrue(list.contains("intent.onLoadMore()"))
        XCTAssertTrue(list.contains("L10n.feedback_list_empty"))
        XCTAssertTrue(list.contains("ExploreStatusView"))

        let detail = try source("iov/Module/My/Sub/Feedback/View/FeedbackDetailView.swift")
        XCTAssertTrue(detail.contains("L10n.feedback_detail_title"))
        XCTAssertTrue(detail.contains("L10n.feedback_detail_handle_result_empty"))
        XCTAssertTrue(detail.contains("L10n.feedback_detail_contact_empty"))
        XCTAssertTrue(detail.contains("L10n.feedback_detail_image_expired_hint"))
        XCTAssertTrue(detail.contains(".refreshable"))
        XCTAssertEqual(detail.components(separatedBy: ".appCardStyle()").count - 1, 1,
                       "详情页仅保留一个统一信息卡，避免每段一个小卡片")
        XCTAssertEqual(detail.components(separatedBy: "Divider().background(AppTheme.colors.borderSubtle)").count - 1, 3,
                       "主卡内三个区块间使用统一细分隔线")
        XCTAssertFalse(detail.contains("L10n.feedback_detail_images"),
                       "截图作为反馈内容的一部分，不再使用独立区块标题")
        XCTAssertFalse(detail.contains("Rectangle()"),
                       "不再使用品牌竖条等特殊强调容器")
        XCTAssertTrue(detail.contains("L10n.feedback_detail_submitted_info"),
                      "提交信息区块使用统一区块标签")
        XCTAssertTrue(detail.contains(".lineSpacing("), "正文与结果保留换行并略增行距")
        let components = try source("iov/Module/My/Sub/Feedback/View/FeedbackComponents.swift")
        XCTAssertTrue(components.contains("KFImage(url)"))
        XCTAssertTrue(components.contains(".cacheMemoryOnly()"), "签名 URL 图片仅内存缓存")
    }

    // MARK: - 入口与路由

    func testMyPageEntryAndRoutesAreWired() throws {
        let loginPage = try source("iov/Module/My/Page/MyPage_Login.swift")
        XCTAssertTrue(loginPage.contains("ListRowItem(icon: \"icon_modify\", labelKey: \"feedback\", action: tapFeedbackAction)"))
        XCTAssertTrue(loginPage.contains("ListRowItem(icon: \"phone\", labelKey: \"contact_customer_service\")"))
        XCTAssertTrue(loginPage.contains("Button(action: action)"))
        XCTAssertTrue(loginPage.contains(".contentShape(Rectangle())"))

        let notLogin = try source("iov/Module/My/Page/MyPage_NotLogin.swift")
        XCTAssertTrue(notLogin.contains("var tapFeedbackAction: (() -> Void)?"))
        XCTAssertTrue(notLogin.contains("LocalizedStringKey(\"feedback\")"))
        XCTAssertTrue(notLogin.contains("tapFeedbackAction?()"))
        XCTAssertTrue(notLogin.contains(".contentShape(Rectangle())"))

        let myPage = try source("iov/Module/My/Page/MyPage.swift")
        XCTAssertTrue(myPage.contains("FeedbackLoginCoordinator()"))
        XCTAssertTrue(myPage.contains("feedbackLogin.requireLogin"))
        XCTAssertTrue(myPage.contains("feedbackLogin.handleLoginDismissed()"))
        XCTAssertTrue(myPage.contains("feedback_login_cancelled_hint"))
        XCTAssertTrue(myPage.contains("tapFeedbackAction: { handleTapFeedback() }"))

        let route = try source("iov/Module/My/MyRoute.swift")
        XCTAssertTrue(route.contains("case feedback"))
        XCTAssertTrue(route.contains("case feedbackList"))
        XCTAssertTrue(route.contains("case feedbackDetail(feedbackNo: String)"))

        let contentView = try source("iov/ContentView.swift")
        XCTAssertTrue(contentView.contains("FeedbackFormView.build()"))
        XCTAssertTrue(contentView.contains("FeedbackListView.build()"))
        XCTAssertTrue(contentView.contains("FeedbackDetailView.build(feedbackNo: feedbackNo)"))

        let intent = try source("iov/Module/My/Intent/MyIntent.swift")
        XCTAssertTrue(intent.contains("func onTapFeedback()"))
        XCTAssertTrue(intent.contains("modelRouter?.routeToFeedback()"))
        let model = try source("iov/Module/My/Model/MyModel.swift")
        XCTAssertTrue(model.contains("AppRouter.shared.push(.my(.feedback))"))
        XCTAssertTrue(model.contains("AppRouter.shared.push(.my(.feedbackList))"))
        XCTAssertTrue(model.contains("AppRouter.shared.push(.my(.feedbackDetail(feedbackNo: no)))"))
    }

    // MARK: - 双语文案

    func testFeedbackLocalizationKeysExistInBothLanguages() throws {
        let en = try strings(at: "en.lproj/Localizable.strings")
        let zh = try strings(at: "zh-Hans.lproj/Localizable.strings")
        XCTAssertEqual(Set(en.keys), Set(zh.keys), "中英文 key 集合必须完全一致")

        let feedbackKeys = Set(en.keys.filter { $0.hasPrefix("feedback") })
        XCTAssertGreaterThanOrEqual(feedbackKeys.count, 70, "反馈双语文案不得缺漏")
        XCTAssertTrue(feedbackKeys.contains("feedback"))

        let l10n = try source("iov/Theme/L10n.swift")
        let regex = try NSRegularExpression(pattern: "static let (feedback_[a-zA-Z0-9_]+)\\s*=\\s*LocalizedStringKey\\(\"([^\"]+)\"\\)")
        let nsRange = NSRange(l10n.startIndex..<l10n.endIndex, in: l10n)
        let matches = regex.matches(in: l10n, range: nsRange)
        XCTAssertGreaterThanOrEqual(matches.count, 60)
        for match in matches {
            guard let keyRange = Range(match.range(at: 2), in: l10n) else { continue }
            let key = String(l10n[keyRange])
            XCTAssertFalse((en[key] ?? "").isEmpty, "en 缺失: \(key)")
            XCTAssertFalse((zh[key] ?? "").isEmpty, "zh-Hans 缺失: \(key)")
        }

        // 反馈源码中直接引用的本地化 key 也必须双语存在
        let sources = try feedbackProductionPaths().map { try source($0) }
            + [try source("iov/Module/My/Page/MyPage.swift")]
        let keyRegex = try NSRegularExpression(pattern: "\"(feedback(?:_[a-zA-Z0-9_]+)?)\"")
        for text in sources {
            let range = NSRange(text.startIndex..<text.endIndex, in: text)
            for match in keyRegex.matches(in: text, range: range) {
                guard let keyRange = Range(match.range(at: 1), in: text) else { continue }
                let key = String(text[keyRange])
                XCTAssertNotNil(en[key], "en 缺失代码引用 key: \(key)")
                XCTAssertNotNil(zh[key], "zh-Hans 缺失代码引用 key: \(key)")
            }
        }
    }

    func testExistingModulesNotModifiedForFeedback() throws {
        // 意见反馈复用既有社区图片处理器，不得修改社区处理器源码行为
        let communityProcessor = try source("iov/Utils/CommunityComposeImageProcessor.swift")
        XCTAssertTrue(communityProcessor.contains("enum CommunityComposeImageProcessor"))
        let feedbackProcessor = try source("iov/Domain/Feedback/FeedbackImageProcessor.swift")
        XCTAssertTrue(feedbackProcessor.contains("CommunityComposeImageProcessor.prepare"))
        XCTAssertFalse(feedbackProcessor.contains("jpegData(compressionQuality:"),
                       "转码规则应复用既有处理器，不另起一套")
    }

    // MARK: - Helpers

    private func strings(at relativePath: String) throws -> [String: String] {
        let content = try source(relativePath)
        var result: [String: String] = [:]
        for line in content.split(separator: "\n") {
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            guard trimmed.hasPrefix("\""), trimmed.contains("\" = \"") || trimmed.contains("\"=") else { continue }
            let parts = trimmed.split(separator: "\"", maxSplits: 3, omittingEmptySubsequences: false)
            guard parts.count >= 4 else { continue }
            let key = String(parts[1])
            var value = String(parts[3])
            if value.hasSuffix(";") { value.removeLast() }
            if value.hasSuffix("\"") { value.removeLast() }
            result[key] = value
        }
        return result
    }
}
