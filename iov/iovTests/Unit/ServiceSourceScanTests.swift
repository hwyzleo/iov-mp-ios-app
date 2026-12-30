//
//  ServiceSourceScanTests.swift
//  iovTests
//
//  Created by CR IOS-APP-DSN-CR-044 on 2026/12/25.
//

import XCTest
@testable import iov

/// CR-044：源码级反证——假数据移除、无空按钮、无 SF Symbol 配置下发、无 mock 成功实现、双语 key 对称。
final class ServiceSourceScanTests: XCTestCase {

    private static let projectRoot: URL = {
        URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent() // Unit
            .deletingLastPathComponent() // iovTests
            .deletingLastPathComponent() // <repo>/iov
    }()

    private static let appSourceRoot = projectRoot.appendingPathComponent("iov")

    private func swiftSources(under root: URL) throws -> [String: String] {
        var result: [String: String] = [:]
        guard let enumerator = FileManager.default.enumerator(at: root, includingPropertiesForKeys: nil) else {
            XCTFail("无法枚举源码目录: \(root.path)")
            return result
        }
        for case let url as URL in enumerator where url.pathExtension == "swift" {
            result[url.path] = try String(contentsOf: url, encoding: .utf8)
        }
        return result
    }

    private func read(_ url: URL) throws -> String {
        return try String(contentsOf: url, encoding: .utf8)
    }

    private func localizationKeys(_ relativePath: String) throws -> Set<String> {
        let content = try read(Self.projectRoot.appendingPathComponent(relativePath))
        var keys = Set<String>()
        for line in content.split(separator: "\n") {
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            guard trimmed.hasPrefix("\""), trimmed.contains("\" = \"" ) else { continue }
            let parts = trimmed.split(separator: "\"", maxSplits: 3, omittingEmptySubsequences: false)
            if parts.count >= 4 { keys.insert(String(parts[1])) }
        }
        return keys
    }

    // MARK: - 假数据 / 旧硬编码原型彻底移除

    func testNoFakeBusinessDataOrLegacyServicePrototypeRemains() throws {
        let forbidden = [
            "特来电", "上海静安", "南京西路1266号", "1.2 km", "闲 8", "忙 4",
            "\"1.25\"", "24 个充电站", "共有 128 家", "开源汽车上海虹桥维修中心",
            "申昆路1500号", "3.5 km", "ibb.co", "立即预约", "预约逻辑",
            "energy_service", "after_sales_service", "distance_from_car",
            "price_unit_per_kwh", "nearest_service_outpost", "book_now"
        ]
        for (path, content) in try swiftSources(under: Self.appSourceRoot) {
            for token in forbidden {
                XCTAssertFalse(content.contains(token), "源码残留假数据 / 旧原型内容 \(token) @ \(path)")
            }
        }

        let en = try read(Self.projectRoot.appendingPathComponent("en.lproj/Localizable.strings"))
        let zh = try read(Self.projectRoot.appendingPathComponent("zh-Hans.lproj/Localizable.strings"))
        for token in forbidden where !token.contains("\"") {
            XCTAssertFalse(en.contains("\"\(token)\""), "en 文案残留旧 key/假数据: \(token)")
            XCTAssertFalse(zh.contains("\"\(token)\""), "zh 文案残留旧 key/假数据: \(token)")
        }
    }

    func testServicePageHasNoEmptyButtons() throws {
        let page = try read(Self.appSourceRoot.appendingPathComponent("Module/Service/Page/ServicePage.swift"))
        XCTAssertFalse(page.contains("Button(action: {})"))
        XCTAssertFalse(page.contains("Button(action: { })"))
        XCTAssertFalse(page.contains("/* 预约逻辑 */"))
        XCTAssertTrue(page.contains("ServiceComponentView"), "服务页必须动态渲染组件")
        XCTAssertTrue(page.contains("ServiceDefaultConfig") == false, "页面不得硬编码默认配置内容")
        XCTAssertTrue(page.contains("refreshable"), "服务页需支持下拉刷新")
    }

    // MARK: - SF Symbol 名不得作为配置下发

