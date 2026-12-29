//
//  ServiceEnergyContractTests.swift
//  iovTests
//
//  Created by CR IOS-APP-DSN-CR-045 on 2026/12/28.
//

import XCTest
import Alamofire
@testable import iov

/// CR-045：能源服务请求契约（TSP status + IOV-ES nearby）、请求次数断言、位置五分支与错误映射。
final class ServiceEnergyContractTests: XCTestCase {

    private let fixedNow = Date(timeIntervalSince1970: 1_800_000_000) // 2027-01-15 左右

    override func setUp() {
        super.setUp()
        AuthEnvironment.shared.sessionRepository.clearSession()
        StubURLProtocol.reset()
    }

    override func tearDown() {
        AuthEnvironment.shared.sessionRepository.clearSession()
        StubURLProtocol.reset()
        super.tearDown()
    }

    // MARK: - 工具

    private func makeService(context: @escaping () -> ServiceEnergyContext) -> RealServiceEnergyService {
        let client = makeStubbedAPIClient()
        return RealServiceEnergyService(
            serviceAPI: ServiceAPI(client: client),
            remoteControlAPI: RemoteControlAPI(client: client),
            contextProvider: context,
            now: { [fixedNow] in fixedNow }
        )
    }

    private func defaultContext(vin: String? = "LSVAA123456789012",
                                loggedIn: Bool = true) -> ServiceEnergyContext {
        ServiceEnergyContext(isLoggedIn: loggedIn, userId: loggedIn ? "user-1" : nil, vin: vin)
    }

    private func statusRequest(_ request: URLRequest) -> Bool {
        request.url?.path.hasPrefix("/api/mobile/remote-operation/v1/vehicles/") == true
            && request.url?.path.hasSuffix("/status") == true
    }

    private func nearbyRequest(_ request: URLRequest) -> Bool {
        request.url?.path == "/api/mobile/energy/v1/stations/nearby"
    }

    private func count(_ requests: [URLRequest], where predicate: (URLRequest) -> Bool) -> Int {
        requests.filter(predicate).count
    }

    private func queryItems(_ request: URLRequest) -> [String: String] {
        let items = URLComponents(url: request.url!, resolvingAgainstBaseURL: false)?.queryItems ?? []
        return Dictionary(uniqueKeysWithValues: items.map { ($0.name, $0.value ?? "") })
    }

    private func load(_ service: RealServiceEnergyService,
                      config: ServiceEnergyConfig = ServiceEnergyConfig()) -> ServiceEnergyState? {
        waitForEnergyState { completion in
            service.loadEnergy(config: config, completion: completion)
        }
    }

    private func stubStatusAndNearby(status: [String: Any],
                                     statusCode: Int = 200,
                                     statusEnvelopeCode: String = "000000",
                                     nearby: [String: Any]? = nil,
                                     nearbyHTTPStatus: Int = 200,
                                     nearbyEnvelopeCode: String = "000000",
                                     nearbyRawBody: Data? = nil) {
        StubURLProtocol.handler = { request in
            let path = request.url?.path ?? ""
            if path.hasPrefix("/api/mobile/remote-operation/v1/vehicles/") == true,
               path.hasSuffix("/status") {
                if statusCode != 200 {
                    return StubURLProtocol.StubResponse(status: statusCode,
                                                        body: serviceEnvelope(data: nil, code: statusEnvelopeCode),
                                                        headers: ["Content-Type": "application/json"])
                }
                return .json(serviceEnvelope(data: status, code: statusEnvelopeCode))
            }
            if request.url?.path == "/api/mobile/energy/v1/stations/nearby" {
                if let raw = nearbyRawBody {
                    return StubURLProtocol.StubResponse(status: nearbyHTTPStatus,
                                                        body: raw,
                                                        headers: ["Content-Type": "application/json"])
                }
                return StubURLProtocol.StubResponse(status: nearbyHTTPStatus,
                                                    body: serviceEnvelope(data: nearby, code: nearbyEnvelopeCode),
                                                    headers: ["Content-Type": "application/json"])
            }
            return .empty(status: 404)
        }
    }

