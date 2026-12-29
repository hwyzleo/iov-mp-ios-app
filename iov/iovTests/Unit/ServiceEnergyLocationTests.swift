//
//  ServiceEnergyLocationTests.swift
//  iovTests
//
//  Created by CR IOS-APP-DSN-CR-045 on 2026/12/28.
//

import XCTest
@testable import iov

/// CR-045：位置时效矩阵、错误映射、总数双字段判定、模拟标注、更多占位与文案对称。
final class ServiceEnergyLocationTests: XCTestCase {

    private static let projectRoot: URL = {
        URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
    }()

    private static let appSourceRoot = projectRoot.appendingPathComponent("iov")

    private func read(_ url: URL) throws -> String {
        try String(contentsOf: url, encoding: .utf8)
    }

    private func strings(at relativePath: String) throws -> [String: String] {
        let content = try read(Self.projectRoot.appendingPathComponent(relativePath))
        var result: [String: String] = [:]
        for line in content.split(separator: "\n") {
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            guard trimmed.hasPrefix("\""), trimmed.contains("\" = \"") else { continue }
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

    // MARK: - 位置五分支（纯判定）

    func testLocationMatrixFiveBranches() {
        let now = Date(timeIntervalSince1970: 1_800_000_000)

        // 1) 未授权：PRIVACY_NOT_GRANTED
        let unauthorized = VehicleStatusSnapshotDTO(
            fields: [
                VehicleSnapshotFieldDTO(fieldCode: "LOCATION_LATITUDE",
                                        value: nil,
                                        quality: "UNKNOWN",
                                        reasonCode: "PRIVACY_NOT_GRANTED"),
                VehicleSnapshotFieldDTO(fieldCode: "LOCATION_LONGITUDE",
                                        value: nil,
                                        quality: "UNKNOWN",
                                        reasonCode: "PRIVACY_NOT_GRANTED")
            ]
        )
        XCTAssertEqual(ServiceEnergyLocationPolicy.resolve(snapshot: unauthorized, now: now), .unauthorized)

        // 2) 无值 / UNKNOWN / INVALID → 不可用
        let noValue = VehicleStatusSnapshotDTO(
            fields: [
                VehicleSnapshotFieldDTO(fieldCode: "LOCATION_LATITUDE", value: nil, quality: "UNKNOWN"),
                VehicleSnapshotFieldDTO(fieldCode: "LOCATION_LONGITUDE", value: nil, quality: "UNKNOWN")
            ]
        )
        XCTAssertEqual(ServiceEnergyLocationPolicy.resolve(snapshot: noValue, now: now), .unavailable)

        let invalid = VehicleStatusSnapshotDTO(
            fields: [
                VehicleSnapshotFieldDTO(fieldCode: "LOCATION_LATITUDE", value: AnyCodable(value: 31.2), quality: "INVALID"),
                VehicleSnapshotFieldDTO(fieldCode: "LOCATION_LONGITUDE", value: AnyCodable(value: 121.4), quality: "INVALID")
            ]
        )
        XCTAssertEqual(ServiceEnergyLocationPolicy.resolve(snapshot: invalid, now: now), .unavailable)

        let outOfRange = VehicleStatusSnapshotDTO(
            fields: [
                VehicleSnapshotFieldDTO(fieldCode: "LOCATION_LATITUDE", value: AnyCodable(value: 91.0), quality: "VALID"),
                VehicleSnapshotFieldDTO(fieldCode: "LOCATION_LONGITUDE", value: AnyCodable(value: 121.4), quality: "VALID")
            ]
        )
        XCTAssertEqual(ServiceEnergyLocationPolicy.resolve(snapshot: outOfRange, now: now), .unavailable)

        let missingFields = VehicleStatusSnapshotDTO(fields: [])
        XCTAssertEqual(ServiceEnergyLocationPolicy.resolve(snapshot: missingFields, now: now), .unavailable)

        // 3) STALE：云端 quality=STALE 或读侧 now > expiresAt
        let collected = Int64(now.addingTimeInterval(-3600).timeIntervalSince1970 * 1000)
        let futureExpiry = Int64(now.addingTimeInterval(3600).timeIntervalSince1970 * 1000)
        let pastExpiry = Int64(now.addingTimeInterval(-60).timeIntervalSince1970 * 1000)

        let cloudStale = VehicleStatusSnapshotDTO(
            fields: [
                VehicleSnapshotFieldDTO(fieldCode: "LOCATION_LATITUDE", value: AnyCodable(value: 31.2304),
                                        quality: "STALE", collectedAt: collected, expiresAt: futureExpiry),
                VehicleSnapshotFieldDTO(fieldCode: "LOCATION_LONGITUDE", value: AnyCodable(value: 121.4737),
                                        quality: "STALE", collectedAt: collected, expiresAt: futureExpiry)
            ]
        )
        guard case let .stale(cloudLocation) = ServiceEnergyLocationPolicy.resolve(snapshot: cloudStale, now: now) else {
            return XCTFail("云端 STALE 应判 stale")
        }
        XCTAssertEqual(cloudLocation.quality, .stale)
        XCTAssertEqual(cloudLocation.latitude, 31.2304, accuracy: 0.000001)
        XCTAssertNotNil(cloudLocation.collectedAt)

        let readSideStale = VehicleStatusSnapshotDTO(
            fields: [
                VehicleSnapshotFieldDTO(fieldCode: "LOCATION_LATITUDE", value: AnyCodable(value: 31.2304),
                                        quality: "VALID", collectedAt: collected, expiresAt: pastExpiry),
                VehicleSnapshotFieldDTO(fieldCode: "LOCATION_LONGITUDE", value: AnyCodable(value: 121.4737),
                                        quality: "VALID", collectedAt: collected, expiresAt: pastExpiry)
            ]
        )
        guard case let .stale(readStaleLocation) = ServiceEnergyLocationPolicy.resolve(snapshot: readSideStale, now: now) else {
            return XCTFail("now > expiresAt 应派生 stale")
        }
        XCTAssertEqual(readStaleLocation.quality, .stale)

        // 4) FRESH / VALID
        let fresh = VehicleStatusSnapshotDTO(
            fields: [
                VehicleSnapshotFieldDTO(fieldCode: "LOCATION_LATITUDE", value: AnyCodable(value: 31.2304),
                                        quality: "VALID", collectedAt: collected, expiresAt: futureExpiry),
                VehicleSnapshotFieldDTO(fieldCode: "LOCATION_LONGITUDE", value: AnyCodable(value: "121.4737"),
                                        quality: "VALID", collectedAt: collected, expiresAt: futureExpiry)
            ]
        )
        guard case let .fresh(freshLocation) = ServiceEnergyLocationPolicy.resolve(snapshot: fresh, now: now) else {
            return XCTFail("VALID 且未过期应判 fresh")
        }
        XCTAssertEqual(freshLocation.latitude, 31.2304, accuracy: 0.000001)
        XCTAssertEqual(freshLocation.longitude, 121.4737, accuracy: 0.000001)
        XCTAssertEqual(freshLocation.quality, .valid)
        XCTAssertEqual(freshLocation.qualityKey, "remote_field_quality_valid")
        XCTAssertNotNil(freshLocation.collectedAt)
        XCTAssertEqual(cloudLocation.qualityKey, "remote_field_quality_stale")
    }

    // MARK: - 错误映射（DSN §4）

    func testEnergyFailureCodeAndStatusMapping() {
        XCTAssertEqual(ServiceEnergyFailure.from(code: "802002"), .notLoggedIn)
        XCTAssertEqual(ServiceEnergyFailure.from(code: "407011"), .invalidLocationParam)
        XCTAssertEqual(ServiceEnergyFailure.from(code: "407018"), .invalidParameter)
        XCTAssertEqual(ServiceEnergyFailure.from(code: "100001"), .invalidParameter)
        XCTAssertEqual(ServiceEnergyFailure.from(code: "401202"), .notBound)
        XCTAssertEqual(ServiceEnergyFailure.from(code: "401206"), .dependencyUnavailable)
        XCTAssertEqual(ServiceEnergyFailure.from(code: "105024"), .configError)
        XCTAssertEqual(ServiceEnergyFailure.from(code: "701304"), .notLoggedIn)
        XCTAssertEqual(ServiceEnergyFailure.from(code: "701403"), .notLoggedIn)
        XCTAssertEqual(ServiceEnergyFailure.from(code: "SGW-401001"), .notLoggedIn)
        XCTAssertEqual(ServiceEnergyFailure.from(code: "999999"), .unknown)

        // 5xx / 超时 / 网络 / 其他 4xx → 数据源异常可重试；4xx 透传已知业务码保留语义
        XCTAssertEqual(ServiceEnergyFailure.from(statusCode: 401, code: ""), .notLoggedIn)
        XCTAssertEqual(ServiceEnergyFailure.from(statusCode: 500, code: "000000"), .dataSource)
        XCTAssertEqual(ServiceEnergyFailure.from(statusCode: 502, code: "802002"), .dataSource)
        XCTAssertEqual(ServiceEnergyFailure.from(statusCode: 400, code: "999999"), .dataSource)
        XCTAssertEqual(ServiceEnergyFailure.from(statusCode: 400, code: "105024"), .configError)
        XCTAssertEqual(ServiceEnergyFailure.from(statusCode: 403, code: "105024"), .configError)
        XCTAssertFalse(ServiceEnergyFailure.configError.isRetryable)
        XCTAssertNil(ServiceEnergyFailure.configError.action)
        XCTAssertEqual(ServiceEnergyFailure.from(statusCode: 400, code: "407011"), .invalidLocationParam)
        XCTAssertEqual(ServiceEnergyFailure.from(statusCode: 400, code: "407018"), .invalidParameter)
        XCTAssertEqual(ServiceEnergyFailure.from(statusCode: 400, code: "100001"), .invalidParameter)
        XCTAssertEqual(ServiceEnergyFailure.from(statusCode: 400, code: "802002"), .notLoggedIn)
        XCTAssertEqual(ServiceEnergyFailure.from(statusCode: 400, code: "401202"), .notBound)
        XCTAssertTrue(ServiceEnergyFailure.dataSource.isRetryable)
        XCTAssertTrue(ServiceEnergyFailure.dependencyUnavailable.isRetryable)
        XCTAssertTrue(ServiceEnergyFailure.unknown.isRetryable)
        XCTAssertEqual(ServiceEnergyFailure.dataSource.messageKey, "service_energy_error")
        XCTAssertEqual(ServiceEnergyFailure.dependencyUnavailable.messageKey, "service_energy_error")
        XCTAssertEqual(ServiceEnergyFailure.unknown.messageKey, "service_energy_error")
        XCTAssertEqual(ServiceEnergyFailure.invalidLocationParam.messageKey, "service_energy_invalid_radius")
        XCTAssertEqual(ServiceEnergyFailure.invalidParameter.messageKey, "service_energy_invalid_param")
        XCTAssertEqual(ServiceEnergyFailure.notBound.messageKey, "service_energy_unbound")
        XCTAssertEqual(ServiceEnergyFailure.configError.messageKey, "service_energy_config_error")

        let timeout = NSError(domain: NSURLErrorDomain, code: NSURLErrorTimedOut)
        XCTAssertEqual(ServiceEnergyFailure.from(error: timeout), .dataSource)
        let decode = NSError(domain: "NetworkAPIError", code: 0)
        XCTAssertEqual(ServiceEnergyFailure.from(error: decode), .dataSource)
        XCTAssertEqual(ServiceEnergyFailure.from(error: AuthError.sessionExpired), .notLoggedIn)
        XCTAssertEqual(ServiceEnergyFailure.from(error: AuthError.networkUnavailable), .dataSource)

        // 状态动作派生
        XCTAssertTrue(ServiceEnergyState.loginRequired.isLoginActionRequired)
        XCTAssertTrue(ServiceEnergyState.unbound.isBindActionRequired)
        XCTAssertEqual(ServiceEnergyFailure.notLoggedIn.action, .login)
        XCTAssertEqual(ServiceEnergyFailure.notBound.action, .bindVehicle)
        XCTAssertNil(ServiceEnergyFailure.dataSource.action)
    }

    // MARK: - 总数双字段判定与展示

    func testTotalAndRadiusStationTotalDualFieldResolution() {
        XCTAssertEqual(ServiceEnergyFooter.resolve(total: 0, radiusStationTotal: 0), .empty)
        XCTAssertEqual(ServiceEnergyFooter.resolve(total: 0, radiusStationTotal: 5), .noAvailable(radiusStationTotal: 5))
        XCTAssertEqual(ServiceEnergyFooter.resolve(total: 3, radiusStationTotal: 5), .total(3))
        XCTAssertEqual(ServiceEnergyFooter.resolve(total: 3, radiusStationTotal: 0), .total(3))
        XCTAssertEqual(ServiceEnergyFooter.resolve(total: -1, radiusStationTotal: -2), .empty)

        let location = ServiceEnergyLocation(latitude: 31.23, longitude: 121.47,
                                             quality: .valid,
                                             collectedAt: nil, expiresAt: nil)
        let content = ServiceEnergyContentState(config: ServiceEnergyConfig(),
                                                location: location,
                                                station: nil,
                                                total: 2,
                                                radiusStationTotal: 9)
        XCTAssertEqual(ServiceEnergyPresenter.footer(for: .content(content)), .total(2))
        XCTAssertEqual(ServiceEnergyPresenter.footer(for: .empty), .empty)
        XCTAssertEqual(ServiceEnergyPresenter.footer(for: .noAvailable(radiusStationTotal: 4)),
                       .noAvailable(radiusStationTotal: 4))
        XCTAssertNil(ServiceEnergyPresenter.footer(for: .error(.dataSource)))

        let staleLocation = ServiceEnergyLocation(latitude: 31.23, longitude: 121.47,
                                                  quality: .stale,
                                                  collectedAt: Date(timeIntervalSince1970: 1_800_000_000),
                                                  expiresAt: Date(timeIntervalSince1970: 1_799_999_000))
        let staleContent = ServiceEnergyContentState(config: ServiceEnergyConfig(),
                                                     location: staleLocation,
                                                     station: nil,
                                                     total: 2,
                                                     radiusStationTotal: 9)
        XCTAssertEqual(ServiceEnergyPresenter.footer(for: .content(staleContent)), .total(2),
                       "STALE 按车辆最后位置展示 content，底部总数与 FRESH 一致")
        XCTAssertEqual(ServiceEnergyPresenter.timeText(staleLocation.collectedAt,
                                                       timeZone: TimeZone(secondsFromGMT: 0)!),
                       "2027-01-15 08:00",
                       "STALE 采集时间必须保留展示")
    }

    // MARK: - 展示口径（距离唯一权威 / 价格未知 / 模拟标注 / 枪数分区）

    func testDistanceUsesDistanceMetersOnlyAndPriceUnknownHandling() {
        XCTAssertEqual(ServiceEnergyPresenter.distanceText(meters: 999), "999 m")
        XCTAssertEqual(ServiceEnergyPresenter.distanceText(meters: 1000), "1.0 km")
        XCTAssertEqual(ServiceEnergyPresenter.distanceText(meters: 1234), "1.2 km")
        XCTAssertNil(ServiceEnergyPresenter.distanceText(meters: nil))
        XCTAssertNil(ServiceEnergyPresenter.distanceText(meters: -10))

        // 坐标与 distanceMeters 不一致时仍只使用 distanceMeters
        let dto = ServiceEnergyStationDTO(stationName: "A",
                                          longitude: 0,
                                          latitude: 0,
                                          distanceMeters: 4321,
                                          price: nil)
        let station = ServiceEnergyMapper.mapStation(dto)
        XCTAssertEqual(ServiceEnergyPresenter.distanceText(meters: station.distanceMeters), "4.3 km")

        XCTAssertNil(ServiceEnergyPresenter.priceText(nil), "price=null 显示未知")
        let unknownPrice = ServiceEnergyPriceViewState(electricityFee: nil,
                                                       serviceFee: nil,
                                                       parkingFee: nil,
                                                       currency: "CNY",
                                                       unit: "CNY/kWh",
                                                       known: false)
        XCTAssertNil(ServiceEnergyPresenter.priceText(unknownPrice))
        let knownPrice = ServiceEnergyPriceViewState(electricityFee: 0.8,
                                                     serviceFee: 0.4,
                                                     parkingFee: "5 元/小时",
                                                     currency: "CNY",
                                                     unit: "CNY/kWh",
                                                     known: true)
        let priceText = ServiceEnergyPresenter.priceText(knownPrice) ?? ""
        XCTAssertTrue(priceText.contains("0.8"))
        XCTAssertTrue(priceText.contains("0.4"))
        XCTAssertTrue(priceText.contains("5 元/小时"))
        XCTAssertTrue(priceText.contains("CNY/kWh"))
        XCTAssertEqual(ServiceEnergyPresenter.unknownValueKey, "remote_field_value_unknown")

        XCTAssertEqual(ServiceEnergyPresenter.gunCountText(0), "0")
        XCTAssertEqual(ServiceEnergyPresenter.gunCountText(3), "3")
        XCTAssertNil(ServiceEnergyPresenter.gunCountText(nil))
        XCTAssertNil(ServiceEnergyPresenter.gunCountText(-1))
    }

    func testSimulatedMappingAndStationMappingTolerance() {
        let simulated = ServiceEnergyMapper.mapStation(ServiceEnergyStationDTO(stationName: "S", simulated: true))
        XCTAssertTrue(simulated.simulated)

        let simulatedFallback = ServiceEnergyMapper.mapStation(ServiceEnergyStationDTO(stationName: "S",
                                                                                       simulated: nil,
                                                                                       sourceType: "SELF_SIMULATED"))
        XCTAssertTrue(simulatedFallback.simulated)

        let explicitFalse = ServiceEnergyMapper.mapStation(ServiceEnergyStationDTO(stationName: "S",
                                                                                   simulated: false,
                                                                                   sourceType: "SELF_SIMULATED"))
        XCTAssertFalse(explicitFalse.simulated, "显式 simulated=false 优先")

        let mappedPage = ServiceEnergyMapper.map(ServiceEnergyNearbyPageDTO(
            items: [
                ServiceEnergyStationDTO(stationName: "Near", distanceMeters: 500),
                ServiceEnergyStationDTO(stationName: "Far", distanceMeters: 9000)
            ],
            total: 2,
            radiusStationTotal: 4,
            page: 1,
            size: 1
        ))
        XCTAssertEqual(mappedPage.station?.name, "Near", "取服务端返回的主推首个（不重排/不二次计算距离）")
        XCTAssertEqual(mappedPage.station?.distanceMeters, 500)
        XCTAssertEqual(mappedPage.total, 2)
        XCTAssertEqual(mappedPage.radiusStationTotal, 4)

        let emptyTime = ServiceEnergyPresenter.timeText(nil)
        XCTAssertNil(emptyTime)
        let time = ServiceEnergyPresenter.timeText(Date(timeIntervalSince1970: 0), timeZone: TimeZone(secondsFromGMT: 0)!)
        XCTAssertEqual(time, "1970-01-01 00:00")
    }

    // MARK: - 状态机 / 模拟 / 更多占位 / 文案 key 源码级断言

    func testEnergySourceKeepsSimulatedBadgeAndNonClickableMorePlaceholder() throws {
        let viewSource = try read(Self.appSourceRoot.appendingPathComponent("Module/Service/Page/ServiceEnergyViews.swift"))
        XCTAssertTrue(viewSource.contains("station.simulated"))
        XCTAssertTrue(viewSource.contains("\"service_energy_simulated\""))
        XCTAssertTrue(viewSource.contains("\"service_energy_more\""))
        XCTAssertTrue(viewSource.contains("moreTarget != nil"), "更多站点仅配置有效 moreTarget 时可点")
        XCTAssertTrue(viewSource.contains("onMoreTap"), "更多站点点击交由上层 Intent 执行 target")
        XCTAssertTrue(viewSource.contains(".accessibilityAddTraits(.isStaticText)"), "未配置 target 时更多入口保持不可点静态语义")
        XCTAssertTrue(viewSource.contains(".accessibilityAddTraits(.isButton)"), "可点区域需声明按钮语义")
        XCTAssertFalse(viewSource.contains("AppRouter"), "能源组件不得直接路由，必须交由 Intent/Router")
        XCTAssertTrue(viewSource.contains("MKMapView"), "必须使用真实 MapKit 地图")
        XCTAssertTrue(viewSource.contains("MKPointAnnotation"), "地图必须标注车辆位置")
        XCTAssertTrue(viewSource.contains("ServiceEnergyPresenter.timeText"), "必须保留位置采集时间展示")
        XCTAssertTrue(viewSource.contains("remote_field_collected_at"), "采集时间文案必须保留")
        XCTAssertTrue(viewSource.contains("service_energy_location_last_known"), "STALE 以车辆最后位置正常展示")
        XCTAssertFalse(viewSource.contains("service_energy_location_stale"), "不得展示位置已过期阻断提示")
        XCTAssertFalse(viewSource.contains("locationStale"), "不得保留过期阻断分支")
        // 不展示原始错误码 / 不在客户端计算球面距离
        for rawCode in ["802002", "401202", "407011", "407018", "100001", "401206"] {
            XCTAssertFalse(viewSource.contains(rawCode), "视图不得展示/比较原始错误码 \(rawCode)")
        }
        XCTAssertFalse(viewSource.contains("CLLocationManager"), "能源组件不做定位授权请求")
        XCTAssertFalse(viewSource.contains("distance(from:"), "不得二次计算距离")
    }

    func testNoPollingTimerInEnergyCode() throws {
        for relative in ["Domain/Service/ServiceEnergyService.swift",
                         "Module/Service/Intent/ServiceIntent.swift",
                         "Module/Service/Page/ServiceEnergyViews.swift"] {
            let source = try read(Self.appSourceRoot.appendingPathComponent(relative))
            XCTAssertFalse(source.contains("Timer.scheduledTimer"), "\(relative) 不得定时轮询")
            XCTAssertFalse(source.contains("publish(every"), "\(relative) 不得定时轮询")
            XCTAssertFalse(source.contains("while !Task.isCancelled"), "\(relative) 不得循环轮询")
        }
    }

    func testEnergyLocalizationKeysSymmetricAndExactRequiredValues() throws {
        let zh = try strings(at: "zh-Hans.lproj/Localizable.strings")
        let en = try strings(at: "en.lproj/Localizable.strings")
        XCTAssertEqual(Set(zh.keys), Set(en.keys), "中英 key 集合必须一致")

        let required: [(String, String, String)] = [
            ("service_energy_title", "能源服务", "Energy Service"),
            ("service_energy_empty", "附近暂无充电站", "No charging stations nearby"),
            ("service_energy_no_available", "暂无可确认可用站点", "No stations confirmed available"),
            ("service_energy_error", "能源服务暂不可用", "Energy service temporarily unavailable"),
            ("service_energy_simulated", "模拟", "Simulated"),
            ("service_energy_more", "更多站点", "More stations")
        ]
        for (key, zhValue, enValue) in required {
            XCTAssertEqual(zh[key], zhValue, "zh 文案不匹配: \(key)")
            XCTAssertEqual(en[key], enValue, "en 文案不匹配: \(key)")
        }
        XCTAssertEqual(zh["service_energy_location_last_known"], "车辆最后位置")
        XCTAssertEqual(en["service_energy_location_last_known"], "Last known vehicle location")
        XCTAssertEqual(zh["service_energy_location_stale"], "位置已过期")
        XCTAssertEqual(en["service_energy_location_stale"], "Location is stale")
        let extra = [
            "service_energy_unbound", "service_energy_location_unauthorized",
            "service_energy_location_unavailable", "service_energy_location_stale",
            "service_energy_location_last_known",
            "service_energy_invalid_radius", "service_energy_invalid_param",
            "service_energy_config_error", "service_energy_go_login", "service_energy_go_bind",
            "service_energy_refresh", "service_energy_loading",
            "service_energy_no_available_count", "service_energy_total_count",
            "service_energy_distance", "service_energy_idle_guns",
            "service_energy_occupied_guns", "service_energy_unknown_guns",
            "service_energy_price", "service_energy_electricity_fee",
            "service_energy_fee_service", "service_energy_parking_fee",
            "service_energy_source_time", "service_energy_source_name", "service_energy_address",
            "service_energy_vehicle_location"
        ]
        for key in extra {
            XCTAssertFalse((zh[key] ?? "").isEmpty, "zh 缺少文案: \(key)")
            XCTAssertFalse((en[key] ?? "").isEmpty, "en 缺少文案: \(key)")
        }
    }

    func testCoordinateLoggingIsRedacted() {
        let sanitized = SafeLog.sanitized("GET /stations/nearby?lng=121.4737&lat=31.2304&radius=5")
        XCTAssertFalse(sanitized.contains("121.4737"), "日志不得记录经度")
        XCTAssertFalse(sanitized.contains("31.2304"), "日志不得记录纬度")
        let params = SafeLog.redacted(parameters: ["lng": 121.4737, "lat": 31.2304, "radius": 5])
        XCTAssertFalse(params.contains("121.4737"))
        XCTAssertFalse(params.contains("31.2304"))
    }
}