    func testSFColorSymbolNamesAreNotUsedAsConfigurationValues() throws {
        let symbols = ["car.fill", "antenna.radiowaves.left.and.right", "lifepreserver.fill",
                       "square.and.pencil", "calendar.badge.plus", "car.side.front.open.fill",
                       "exclamationmark.shield", "doc.text.below.ecg", "book.closed.fill",
                       "shield.righthalf.filled", "lightbulb.fill", "info.circle.fill"]
        let config = try read(Self.appSourceRoot.appendingPathComponent("Domain/Service/ServiceDefaultConfig.swift"))
        let bean = try read(Self.appSourceRoot.appendingPathComponent("Data/Bean/ServiceBean.swift"))
        let api = try read(Self.appSourceRoot.appendingPathComponent("Data/Http/API/ServiceAPI.swift"))
        for symbol in symbols {
            XCTAssertFalse(config.contains(symbol), "默认配置不得包含 SF Symbol 名: \(symbol)")
            XCTAssertFalse(bean.contains(symbol), "DTO 不得包含 SF Symbol 名: \(symbol)")
            XCTAssertFalse(api.contains(symbol), "API 不得包含 SF Symbol 名: \(symbol)")
        }
        XCTAssertTrue(config.contains(".resourceKey"), "默认配置图标必须走白名单资源 key")
        for key in ServiceIconCatalog.whitelistedResourceKeys {
            XCTAssertTrue(config.contains(key), "默认配置缺少白名单入口 key: \(key)")
        }
    }

    // MARK: - 定向上下文不伪造 / 请求不含越权字段

    func testServiceAPICarriesNoClientForgedTargetingContext() throws {
        let api = try read(Self.appSourceRoot.appendingPathComponent("Data/Http/API/ServiceAPI.swift"))
        let forbidden = ["ownerId", "boundVehicle", "vehicleId", "vin", "modelCode",
                         "regionCode", "abBucket", "bucket", "userId", "accountId",
                         "X-Account-Id", "X-User-Id", "X-Vehicle-Id"]
        for token in forbidden {
            XCTAssertFalse(api.contains(token), "ServiceAPI 不得客户端伪造定向上下文: \(token)")
        }
        XCTAssertTrue(api.contains("parameters: Parameters { [:] }"), "服务页 GET 不得携带查询/定向参数")
    }

    // MARK: - 无 mock 成功实现

    func testNoMockSuccessServiceImplementationInServiceDomain() throws {
        let domainRoot = Self.appSourceRoot.appendingPathComponent("Domain/Service")
        let sources = try swiftSources(under: domainRoot)
        XCTAssertFalse(sources.isEmpty)
        for (path, content) in sources {
            XCTAssertFalse(content.contains("class Mock"), "禁止 mock 成功实现: \(path)")
            XCTAssertFalse(content.contains("struct Mock"), "禁止 mock 成功实现: \(path)")
            XCTAssertFalse(content.contains("MockServiceService"), "禁止 mock 成功实现: \(path)")
            XCTAssertFalse(content.contains("isMock"), "服务域不得依赖 isMock: \(path)")
        }
        XCTAssertTrue(sources.keys.contains { $0.hasSuffix("RealServiceService.swift") })
        XCTAssertTrue(sources.keys.contains { $0.hasSuffix("ServiceServiceProtocol.swift") })
    }

    // MARK: - 本地化 key（中英对称 + 必需/已删）

