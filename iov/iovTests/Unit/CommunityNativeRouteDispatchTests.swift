//
//  CommunityNativeRouteDispatchTests.swift
//  iovTests
//
//  Created by CR IOS-APP-DSN-CR-029 on 2026/12/10.
//

import XCTest
@testable import iov

/// TC-029-2 / TC-029-3：NATIVE `marketing.index` 目标解析与三个 Model 的路由分发回归。
/// 统一路由后，路由事实落在 `AppRouter.shared.routeStack`，不再订阅各模块 `routerSubject`。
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

    private func compact(_ text: String) -> String {
        return text.components(separatedBy: .whitespacesAndNewlines).joined()
    }

    override func setUp() {
        super.setUp()
        AppRouter.shared.popToRoot()
    }

    override func tearDown() {
        AppRouter.shared.popToRoot()
        super.tearDown()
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

    // MARK: - Model → AppRouter 分发

    func testCommunityModelRoutesMarketingIndexToMarketingRoute() {
        let model = CommunityModel()
        model.routeToNative(.marketingIndex)
        XCTAssertEqual(AppRouter.shared.routeStack, [.marketing(.index)])
    }

    func testCommunityCardModelRoutesMarketingIndexToMarketingRoute() {
        let model = CommunityCardModel()
        model.routeToNative(.marketingIndex)
        XCTAssertEqual(AppRouter.shared.routeStack, [.marketing(.index)])
    }

    func testCommunityArticleModelRoutesMarketingIndexToMarketingRoute() {
        let model = CommunityArticleModel()
        model.routeToNative(.marketingIndex)
        XCTAssertEqual(AppRouter.shared.routeStack, [.marketing(.index)])
    }

    func testExistingOrderDetailDispatchIsUnchanged() {
        let model = CommunityModel()
        model.routeToNative(.orderDetail(orderNo: "VSO-1"))
        XCTAssertEqual(AppRouter.shared.routeStack, [.marketing(.orderDetail(orderNo: "VSO-1"))])
    }

    // MARK: - 探索域 NATIVE `marketing.testdrive.appointment.create`（CR-047）

    func testProductionRegistryResolvesTestDriveCreateTarget() {
        let resolver = ExploreTargetResolver()
        XCTAssertEqual(resolver.resolve(.native(routeCode: "marketing.testdrive.appointment.create", params: [:])),
                       .success(.native(.testDriveAppointmentCreate)))
        XCTAssertEqual(resolver.resolve(.native(routeCode: "  MARKETING.TESTDRIVE.APPOINTMENT.CREATE ", params: [:])),
                       .success(.native(.testDriveAppointmentCreate)))
        XCTAssertEqual(resolver.resolve(.native(routeCode: "marketing.testdrive.appointment.create", params: ["k": "v"])),
                       .failure(.invalidNativeParameters))
        XCTAssertEqual(resolver.resolve(.native(routeCode: "marketing.testdrive.appointment", params: [:])),
                       .failure(.invalidNativeParameters))
    }

    func testCommunityModelsRouteTestDriveCreateWithoutEntryLoginGate() {
        AppRouter.shared.popToRoot()
        CommunityModel().routeToNative(.testDriveAppointmentCreate)
        XCTAssertEqual(AppRouter.shared.routeStack, [.my(.testDriveAppointmentCreate)],
                       "探索页入口层直接 push 表单路由，不做登录拦截")

        AppRouter.shared.popToRoot()
        CommunityCardModel().routeToNative(.testDriveAppointmentCreate)
        XCTAssertEqual(AppRouter.shared.routeStack, [.my(.testDriveAppointmentCreate)],
                       "卡片入口层直接 push 表单路由，不做登录拦截")

        AppRouter.shared.popToRoot()
        CommunityArticleModel().routeToNative(.testDriveAppointmentCreate)
        XCTAssertEqual(AppRouter.shared.routeStack, [.my(.testDriveAppointmentCreate)],
                       "文章入口层直接 push 表单路由，不做登录拦截")
    }

    func testIntentRoutesProductionTestDriveCreateTargetToFormRoute() {
        let model = CommunityModel()
        let intent = CommunityIntent(model: model, service: FakeExploreService())

        intent.onTapItem(target: .native(routeCode: "marketing.testdrive.appointment.create", params: [:]))

        XCTAssertEqual(AppRouter.shared.routeStack, [.my(.testDriveAppointmentCreate)])
        XCTAssertNil(model.presentationError)
    }

    // MARK: - 端到端：目标视图态 → production 解析 → 意图 → 路由

    func testIntentRoutesProductionMarketingIndexTargetToRouterScreen() {
        let model = CommunityModel()
        let intent = CommunityIntent(model: model, service: FakeExploreService())

        intent.onTapItem(target: .native(routeCode: "marketing.index", params: [:]))

        XCTAssertEqual(AppRouter.shared.routeStack, [.marketing(.index)],
                       "marketing.index 目标必须命中并产出唯一路由")
        XCTAssertNil(model.presentationError, "命中不得产生不可用提示")
    }

    func testIntentReportsInvalidTargetForMarketingIndexWithParameters() {
        let model = CommunityModel()
        let intent = CommunityIntent(model: model, service: FakeExploreService())

        intent.onTapItem(target: .native(routeCode: "marketing.index", params: ["orderNo": "O1"]))

        XCTAssertTrue(AppRouter.shared.routeStack.isEmpty)
        XCTAssertEqual(model.presentationError, .target(.invalidTarget))
    }

    // MARK: - 源码级分发纪律（统一路由后指向 Route 枚举 + ContentView）

    func testContentViewRendersMarketingIndexPageForMarketingIndexRoute() throws {
        let contentView = try source("iov/ContentView.swift")
        // marketing.index 目标必须落地为 MarketingIndexPage（购车首页）
        XCTAssertTrue(compact(contentView).contains("case.index:MarketingIndexPage.build()"),
                      "ContentView 必须以购车首页承载 .marketing(.index)")
    }

    func testCommunityModelsPushMarketingIndexWithoutParameters() throws {
        for path in ["iov/Module/Community/Model/CommunityModel.swift",
                     "iov/Module/Community/Sub/Card/Model/CommunityCardModel.swift",
                     "iov/Module/Community/Sub/Article/Model/CommunityArticleModel.swift"] {
            let text = compact(try source(path))
            XCTAssertTrue(text.contains("AppNativeRouteRegistry.production.appRoute(for:destination)"),
                          "\(path) 的 routeToNative 必须走全局 NATIVE 路由表")
            XCTAssertTrue(text.contains("AppRouter.shared.push(route)"),
                          "\(path) 必须按统一解析结果 push 路由")
        }
    }

    func testMarketingIndexRouteStaysParameterlessAndTabbess() throws {
        let registry = try source("iov/Base/Router/AppNativeRouteRegistry.swift")
        XCTAssertTrue(registry.contains("marketingIndexRouteCode = \"marketing.index\""))
        XCTAssertTrue(compact(registry).contains("routeCode:marketingIndexRouteCode,allowedParamKeys:[]"),
                      "marketing.index 不得接受任何参数")
        // 跳转只 push 一层，不改变全局 Tab 选中
        for path in ["iov/Module/Community/Model/CommunityModel.swift",
                     "iov/Module/Community/Sub/Card/Model/CommunityCardModel.swift",
                     "iov/Module/Community/Sub/Article/Model/CommunityArticleModel.swift"] {
            XCTAssertFalse(try source(path).contains("selectedTab"), "\(path) 不得改写全局 Tab")
        }
    }

    func testCommunityModelsPushTestDriveCreateRoute() throws {
        for path in ["iov/Module/Community/Model/CommunityModel.swift",
                     "iov/Module/Community/Sub/Card/Model/CommunityCardModel.swift",
                     "iov/Module/Community/Sub/Article/Model/CommunityArticleModel.swift"] {
            let text = compact(try source(path))
            XCTAssertTrue(text.contains("AppNativeRouteRegistry.production.appRoute(for:destination)"),
                          "\(path) 的 routeToNative 必须走全局 NATIVE 路由表")
        }
        let registry = compact(try source("iov/Base/Router/AppNativeRouteRegistry.swift"))
        XCTAssertTrue(registry.contains("testDriveAppointmentCreateRouteCode=\"marketing.testdrive.appointment.create\""))
        XCTAssertTrue(registry.contains("routeCode:testDriveAppointmentCreateRouteCode,allowedParamKeys:[])") &&
                      registry.contains(".testDriveAppointmentCreate"),
                      "新路由必须登记且不接受参数")
    }

    func testCommunitySearchIntentDoesNotHandleNativeTargets() throws {
        let searchIntent = try source("iov/Module/Community/Sub/Search/Intent/CommunitySearchIntent.swift")
        XCTAssertFalse(searchIntent.contains("testDriveAppointmentCreate"),
                       "CommunitySearchIntent 不在本次范围")
    }
}