    private func nearbyCodeStub(code: String, httpStatus: Int = 200) {
        stubStatusAndNearby(status: energyStatusSnapshotJSON(),
                            nearby: nil,
                            nearbyHTTPStatus: httpStatus,
                            nearbyEnvelopeCode: code)
    }

    // MARK: - 请求契约 / 计数

    func testFreshBranchCallsStatusThenNearbyWithExactQueryAndSingleStation() {
        let context = defaultContext()
        let service = makeService(context: { context })
        stubStatusAndNearby(status: energyStatusSnapshotJSON(),
                            nearby: energyNearbyPayload(items: [energyStationJSON()],
                                                        total: 1,
                                                        radiusStationTotal: 3))

        let config = ServiceEnergyConfig(radiusMeters: 5000, onlyAvailable: false, sourceScope: .all)
        guard case let .content(content)? = load(service, config: config) else {
            return XCTFail("FRESH 分支应返回 content")
        }
        XCTAssertEqual(content.config.radiusMeters, 5000)
        XCTAssertEqual(content.total, 1)
        XCTAssertEqual(content.radiusStationTotal, 3)
        XCTAssertEqual(content.station?.name, "示例充电站")
        XCTAssertEqual(content.station?.distanceMeters, 1234)
        XCTAssertEqual(content.station?.idleGunCount, 2)
        XCTAssertEqual(content.station?.occupiedGunCount, 1)
        XCTAssertEqual(content.station?.unknownGunCount, 3)
        XCTAssertFalse(content.station?.simulated ?? true)
        XCTAssertEqual(content.location.latitude, 31.2304, accuracy: 0.000001)
        XCTAssertEqual(content.location.longitude, 121.4737, accuracy: 0.000001)
        XCTAssertEqual(content.location.quality, .valid)

        let requests = StubURLProtocol.requests
        XCTAssertEqual(requests.count, 2, "FRESH 分支：1 次 TSP status + 1 次 nearby")
        XCTAssertEqual(count(requests, where: statusRequest), 1)
        XCTAssertEqual(count(requests, where: nearbyRequest), 1)
        XCTAssertEqual(requests[0].httpMethod, "GET")
        XCTAssertTrue(requests[0].url?.path.contains("/api/mobile/remote-operation/v1/vehicles/LSVAA123456789012/status") == true)
        XCTAssertEqual(requests[1].httpMethod, "GET")

        let query = queryItems(requests[1])
        XCTAssertEqual(query["lng"], "121.4737")
        XCTAssertEqual(query["lat"], "31.2304")
        XCTAssertEqual(query["radius"], "5")
        XCTAssertEqual(query["onlyAvailable"], "false")
        XCTAssertEqual(query["sourceScope"], "ALL")
        XCTAssertEqual(query["pageNum"], "1")
        XCTAssertEqual(query["pageSize"], "1")
        XCTAssertNil(query["cursor"])
    }

    func testConfigRadiusOnlyAvailableSourceScopePropagateToQuery() {
        let contexts: [(ServiceEnergyConfig, String, String, String)] = [
            (ServiceEnergyConfig(radiusMeters: 100, onlyAvailable: true, sourceScope: .real), "0.1", "true", "REAL"),
            (ServiceEnergyConfig(radiusMeters: 50000, onlyAvailable: false, sourceScope: .simulated), "50", "false", "SIMULATED")
        ]
        for (config, expectedRadius, expectedOnlyAvailable, expectedScope) in contexts {
            StubURLProtocol.reset()
            let context = defaultContext()
            let service = makeService(context: { context })
            stubStatusAndNearby(status: energyStatusSnapshotJSON(),
                                nearby: energyNearbyPayload())
            guard case .content = load(service, config: config) else {
                XCTFail("应返回 content")
                continue
            }
            let requests = StubURLProtocol.requests
            XCTAssertEqual(requests.count, 2)
            guard let nearby = requests.first(where: nearbyRequest) else { continue }
            let query = queryItems(nearby)
            XCTAssertEqual(query["radius"], expectedRadius)
            XCTAssertEqual(query["onlyAvailable"], expectedOnlyAvailable)
            XCTAssertEqual(query["sourceScope"], expectedScope)
            XCTAssertEqual(query["pageSize"], "1")
        }
    }

    // MARK: - 位置矩阵 + 请求次数