    func testServiceLocalizationKeysExistInBothLanguagesAndOldFakeKeysRemoved() throws {
        let zh = try localizationKeys("zh-Hans.lproj/Localizable.strings")
        let en = try localizationKeys("en.lproj/Localizable.strings")
        XCTAssertEqual(zh, en, "中英文 key 集合必须完全一致")

        let required = [
            "convenient_service", "vehicle_service", "vehicle_tools",
            "pick_up_and_drop_off", "data_service", "roadside_assistance", "edit",
            "service_booking", "pick_up_service", "vehicle_damage_report",
            "maintenance_report", "user_manual", "warranty_policy",
            "indicator_lights_explanation", "about_vehicle",
            "service_coming_soon", "service_empty", "service_retry",
            "service_load_failed", "service_refresh_failed", "service_target_unavailable",
            "service_error_invalid_argument", "service_error_page_unavailable",
            "service_error_conflict", "service_error_unavailable",
            "service_error_unauthorized", "service_error_invalid_response",
            "service_error_network", "service_error_unknown",
            "service_notice_title", "service_notice_body",
            "service_after_sales_title",
            "service_after_sales_booking", "service_after_sales_paused",
            "service_after_sales_more", "service_after_sales_empty",
            "service_after_sales_error", "service_after_sales_login_required",
            "service_after_sales_unbound", "service_after_sales_location_unauthorized",
            "service_after_sales_location_unavailable", "service_after_sales_location_last_known",
            "service_after_sales_target_unavailable", "service_after_sales_store_title",
            "service_after_sales_store_list_title", "service_after_sales_booking_title",
            "service_after_sales_booking_placeholder", "service_after_sales_business_hours",
            "service_after_sales_capabilities", "service_after_sales_not_found",
            "service_after_sales_retry", "service_after_sales_distance_unknown"
        ]
        for key in required {
            XCTAssertTrue(zh.contains(key), "zh 缺少 key: \(key)")
            XCTAssertTrue(en.contains(key), "en 缺少 key: \(key)")
        }
        for key in ["pick_up_and_drop_off", "pick_up_service", "service_notice_title", "service_notice_body"] {
            XCTAssertTrue(zh.contains(key), "CMS 默认文案 key 必须存在于 zh: \(key)")
            XCTAssertTrue(en.contains(key), "CMS 默认文案 key 必须存在于 en: \(key)")
        }
        let zhText = try read(Self.projectRoot.appendingPathComponent("zh-Hans.lproj/Localizable.strings"))
        let enText = try read(Self.projectRoot.appendingPathComponent("en.lproj/Localizable.strings"))
        XCTAssertTrue(zhText.contains("\"service_after_sales_title\" = \"售后服务\";"),
                      "zh service_after_sales_title 文案应为「售后服务」")
        XCTAssertTrue(enText.contains("\"service_after_sales_title\" = \"After-Sales Service\";"),
                      "en service_after_sales_title 文案应为 After-Sales Service")
        let removed = ["energy_service", "after_sales_service", "distance_from_car",
                       "price_unit_per_kwh", "nearest_service_outpost", "book_now"]
        for key in removed {
            XCTAssertFalse(zh.contains(key), "zh 仍残留假数据 key: \(key)")
            XCTAssertFalse(en.contains(key), "en 仍残留假数据 key: \(key)")
        }
    }
    // MARK: - 售后服务组件源码纪律（IOS-APP-DSN-CR-048）

    func testAfterSalesSourceHasNoFakeDataOrMockSuccessAndUsesRealAPI() throws {
        let api = try read(Self.appSourceRoot.appendingPathComponent("Data/Http/API/AfterSalesAPI.swift"))
        XCTAssertTrue(api.contains("/api/mobile/service-network/v1"))
        XCTAssertTrue(api.contains("radiusMeters"))
        XCTAssertFalse(api.contains("radiusKm"), "AFS list 不得做能源 km 换算")
        XCTAssertTrue(api.contains("APIPath.encodePathSegment"))

        let service = try read(Self.appSourceRoot.appendingPathComponent("Domain/Service/ServiceAfterSalesService.swift"))
        XCTAssertTrue(service.contains("protocol ServiceAfterSalesServiceProtocol"))
        XCTAssertTrue(service.contains("final class RealServiceAfterSalesService"))
        XCTAssertTrue(service.contains("RemoteControlAPI"))
        XCTAssertTrue(service.contains("AfterSalesAPI"))
        XCTAssertTrue(service.contains("ServiceEnergyLocationPolicy.resolve"), "位置策略必须复用现有实现")
        XCTAssertFalse(service.contains("CLLocationManager"), "不得另起定位权限请求")
        XCTAssertFalse(service.contains("MockService"), "不得提供 mock 成功实现")
        XCTAssertFalse(service.contains("isMock"))

        let bookingPage = try read(Self.appSourceRoot.appendingPathComponent("Module/Service/Sub/AfterSales/View/ServiceAfterSalesBookingPage.swift"))
        XCTAssertTrue(bookingPage.contains("service_after_sales_booking_placeholder"))
        XCTAssertFalse(bookingPage.contains("立即预约"))
        XCTAssertFalse(bookingPage.contains("预约逻辑"))
        XCTAssertFalse(bookingPage.contains("submitBooking"))
        XCTAssertFalse(bookingPage.contains("createBooking"))

        let componentView = try read(Self.appSourceRoot.appendingPathComponent("Module/Service/Page/ServiceAfterSalesViews.swift"))
        XCTAssertTrue(componentView.contains("KFImage"))
        XCTAssertTrue(componentView.contains("service_after_sales_paused"))
        XCTAssertTrue(componentView.contains("service_after_sales_more"))
        XCTAssertTrue(componentView.contains("if config.moreTarget != nil"), "更多入口仅在配置有效跳转目标时显示")
        XCTAssertFalse(componentView.contains("isClickable: false"), "不渲染更多入口禁用占位")
        if let contentStart = componentView.range(of: "private var content: some View")?.lowerBound,
           let contentEnd = componentView.range(of: "private func messageBlock")?.lowerBound {
            let contentSource = String(componentView[contentStart..<contentEnd])
            XCTAssertFalse(contentSource.contains("ServiceAfterSalesLastKnownRow"), "门店卡片上方不再展示最后位置行")
            XCTAssertFalse(contentSource.contains("service_after_sales_location_last_known"), "组件状态内容不再引用最后位置文案 key")
        } else {
            XCTFail("缺少状态内容区")
        }
        // 最后位置文案 key 保留在中英文 Localizable（已在本地化测试断言中英存在）
        XCTAssertFalse(componentView.contains("CLLocationManager"))
        XCTAssertFalse(componentView.contains("distance(from:"), "不得二次计算距离")
        for rawCode in ["501005", "501001", "501011", "401202"] {
            XCTAssertFalse(componentView.contains(rawCode), "组件视图不得比较/展示原始错误码 \(rawCode)")
        }
    }

