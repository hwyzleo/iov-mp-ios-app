//
//  MallSourceScanTests.swift
//  iovTests
//
//  Created by CR IOS-APP-DSN-CR-018 on 2026/12/03.
//

import XCTest
@testable import iov

/// TC-018-12：旧 mock 商城链路删除、契约常量、金额口径与本地化 key 的源码级反证。
final class MallSourceScanTests: XCTestCase {

    /// `#filePath` = <repo>/iov/iovTests/Unit/*.swift，三级上跳后为含 `iov.xcodeproj` 的工程目录
    private var projectRoot: URL {
        URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent() // Unit
            .deletingLastPathComponent() // iovTests
            .deletingLastPathComponent() // <repo>/iov
    }

    private var appSourceRoot: URL { projectRoot.appendingPathComponent("iov") }
    private var mallSourceRoot: URL { appSourceRoot.appendingPathComponent("Module/Mall") }
    private var mallDomainRoot: URL { appSourceRoot.appendingPathComponent("Domain/Mall") }

    func testLegacyMockMallChainIsRemoved() {
        let sources = swiftSources(under: appSourceRoot)
        let legacySymbols = [
            "mockMallIndex",
            "mockProductOrder",
            "getMallIndex(",
            "buyProductConfirm(",
            "struct MallIndex",
            "struct MallZone",
            "struct ProductOrder"
        ]
        for symbol in legacySymbols {
            XCTAssertFalse(sources.contains(where: { $0.value.contains(symbol) }),
                           "legacy mall symbol still present: \(symbol)")
        }
    }

    func testMallBasePathAndEndpointsStayOnMobileContract() {
        guard let api = read(appSourceRoot.appendingPathComponent("Data/Http/API/MallAPI.swift")) else {
            return XCTFail("MallAPI.swift not found")
        }
        XCTAssertTrue(api.contains("static let mallBasePath = \"/api/mobile/mall/v1\""))
        XCTAssertTrue(api.contains("/cart/items"))
        XCTAssertTrue(api.contains("/addresses/"))
        XCTAssertTrue(api.contains("/action/pay"))
        XCTAssertTrue(api.contains("/recommend/products"))
        // 旧商城接口曾错误指向账户信息接口，必须已彻底移除
        XCTAssertFalse(api.contains("getMallIndex"))
    }

    func testMallViewsNeverFormatMoneyThemselves() {
        // 页面层不得自行拼接货币符号或做金额运算；金额换算只在 `MallMoney` 一处实现
        for (path, content) in swiftSources(under: mallSourceRoot) {
            XCTAssertFalse(content.contains("￥"), "hardcoded currency symbol in \(path)")
            XCTAssertFalse(content.contains("price * "), "manual price math in \(path)")
        }
        for (path, content) in swiftSources(under: mallDomainRoot) {
            XCTAssertFalse(content.contains("￥"), "hardcoded currency symbol in \(path)")
        }
        guard let money = read(mallDomainRoot.appendingPathComponent("MallMoney.swift")) else {
            return XCTFail("MallMoney.swift not found")
        }
        XCTAssertTrue(money.contains("Decimal(fen) / 100"))
    }

    func testMallProductsAreNotMocked() {
        let sources = swiftSources(under: appSourceRoot)
        XCTAssertFalse(sources.contains(where: { $0.value.contains("MockMallService") }))
        XCTAssertFalse(sources.contains(where: { $0.value.contains("isMock") && $0.key.contains("Mall") }))
    }

    /// TC-018-13：首页子视图必须用 `@ObservedObject` 观察 `MallModel`。
    /// 只传不可观察的协议引用时，SwiftUI 会判定子视图入参未变化而跳过 body 重算，
    /// 表现就是「只剩频道标签、内容区永远空白」（banners / topics / 商品都没渲染）。
    func testMallHomeChildViewsObserveModel() {
        let pages = ["MallPage_Recommend.swift", "MallPage_Category.swift", "MallPage_Products.swift"]
        for name in pages {
            guard let content = read(mallSourceRoot.appendingPathComponent("Page").appendingPathComponent(name)) else {
                return XCTFail("\(name) not found")
            }
            XCTAssertTrue(content.contains("@ObservedObject var model: MallModel"),
                          "\(name) must observe MallModel to stay reactive")
            XCTAssertTrue(content.contains("private var state: MallModelStateProtocol { model }"),
                          "\(name) must derive state from the observed model")
        }
        guard let page = read(mallSourceRoot.appendingPathComponent("Page/MallPage.swift")) else {
            return XCTFail("MallPage.swift not found")
        }
        XCTAssertTrue(page.contains("MviContainer<MallIntentProtocol, MallModel>"),
                      "MallPage must keep the concrete MallModel to hand to child views")
        XCTAssertTrue(page.contains("MallPage.Recommend(model: model, intent: intent)"))
        XCTAssertTrue(page.contains("MallPage.Category(model: model, intent: intent)"))
        XCTAssertTrue(page.contains("MallPage.Products(model: model, intent: intent)"))
    }