    func testUnboundWithoutVinMakesZeroRequests() {
        let context = defaultContext(vin: nil)
        let service = makeService(context: { context })
        stubStatusAndNearby(status: energyStatusSnapshotJSON(), nearby: energyNearbyPayload())
        XCTAssertEqual(load(service), .unbound)
        XCTAssertTrue(StubURLProtocol.requests.isEmpty, "未绑定（无 VIN）不得请求 TSP / nearby")
    }

    func testNotLoggedInWithoutVinMapsToLoginRequiredFirst() {
        let context = defaultContext(vin: nil, loggedIn: false)
        let service = makeService(context: { context })
        stubStatusAndNearby(status: energyStatusSnapshotJSON(), nearby: energyNearbyPayload())
        XCTAssertEqual(load(service), .loginRequired, "无 VIN 未登录时登录门禁优先于未绑定")
        XCTAssertTrue(StubURLProtocol.requests.isEmpty, "无 VIN 未登录不得请求 TSP / nearby")
    }

    func testBlankVinMakesZeroRequests() {
        let context = defaultContext(vin: "   ")
        let service = makeService(context: { context })
        stubStatusAndNearby(status: energyStatusSnapshotJSON(), nearby: energyNearbyPayload())
        XCTAssertEqual(load(service), .unbound)
        XCTAssertTrue(StubURLProtocol.requests.isEmpty)
    }

    func testNotLoggedInLocallyMakesZeroRequests() {
        let context = defaultContext(loggedIn: false)
        let service = makeService(context: { context })
        stubStatusAndNearby(status: energyStatusSnapshotJSON(), nearby: energyNearbyPayload())
        XCTAssertEqual(load(service), .loginRequired)
        XCTAssertTrue(StubURLProtocol.requests.isEmpty)
    }

    func testLocationUnauthorizedCallsStatusOnlyAndNeverNearby() {
        let context = defaultContext()
        let service = makeService(context: { context })
        stubStatusAndNearby(status: energyStatusSnapshotJSON(latitude: nil,
                                                             longitude: nil,
                                                             quality: "UNKNOWN",
                                                             collectedAt: nil,
                                                             expiresAt: nil,
                                                             reasonCode: "PRIVACY_NOT_GRANTED"),
                            nearby: energyNearbyPayload())
        XCTAssertEqual(load(service), .locationUnauthorized)
        let requests = StubURLProtocol.requests
        XCTAssertEqual(requests.count, 1, "未授权位置：只调 TSP status，不调 nearby")
        XCTAssertTrue(statusRequest(requests[0]))
        XCTAssertEqual(count(requests, where: nearbyRequest), 0)
    }

    func testLocationUnavailableCallsStatusOnlyAndNeverNearby() {
        for snapshot in [
            energyStatusSnapshotJSON(latitude: nil, longitude: nil, quality: "UNKNOWN",
                                     collectedAt: nil, expiresAt: nil, reasonCode: nil),
            energyStatusSnapshotJSON(latitude: 31.23, longitude: 121.47, quality: "INVALID"),
            energyStatusSnapshotJSON(includeLocationFields: false)
        ] {
            StubURLProtocol.reset()
            let context = defaultContext()
            let service = makeService(context: { context })
            stubStatusAndNearby(status: snapshot, nearby: energyNearbyPayload())
            XCTAssertEqual(load(service), .locationUnavailable)
            let requests = StubURLProtocol.requests
            XCTAssertEqual(requests.count, 1, "位置不可用：只调 TSP status，不调 nearby")
            XCTAssertTrue(statusRequest(requests[0]))
            XCTAssertEqual(count(requests, where: nearbyRequest), 0)
        }
    }

