//
//  PointsSourceScanTests.swift
//  iovTests
//
//  Created by CR IOS-APP-DSN-CR-024 on 2026/12/06.
//

import XCTest
@testable import iov

/// TC-024-7：纪律扫描（无硬编码余额/任务区块、无 mock 成功实现、页面不比较错误码）。
final class PointsSourceScanTests: XCTestCase {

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

    private func pointsSources() throws -> [String] {
        let paths = [
            "iov/Data/Bean/PointsBean.swift",
            "iov/Domain/Points/PointsError.swift",
            "iov/Domain/Points/PointsServiceProtocol.swift",
            "iov/Domain/Points/RealPointsService.swift",
            "iov/Domain/Points/PointsPresenter.swift",
            "iov/Module/My/Sub/Points/MyPointsTypes.swift",
            "iov/Module/My/Sub/Points/Intent/MyPointsIntent.swift",
            "iov/Module/My/Sub/Points/Intent/MyPointsIntentProtocol.swift",
            "iov/Module/My/Sub/Points/Model/MyPointsModel.swift",
            "iov/Module/My/Sub/Points/Model/MyPointsModelProtocol.swift",
            "iov/Module/My/Sub/Points/Router/MyPointsRouter.swift",
            "iov/Module/My/Sub/Points/View/MyPointsView.swift",
            "iov/Module/My/Sub/Points/View/MyPointsView_Components.swift",
            "iov/Module/My/Sub/Points/View/MyPointsView+Build.swift",
            "iov/Module/My/Sub/PointsLedger/MyPointsLedgerTypes.swift",
            "iov/Module/My/Sub/PointsLedger/Intent/MyPointsLedgerIntent.swift",
            "iov/Module/My/Sub/PointsLedger/Intent/MyPointsLedgerIntentProtocol.swift",
            "iov/Module/My/Sub/PointsLedger/Model/MyPointsLedgerModel.swift",
            "iov/Module/My/Sub/PointsLedger/Model/MyPointsLedgerModelProtocol.swift",
            "iov/Module/My/Sub/PointsLedger/Router/MyPointsLedgerRouter.swift",
            "iov/Module/My/Sub/PointsLedger/View/MyPointsLedgerView.swift",
            "iov/Module/My/Sub/PointsLedger/View/MyPointsLedgerView+Build.swift"
        ]
        return try paths.map { try source($0) }
    }

    // MARK: - 无 mock 成功实现

    func testNoMockPointsServiceImplementation() throws {
        let sources = try pointsSources().joined(separator: "\n")

        XCTAssertFalse(sources.contains("MockPointsService"))
        XCTAssertFalse(sources.contains("FakePointsService"))
        XCTAssertTrue(sources.contains("final class RealPointsService"))
    }

    // MARK: - 硬编码余额 / 任务区块已删除

    func testHardcodedBalanceAndTaskBlockAreRemoved() throws {
        let view = try source("iov/Module/My/Sub/Points/View/MyPointsView.swift")

        XCTAssertFalse(view.contains("Text(\"57\")"), "不得保留硬编码余额 57")
        for text in ["积分任务", "分享内容", "首次阅读内容", "绑定微信", "去完成", "已完成"] {
            XCTAssertFalse(view.contains(text), "积分任务区块「\(text)」未删除")
        }
    }

    // MARK: - 页面不比较 / 不展示原始错误码

    func testViewsDoNotCompareOrDisplayRawErrorCodes() throws {
        let viewPaths = [
            "iov/Module/My/Sub/Points/View/MyPointsView.swift",
            "iov/Module/My/Sub/Points/View/MyPointsView_Components.swift",
            "iov/Module/My/Sub/PointsLedger/View/MyPointsLedgerView.swift"
        ]
        for path in viewPaths {
            let view = try source(path)
            XCTAssertFalse(view.contains("== \"107"), "\(path) 不得比较原始错误码")
            XCTAssertFalse(view.contains("case \"107"), "\(path) 不得匹配原始错误码")
            XCTAssertFalse(view.contains("Text(\"107"), "\(path) 不得展示原始错误码")
        }

        let intentPaths = [
            "iov/Module/My/Sub/Points/Intent/MyPointsIntent.swift",
            "iov/Module/My/Sub/PointsLedger/Intent/MyPointsLedgerIntent.swift"
        ]
        for path in intentPaths {
            let intent = try source(path)
            XCTAssertFalse(intent.contains("== \"107"), "\(path) 不得比较原始错误码")
            XCTAssertFalse(intent.contains("case \"107"), "\(path) 不得匹配原始错误码")
        }
    }

    // MARK: - 文案走本地化

    func testPointsViewsUseLocalizationKeys() throws {
        let view = try source("iov/Module/My/Sub/Points/View/MyPointsView.swift")

        XCTAssertFalse(view.contains("Text(\"我的积分\")"), "标题应走本地化 key")
        XCTAssertTrue(view.contains("titleLocal: \"my_points\""))
        XCTAssertTrue(view.contains("LocalizedStringKey(\"points_available\")"))
        XCTAssertTrue(view.contains("LocalizedStringKey(\"points_view_ledger\")"))
    }

    // MARK: - 401 走既有会话失效

    func testUnauthorizedUsesExistingSessionExpiryFlow() throws {
        let intent = try source("iov/Module/My/Sub/Points/Intent/MyPointsIntent.swift")
        let ledgerIntent = try source("iov/Module/My/Sub/PointsLedger/Intent/MyPointsLedgerIntent.swift")

        for text in [intent, ledgerIntent] {
            XCTAssertTrue(text.contains("sessionExpiryHandler"))
            XCTAssertTrue(text.contains("requiresLogin"))
        }
    }

    // MARK: - 「我的」页宫格接线（BUG：我的积分点击无响应）

    func testMyPageFeatureGridIsWiredToIntent() throws {
        let login = try source("iov/Module/My/Page/MyPage_Login.swift")
        let page = try source("iov/Module/My/Page/MyPage.swift")

        // 宫格项必须带 action，FeatureItem 必须真的包一层 Button
        XCTAssertTrue(login.contains("FeatureItem(icon: \"diamond\", labelKey: \"my_points\", action: tapPointsAction)"),
                      "我的积分宫格项未接线")
        XCTAssertTrue(login.contains("FeatureItem(icon: \"order\", labelKey: \"my_order\", action: tapOrderAction)"))
        XCTAssertTrue(login.contains("FeatureItem(icon: \"chargingPile\", labelKey: \"my_charging_pile\", action: tapChargingPileAction)"))
        XCTAssertTrue(login.contains("Button(action: action)"),
                      "FeatureItem 必须是可点击 Button，不能只是静态 VStack")

        // 页面必须把点击回调接到 MyIntent
        XCTAssertTrue(page.contains("tapPointsAction: { intent.onTapMyPoints() }"),
                      "我的积分回调未接到 intent")
        XCTAssertTrue(page.contains("tapOrderAction: { intent.onTapMyOrder() }"))
        XCTAssertTrue(page.contains("tapChargingPileAction: { intent.onTapChargingPile() }"))
    }
}