    /// TC-018-14：自带 `TopBackTitleBar` 的商城页面必须隐藏系统导航栏。
    /// 否则推入导航栈后，系统返回按钮会和自绘返回栏叠在一起（页顶两个返回按钮）。
    func testMallPagesWithCustomBackBarHideSystemNavigationBar() {
        var checked = 0
        for (path, content) in swiftSources(under: mallSourceRoot) where content.contains("TopBackTitleBar(") {
            checked += 1
            XCTAssertTrue(content.contains(".navigationBarHidden(true)"),
                          "\(path) 用了 TopBackTitleBar 但没有 .navigationBarHidden(true)")
        }
        XCTAssertGreaterThan(checked, 0, "未扫到任何自绘返回栏页面，扫描路径可能不对")
    }

    func testPersonalCenterWiresMallOrdersReadOnly() {
        guard let myOrder = read(projectRoot.appendingPathComponent("iov/Module/My/Sub/Order/View/MyOrderView.swift")) else {
            return XCTFail("MyOrderView.swift not found")
        }
        XCTAssertTrue(myOrder.contains(".mall(.orders)"), "商品订单必须经统一路由进入商城订单列表")
        XCTAssertTrue(myOrder.contains("RealMallService().orders("))
        XCTAssertFalse(myOrder.contains("mallOrderCount = 1"), "count must not be faked")
    }

    func testMallLocalizationKeysExistInBothLanguages() {
        let zh = localizationKeys(projectRoot.appendingPathComponent("zh-Hans.lproj/Localizable.strings"))
        let en = localizationKeys(projectRoot.appendingPathComponent("en.lproj/Localizable.strings"))
        XCTAssertFalse(zh.isEmpty)
        XCTAssertEqual(zh, en, "zh-Hans / en key sets must stay identical")

        let required = MallFailure.allMessageKeys + MallProductSort.allCases.map(\.titleKey) + [
            "mall_order_status_pending_payment", "mall_order_status_paid", "mall_order_status_finished",
            "mall_order_status_cancelled", "mall_order_status_unknown",
            "mall_cart", "mall_orders", "mall_add_to_cart", "mall_buy_now", "mall_checkout",
            "mall_addresses", "mall_address_province", "mall_address_city", "mall_address_district"
        ]
        for key in required {
            XCTAssertTrue(zh.contains(key), "missing localization key: \(key)")
        }
    }

    // MARK: - 工具

    private func swiftSources(under root: URL) -> [String: String] {
        var result: [String: String] = [:]
        guard let enumerator = FileManager.default.enumerator(at: root,
                                                             includingPropertiesForKeys: nil) else {
            return result
        }
        for case let url as URL in enumerator where url.pathExtension == "swift" {
            if let content = read(url) {
                result[url.path] = content
            }
        }
        return result
    }

    private func read(_ url: URL) -> String? {
        return try? String(contentsOf: url, encoding: .utf8)
    }

    private func localizationKeys(_ url: URL) -> Set<String> {
        guard let content = read(url) else { return [] }
        var keys: Set<String> = []
        for line in content.split(separator: "\n") {
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            guard trimmed.hasPrefix("\""), trimmed.contains("\" = \"") else { continue }
            let parts = trimmed.split(separator: "\"", maxSplits: 3, omittingEmptySubsequences: false)
            guard parts.count >= 4 else { continue }
            keys.insert(String(parts[1]))
        }
        return keys
    }
}

private extension MallFailure {
    static var allMessageKeys: [String] {
        return [
            MallFailure.unauthenticated,
            .invalidArgument(nil),
            .contentUnavailable,
            .cartItemNotFound,
            .orderNotFound,
            .productOffSale,
            .orderStateConflict,
            .versionConflict,
            .orderNoGenerationFailed,
            .temporarilyUnavailable,
            .categoryUnavailable,
            .addressNotFound,
            .addressConflict,
            .network,
            .invalidResponse,
            .other(code: "", message: nil)
        ].map(\.messageKey)
    }
}