    func testLocationStaleUsesLastLocationCallsNearbyAndReturnsContentWithCollectedAt() {
        let context = defaultContext()
        let service = makeService(context: { context })
        stubStatusAndNearby(status: energyStatusSnapshotJSON(quality: "STALE",
                                                             collectedAt: "2026-12-28T09:00:00Z",
                                                             expiresAt: "2026-12-28T10:00:00Z"),
                            nearby: energyNearbyPayload(items: [energyStationJSON()],
                                                        total: 1,
                                                        radiusStationTotal: 3))

        let config = ServiceEnergyConfig(radiusMeters: 5000, onlyAvailable: false, sourceScope: .all)
        guard case let .content(content)? = load(service, config: config) else {
            return XCTFail("STALE 分支应按车辆最后位置正常返回 content")
        }
        XCTAssertEqual(content.location.quality, .stale)
        XCTAssertTrue(content.location.isStale)
        XCTAssertEqual(content.location.latitude, 31.2304, accuracy: 0.000001)
        XCTAssertEqual(content.location.longitude, 121.4737, accuracy: 0.000001)
        XCTAssertEqual(content.location.collectedAt, TspManager.parseTimestamp(from: "2026-12-28T09:00:00Z"))
        XCTAssertEqual(content.station?.name, "示例充电站")
        XCTAssertEqual(content.total, 1)
        XCTAssertEqual(content.radiusStationTotal, 3)

        let requests = StubURLProtocol.requests
        XCTAssertEqual(requests.count, 2, "STALE 分支：1 次 TSP status + 1 次 nearby")
        XCTAssertEqual(count(requests, where: statusRequest), 1)
        XCTAssertEqual(count(requests, where: nearbyRequest), 1)
        XCTAssertTrue(requests.allSatisfy { $0.httpMethod == "GET" })
        XCTAssertFalse(requests.contains { ($0.url?.path ?? "").contains("/status/refresh") },
                       "STALE 刷新不得创建操作/下发/唤醒")

        let query = queryItems(requests[1])
        XCTAssertEqual(query["lng"], "121.4737")
        XCTAssertEqual(query["lat"], "31.2304")
        XCTAssertEqual(query["radius"], "5")
        XCTAssertEqual(query["onlyAvailable"], "false")
        XCTAssertEqual(query["sourceScope"], "ALL")
        XCTAssertEqual(query["pageNum"], "1")
        XCTAssertEqual(query["pageSize"], "1")

        // 手动刷新：再次读取快照并按最后位置查询 nearby，仍展示 content，不出现阻断态
        guard case let .content(refreshed)? = load(service) else {
            return XCTFail("STALE 刷新仍应正常展示 content")
        }
        XCTAssertEqual(refreshed.location.quality, .stale)
        XCTAssertEqual(refreshed.location.collectedAt, TspManager.parseTimestamp(from: "2026-12-28T09:00:00Z"))
        XCTAssertEqual(StubURLProtocol.requests.count, 4, "每次刷新：1 次 TSP status + 1 次 nearby")
        XCTAssertEqual(count(StubURLProtocol.requests, where: nearbyRequest), 2)
    }

    func testReadSideExpiredValidLocationUsesLastLocationForNearbyAndContent() {
        let context = defaultContext()
        let service = makeService(context: { context })
        // expiresAt 早于 fixedNow → 读侧派生 STALE，同样作为车辆最后位置正常展示
        stubStatusAndNearby(status: energyStatusSnapshotJSON(latitude: 31.2304,
                                                             longitude: 121.4737,
                                                             quality: "VALID",
                                                             collectedAt: "2026-12-28T09:00:00Z",
                                                             expiresAt: "2026-12-28T10:00:00Z"),
                            nearby: energyNearbyPayload(items: [energyStationJSON()],
                                                        total: 1,
                                                        radiusStationTotal: 3))
        guard case let .content(content)? = load(service) else {
            return XCTFail("VALID 但已过期应按最后位置正常返回 content")
        }
        XCTAssertTrue(content.location.isStale)
        XCTAssertEqual(content.location.quality, .stale)
        XCTAssertEqual(content.location.collectedAt, TspManager.parseTimestamp(from: "2026-12-28T09:00:00Z"))
        XCTAssertEqual(content.total, 1)
        XCTAssertEqual(StubURLProtocol.requests.count, 2, "STALE：1 次 TSP status + 1 次 nearby")
        XCTAssertEqual(count(StubURLProtocol.requests, where: nearbyRequest), 1)
    }

    // MARK: - 总数双字段 / 模拟

