//
//  CommunityNativeRouteDispatchTests.swift
//  iovTests
//
//  Created by CR IOS-APP-DSN-CR-029 on 2026/12/10.
//

import Combine
import XCTest
@testable import iov

/// TC-029-2 / TC-029-3：NATIVE `marketing.index` 目标解析与三个 Router 的屏幕分发回归。
final class CommunityNativeRouteDispatchTests: XCTestCase {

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

    private func slice(_ text: String, from start: String, to end: String) -> String {
        guard let startRange = text.range(of: start),
              let endRange = text.range(of: end, range: startRange.upperBound..<text.endIndex) else {
            XCTFail("未找到切片标记：\(start) .. \(end)")
            return ""
        }
        return String(text[startRange.lowerBound..<endRange.lowerBound])
    }

    /// 去除全部空白（含换行），用于忽略缩进差异的结构断言
    private func compact(_ text: String) -> String {
        return text.components(separatedBy: .whitespacesAndNewlines).joined()
    }

    // MARK: - 目标解析（production 注册表）

    func testProductionRegistryResolvesMarketingIndexCaseInsensitively() {
        let resolver = ExploreTargetResolver()
        XCTAssertEqual(resolver.resolve(.native(routeCode: "marketing.index", params: [:])),
                       .success(.native(.marketingIndex)))
        XCTAssertEqual(resolver.resolve(.native(routeCode: "Marketing.Index", params: [:])),
                       .success(.native(.marketingIndex)))
    }

    func testMarketingIndexRejectsParametersAndUnregisteredRoutes() {
        let resolver = ExploreTargetResolver()
        XCTAssertEqual(resolver.resolve(.native(routeCode: "marketing.index", params: ["orderNo": "O1"])),
                       .failure(.invalidNativeParameters))
        XCTAssertEqual(resolver.resolve(.native(routeCode: "marketing.detail", params: [:])),
                       .failure(.unsupportedNativeRoute))
        XCTAssertEqual(resolver.resolve(.native(routeCode: "  ", params: [:])),
                       .failure(.unsupportedNativeRoute))
    }

    // MARK: - Model → Router 屏幕分发

    func testCommunityModelRoutesMarketingIndexToNativeMarketingIndexScreen() {
        let model = CommunityModel()
        var routes: [CommunityRouter.ScreenType] = []
        let cancellable = model.routerSubject.screen.sink { routes.append($0) }

        model.routeToNative(.marketingIndex)

        XCTAssertEqual(routes.count, 1)
        guard case .nativeMarketingIndex = routes[0] else {
            return XCTFail("expected CommunityRouter .nativeMarketingIndex")
        }
        withExtendedLifetime(cancellable) {}
    }

    func testCommunityCardModelRoutesMarketingIndexToNativeMarketingIndexScreen() {
        let model = CommunityCardModel()
        var routes: [CommunityCardRouter.ScreenType] = []
        let cancellable = model.routerSubject.screen.sink { routes.append($0) }

        model.routeToNative(.marketingIndex)

        XCTAssertEqual(routes.count, 1)
        guard case .nativeMarketingIndex = routes[0] else {
            return XCTFail("expected CommunityCardRouter .nativeMarketingIndex")
        }
        withExtendedLifetime(cancellable) {}
    }

    func testCommunityArticleModelRoutesMarketingIndexToNativeMarketingIndexScreen() {
        let model = CommunityArticleModel()
        var routes: [CommunityArticleRouter.ScreenType] = []
        let cancellable = model.routerSubject.screen.sink { routes.append($0) }

        model.routeToNative(.marketingIndex)

        XCTAssertEqual(routes.count, 1)
        guard case .nativeMarketingIndex = routes[0] else {
            return XCTFail("expected CommunityArticleRouter .nativeMarketingIndex")
        }
        withExtendedLifetime(cancellable) {}
    }