    // MARK: - 售后服务组件标题行（IOS-APP-DSN-CR-048 修订）

    func testAfterSalesComponentTitleRowRenderedAtTopFromConfigAndHiddenWhenAbsent() throws {
        let componentView = try read(Self.appSourceRoot.appendingPathComponent("Module/Service/Page/ServiceAfterSalesViews.swift"))
        guard let bodyStart = componentView.range(of: "var body: some View")?.lowerBound,
              let bodyEnd = componentView.range(of: "// MARK: - 图片区")?.lowerBound else {
            return XCTFail("缺少组件 body 或图片区")
        }
        let body = String(componentView[bodyStart..<bodyEnd])
        XCTAssertTrue(body.contains("if let title = ServiceL10n.optionalText(for: config.titleKey)"),
                      "顶部标题行复用 ServiceL10n 解析 config.titleKey，缺失/隐藏时不渲染")
        XCTAssertTrue(body.contains("Text(verbatim: title)"), "标题行仅显示本地化文案")
        XCTAssertTrue(body.contains(".font(AppTheme.fonts.title1)"), "标题样式与 SERVICE_ENERGY 一致")
        XCTAssertTrue(body.contains(".foregroundColor(AppTheme.colors.textPrimary)"))
        XCTAssertFalse(body.contains("titleKey ??"), "不得回退展示原始 key")
        XCTAssertFalse(body.contains("Text(verbatim: config.titleKey"), "不得直接把 key 当文案展示")

        // 标题行位于图片 / 内容 / 更多入口之前（组件顶部）
        guard let titleRange = body.range(of: "ServiceL10n.optionalText(for: config.titleKey)"),
              let imageRange = body.range(of: "imageArea") else {
            return XCTFail("缺少标题行或图片区")
        }
        XCTAssertLessThan(titleRange.lowerBound, imageRange.lowerBound, "标题行必须在组件顶部")
        // 隐藏时不渲染标题行且不占间距：标题视图仅由 if let 包裹，无占位视图 / else 分支
        let titleSection = String(body[body.startIndex..<titleRange.lowerBound])
        XCTAssertFalse(titleSection.contains("Spacer"), "标题隐藏不得占位")
        XCTAssertFalse(titleSection.contains("opacity(0)"), "标题隐藏不得以透明占位")
        let titleBlock = String(body[titleRange.lowerBound..<imageRange.lowerBound])
        XCTAssertFalse(titleBlock.contains("else"), "无标题时不渲染占位分支")

        // SERVICE_ENERGY 标题样式对齐校验
        let energyView = try read(Self.appSourceRoot.appendingPathComponent("Module/Service/Page/ServiceEnergyViews.swift"))
        XCTAssertTrue(energyView.contains("ServiceL10n.optionalText(for: titleKey)"))
        XCTAssertTrue(energyView.contains(".font(AppTheme.fonts.title1)"))

        // 标题 key 解析行为：缺失/null 默认显示，显式空串/未知隐藏
        XCTAssertEqual(ServiceAfterSalesConfig().titleKey, "service_after_sales_title")
        XCTAssertNil(ServiceAfterSalesConfig(titleKey: nil).titleKey)
        XCTAssertNil(ServiceAfterSalesConfig(titleKey: "").titleKey)
        XCTAssertNil(ServiceAfterSalesConfig(titleKey: "unknown_title_key").titleKey)
    }

}