    func testNearbyTotalAndRadiusStationTotalDualFieldStates() {
        let context = defaultContext()
        let service = makeService(context: { context })

        stubStatusAndNearby(status: energyStatusSnapshotJSON(),
                            nearby: energyNearbyPayload(items: [], total: 0, radiusStationTotal: 0))
        XCTAssertEqual(load(service), .empty)
        XCTAssertEqual(StubURLProtocol.requests.count, 2)

        StubURLProtocol.reset()
        stubStatusAndNearby(status: energyStatusSnapshotJSON(),
                            nearby: energyNearbyPayload(items: [], total: 0, radiusStationTotal: 6))
        XCTAssertEqual(load(service), .noAvailable(radiusStationTotal: 6))

        StubURLProtocol.reset()
        stubStatusAndNearby(status: energyStatusSnapshotJSON(),
                            nearby: energyNearbyPayload(items: [energyStationJSON(stationName: "主推",
                                                                                  distanceMeters: 88,
                                                                                  simulated: true)],
                                                        total: 2,
                                                        radiusStationTotal: 6))
        guard case let .content(content) = load(service) else { return XCTFail("total>0 → content") }
        XCTAssertEqual(content.total, 2)
        XCTAssertEqual(content.radiusStationTotal, 6)
        XCTAssertEqual(content.station?.name, "主推")
        XCTAssertEqual(content.station?.simulated, true)
    }

    // MARK: - 错误映射

    func testTSP401202MapsToUnboundWithoutNearby() {
        let context = defaultContext()
        let service = makeService(context: { context })
        stubStatusAndNearby(status: energyStatusSnapshotJSON(),
                            statusCode: 200,
                            statusEnvelopeCode: "401202")
        XCTAssertEqual(load(service), .unbound)
        XCTAssertEqual(StubURLProtocol.requests.count, 1)
        XCTAssertTrue(statusRequest(StubURLProtocol.requests[0]))
        XCTAssertEqual(count(StubURLProtocol.requests, where: nearbyRequest), 0)
    }

    func testTSP401EmptyBodyMapsToLoginRequired() {
        let context = defaultContext()
        let service = makeService(context: { context })
        StubURLProtocol.handler = { _ in
            StubURLProtocol.StubResponse(status: 401, body: Data(), headers: ["Content-Type": "application/json"])
        }
        XCTAssertEqual(load(service), .loginRequired)
        XCTAssertEqual(StubURLProtocol.requests.count, 1)
        XCTAssertEqual(count(StubURLProtocol.requests, where: nearbyRequest), 0)
    }

    func testTSP401206MapsToDependencyUnavailableRetryable() {
        let context = defaultContext()
        let service = makeService(context: { context })
        stubStatusAndNearby(status: energyStatusSnapshotJSON(),
                            statusCode: 200,
                            statusEnvelopeCode: "401206")
        guard case let .error(failure)? = load(service) else {
            return XCTFail("401206 应为错误状态")
        }
        XCTAssertEqual(failure, .dependencyUnavailable)
        XCTAssertTrue(failure.isRetryable)
        XCTAssertEqual(failure.messageKey, "service_energy_error")
        XCTAssertEqual(count(StubURLProtocol.requests, where: nearbyRequest), 0)
    }

    func testNearbyBusinessCodeMappingAndNoRawCodes() {
        let cases: [(String, ServiceEnergyFailure)] = [
            ("407011", .invalidLocationParam),
            ("407018", .invalidParameter),
            ("100001", .invalidParameter),
            ("401202", .notBound),
            ("401206", .dependencyUnavailable),
            ("105024", .configError),
            ("999999", .unknown)
        ]
        for (code, expected) in cases {
            StubURLProtocol.reset()
            let context = defaultContext()
            let service = makeService(context: { context })
            nearbyCodeStub(code: code)
            let state = load(service)
            XCTAssertEqual(StubURLProtocol.requests.count, 2, "code \(code): TSP + nearby 各一次")
            if expected == .notBound {
                XCTAssertEqual(state, .unbound, "401202 应映射为未绑定（引导绑车）")
            } else if expected == .notLoggedIn {
                XCTAssertEqual(state, .loginRequired)
            } else if let state = state, case let .error(actual) = state {
                XCTAssertEqual(actual, expected, "code \(code) 分类错误")
                XCTAssertFalse(actual.messageKey.contains(code), "文案 key 不得含原始错误码")
            } else {
                XCTFail("code \(code) 状态异常: \(String(describing: state))")
            }
        }
    }