    func testExistingOrderDetailDispatchIsUnchanged() {
        let model = CommunityModel()
        var routes: [CommunityRouter.ScreenType] = []
        let cancellable = model.routerSubject.screen.sink { routes.append($0) }

        model.routeToNative(.orderDetail(orderNo: "VSO-1"))

        XCTAssertEqual(routes.count, 1)
        guard case let .nativeOrderDetail(orderNo) = routes[0] else {
            return XCTFail("expected CommunityRouter .nativeOrderDetail")
        }
        XCTAssertEqual(orderNo, "VSO-1")
        withExtendedLifetime(cancellable) {}
    }

    // MARK: - 端到端：目标视图态 → production 解析 → 意图 → 路由屏幕

    func testIntentRoutesProductionMarketingIndexTargetToRouterScreen() {
        let model = CommunityModel()
        var routes: [CommunityRouter.ScreenType] = []
        let cancellable = model.routerSubject.screen.sink { routes.append($0) }
        let intent = CommunityIntent(model: model, service: FakeExploreService())

        intent.onTapItem(target: .native(routeCode: "marketing.index", params: [:]))

        XCTAssertEqual(routes.count, 1, "marketing.index 目标必须命中并产出唯一路由")
        guard case .nativeMarketingIndex = routes[0] else {
            return XCTFail("expected CommunityRouter .nativeMarketingIndex")
        }
        XCTAssertNil(model.presentationError, "命中不得产生不可用提示")
        withExtendedLifetime(cancellable) {}
    }

    func testIntentReportsInvalidTargetForMarketingIndexWithParameters() {
        let model = CommunityModel()
        var routes: [CommunityRouter.ScreenType] = []
        let cancellable = model.routerSubject.screen.sink { routes.append($0) }
        let intent = CommunityIntent(model: model, service: FakeExploreService())

        intent.onTapItem(target: .native(routeCode: "marketing.index", params: ["orderNo": "O1"]))

        XCTAssertTrue(routes.isEmpty)
        XCTAssertEqual(model.presentationError, .target(.invalidTarget))
        withExtendedLifetime(cancellable) {}
    }

    // MARK: - 源码级分发纪律

    func testRoutersRenderMarketingIndexPageForNativeMarketingIndex() throws {
        let routers: [(String, String)] = [
            ("iov/Module/Community/Router/CommunityRouter.swift", "CommunityRouter"),
            ("iov/Module/Community/Sub/Card/Router/CommunityCardRouter.swift", "CommunityCardRouter"),
            ("iov/Module/Community/Sub/Article/Router/CommunityArticleRouter.swift", "CommunityArticleRouter")
        ]
        for (path, name) in routers {
            let text = try source(path)
            XCTAssertTrue(text.contains("case nativeMarketingIndex"), "\(name) 必须声明 .nativeMarketingIndex")
            XCTAssertTrue(compact(text).contains("case.nativeMarketingIndex:MarketingIndexPage.build()"),
                          "\(name) 必须以购车首页（MarketingIndexPage）承载该屏幕")

            // .nativeMarketingIndex 必须登记为 push（navigationLink）语义
            let routeTypeBlock = slice(text, from: "var routeType", to: "func makeScreen")
            XCTAssertTrue(routeTypeBlock.contains(".nativeMarketingIndex"), "\(name) routeType 必须覆盖新分支")
            XCTAssertTrue(routeTypeBlock.contains("return .navigationLink"), "\(name) 新分支必须是 navigationLink")
        }
    }

    func testMarketingIndexRouteStaysParameterlessAndTabbess() throws {
        let registry = try source("iov/Domain/Explore/ExploreNativeRouteRegistry.swift")
        XCTAssertTrue(registry.contains("routeCode: \"marketing.index\""))
        XCTAssertTrue(compact(registry).contains("allowedParamKeys:[]"), "marketing.index 不得接受任何参数")
        // 跳转只 push 一层，不改变全局 Tab 选中
        for path in ["iov/Module/Community/Router/CommunityRouter.swift",
                     "iov/Module/Community/Sub/Card/Router/CommunityCardRouter.swift",
                     "iov/Module/Community/Sub/Article/Router/CommunityArticleRouter.swift"] {
            XCTAssertFalse(try source(path).contains("selectedTab"), "\(path) 不得改写全局 Tab")
        }
    }
}