    func testNearby802002MapsToLoginRequired() {
        let context = defaultContext()
        let service = makeService(context: { context })
        nearbyCodeStub(code: "802002")
        XCTAssertEqual(load(service), .loginRequired)
        XCTAssertEqual(StubURLProtocol.requests.count, 2)
    }

    func testNearby5xxTimeoutNetworkAndOther4xxMapToDataSourceRetryable() {
        // HTTP 500 + 成功包络 → 数据源异常
        var context = defaultContext()
        var service = makeService(context: { context })
        stubStatusAndNearby(status: energyStatusSnapshotJSON(),
                            nearby: energyNearbyPayload(),
                            nearbyHTTPStatus: 500,
                            nearbyEnvelopeCode: "000000")
        guard case let .error(f500)? = load(service) else { return XCTFail("500 → error") }
        XCTAssertEqual(f500, .dataSource)
        XCTAssertTrue(f500.isRetryable)

        // HTTP 500 非法响应体（解码失败）→ 数据源异常
        StubURLProtocol.reset()
        context = defaultContext()
        service = makeService(context: { context })
        stubStatusAndNearby(status: energyStatusSnapshotJSON(),
                            nearbyHTTPStatus: 500,
                            nearbyRawBody: Data("not-json".utf8))
        guard case let .error(f500Decode)? = load(service) else { return XCTFail("500 body → error") }
        XCTAssertEqual(f500Decode, .dataSource)

        // 其他 4xx（未知业务码）→ 数据源异常
        StubURLProtocol.reset()
        context = defaultContext()
        service = makeService(context: { context })
        stubStatusAndNearby(status: energyStatusSnapshotJSON(),
                            nearby: nil,
                            nearbyHTTPStatus: 400,
                            nearbyEnvelopeCode: "999999")
        guard case let .error(f400)? = load(service) else { return XCTFail("400 → error") }
        XCTAssertEqual(f400, .dataSource)

        // 4xx 透传业务码 105024 → 配置异常（不可重试，不显示重试按钮）
        StubURLProtocol.reset()
        context = defaultContext()
        service = makeService(context: { context })
        stubStatusAndNearby(status: energyStatusSnapshotJSON(),
                            nearby: nil,
                            nearbyHTTPStatus: 400,
                            nearbyEnvelopeCode: "105024")
        guard case let .error(f400Config)? = load(service) else { return XCTFail("400 105024 → error") }
        XCTAssertEqual(f400Config, .configError)
        XCTAssertFalse(f400Config.isRetryable)
        XCTAssertNil(f400Config.action)
        XCTAssertEqual(f400Config.messageKey, "service_energy_config_error")

        // 4xx 透传其他已知业务码：既有映射语义不变
        for (code, expected) in [("407011", ServiceEnergyFailure.invalidLocationParam),
                                 ("407018", .invalidParameter),
                                 ("100001", .invalidParameter),
                                 ("802002", .notLoggedIn),
                                 ("401202", .notBound)] {
            StubURLProtocol.reset()
            context = defaultContext()
            service = makeService(context: { context })
            stubStatusAndNearby(status: energyStatusSnapshotJSON(),
                                nearby: nil,
                                nearbyHTTPStatus: 400,
                                nearbyEnvelopeCode: code)
            switch load(service) {
            case let .error(actual)?:
                XCTAssertEqual(actual, expected, "4xx code \(code) 映射应保持不变")
            case .loginRequired? where expected == .notLoggedIn:
                break
            case .unbound? where expected == .notBound:
                break
            default:
                XCTFail("4xx code \(code) 状态异常")
            }
        }

        // 网络超时（TSP 请求 500 优先 → 数据源异常）；同时断言 nearby 未调用
        StubURLProtocol.reset()
        context = defaultContext()
        service = makeService(context: { context })
        stubStatusAndNearby(status: energyStatusSnapshotJSON(), statusCode: 500)
        guard case let .error(fStatus500)? = load(service) else { return XCTFail("TSP 500 → error") }
        XCTAssertEqual(fStatus500, .dataSource)
        XCTAssertEqual(StubURLProtocol.requests.count, 1)
    }
}
