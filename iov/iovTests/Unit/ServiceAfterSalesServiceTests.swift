//
//  ServiceAfterSalesServiceTests.swift
//  iovTests
//
//  Created by CR IOS-APP-DSN-CR-048 on 2026/12/30.
//

import XCTest
import Alamofire
@testable import iov

/// CR-048：AfterSalesAPI 契约、位置矩阵（零请求断言）、门店状态与错误重试。
final class ServiceAfterSalesServiceTests: XCTestCase {

    private let fixedNow = Date(timeIntervalSince1970: 1_800_000_000)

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

    private func makeService(context: @escaping () -> ServiceAfterSalesContext) -> RealServiceAfterSalesService {
        let client = makeStubbedAPIClient()
        return RealServiceAfterSalesService(
            afterSalesAPI: AfterSalesAPI(client: client),
            remoteControlAPI: RemoteControlAPI(client: client),
            contextProvider: context,
            now: { [fixedNow] in fixedNow }
        )
    }

    private func defaultContext(vin: String? = "LSVAA123456789012",
                                loggedIn: Bool = true) -> ServiceAfterSalesContext {
        ServiceAfterSalesContext(isLoggedIn: loggedIn,
                                 userId: loggedIn ? "user-1" : nil,
                                 vin: vin)
    }

    private func statusRequest(_ request: URLRequest) -> Bool {
        request.url?.path.hasPrefix("/api/mobile/remote-operation/v1/vehicles/") == true
            && request.url?.path.hasSuffix("/status") == true
    }

    private func listRequest(_ request: URLRequest) -> Bool {
        request.url?.path == "/api/mobile/service-network/v1/list"
    }

    private func queryItems(_ request: URLRequest) -> [String: String] {
        let items = URLComponents(url: request.url!, resolvingAgainstBaseURL: false)?.queryItems ?? []
        return Dictionary(uniqueKeysWithValues: items.map { ($0.name, $0.value ?? "") })
    }

    private func load(_ service: RealServiceAfterSalesService,
                      config: ServiceAfterSalesConfig = ServiceAfterSalesConfig()) -> ServiceAfterSalesState? {
        waitForAfterSalesState { completion in
            service.loadNearby(config: config, completion: completion)
        }
    }

    private func stubStatusAndList(status: [String: Any],
                                   statusCode: Int = 200,
                                   statusEnvelopeCode: String = "000000",
                                   list: Any? = [afterSalesStoreJSON()],
                                   listHTTPStatus: Int = 200,
                                   listEnvelopeCode: String = "000000",
                                   listRawBody: Data? = nil) {
        StubURLProtocol.handler = { request in
            let path = request.url?.path ?? ""
            if path.hasPrefix("/api/mobile/remote-operation/v1/vehicles/"),
               path.hasSuffix("/status") {
                if statusCode != 200 {
                    return StubURLProtocol.StubResponse(status: statusCode,
                                                        body: serviceEnvelope(data: nil, code: statusEnvelopeCode),
                                                        headers: ["Content-Type": "application/json"])
                }
                return .json(serviceEnvelope(data: status, code: statusEnvelopeCode))
            }
            if path == "/api/mobile/service-network/v1/list" {
                if let raw = listRawBody {
                    return StubURLProtocol.StubResponse(status: listHTTPStatus,
                                                        body: raw,
                                                        headers: ["Content-Type": "application/json"])
                }
                return StubURLProtocol.StubResponse(status: listHTTPStatus,
                                                    body: serviceEnvelope(data: list, code: listEnvelopeCode),
                                                    headers: ["Content-Type": "application/json"])
            }
            return .empty(status: 404)
        }
    }

    // MARK: - AfterSalesAPI 契约 / 本地拦截

    func testAfterSalesAPIListRequestPathQueryAndEncoding() async {
        let client = makeStubbedAPIClient()
        let api = AfterSalesAPI(client: client)
        StubURLProtocol.handler = { _ in
            .json(serviceEnvelope(data: [afterSalesStoreJSON()]))
        }
        let result = await api.list(lng: "121.4737", lat: "31.2304", radiusMeters: "5000")
        guard case .success(let metadata) = result else {
            return XCTFail("合法参数应发起请求并解码成功")
        }
        XCTAssertEqual(metadata.response.data?.first?.dealershipCode, "DC001")
        XCTAssertEqual(StubURLProtocol.requests.count, 1)
        let request = StubURLProtocol.requests[0]
        XCTAssertEqual(request.httpMethod, "GET")
        XCTAssertEqual(request.url?.path, "/api/mobile/service-network/v1/list")
        let query = queryItems(request)
        XCTAssertEqual(query["lng"], "121.4737")
        XCTAssertEqual(query["lat"], "31.2304")
        XCTAssertEqual(query["radiusMeters"], "5000")
        XCTAssertNil(query["radius"], "AFS list 使用 radiusMeters 而非能源 radius km")
    }

    func testAfterSalesAPIListLocalValidationBlocksRequest() async {
        let client = makeStubbedAPIClient()
        let api = AfterSalesAPI(client: client)
        StubURLProtocol.handler = { _ in .json(serviceEnvelope(data: [afterSalesStoreJSON()])) }

        let invalidQueries: [(String, String, String)] = [
            ("", "31.2304", "5000"),
            ("121.4737", "", "5000"),
            ("abc", "31.2304", "5000"),
            ("121.4737", "91", "5000"),
            ("121.4737", "31.2304", "99"),
            ("121.4737", "31.2304", "50001"),
            ("121.4737", "31.2304", "5000.5"),
            ("121.4737", "31.2304", "")
        ]
        for (lng, lat, radius) in invalidQueries {
            let result = await api.list(lng: lng, lat: lat, radiusMeters: radius)
            guard case .failure = result else {
                XCTFail("非法参数应在本地拦截: \(lng), \(lat), \(radius)")
                continue
            }
        }
        let storeEmpty = await api.store(dealershipCode: "  ")
        guard case .failure = storeEmpty else { return XCTFail("空 dealershipCode 本地拦截") }
        XCTAssertTrue(StubURLProtocol.requests.isEmpty, "本地拦截零请求")
    }

    func testAfterSalesAPIStorePathSegmentPercentEncoded() async {
        let client = makeStubbedAPIClient()
        let api = AfterSalesAPI(client: client)
        StubURLProtocol.handler = { _ in
            .json(serviceEnvelope(data: afterSalesStoreJSON(dealershipCode: "DC/001")))
        }
        let result = await api.store(dealershipCode: " DC/001 ")
        guard case .success(let metadata) = result else {
            return XCTFail("详情应成功")
        }
        XCTAssertEqual(metadata.response.data?.dealershipCode, "DC/001")
        let absolute = StubURLProtocol.requests.first?.url?.absoluteString ?? ""
        XCTAssertTrue(absolute.contains("/api/mobile/service-network/v1/DC%2F001"), "路径段必须百分号编码: \(absolute)")
    }

    // MARK: - 位置矩阵 / 零请求

    func testFreshBranchUsesLastLocationThenAFSListWithIntegerMeters() {
        let context = defaultContext()
        let service = makeService(context: { context })
        stubStatusAndList(status: energyStatusSnapshotJSON(),
                          list: [
                            afterSalesStoreJSON(dealershipCode: "DC_NEAR", name: "最近门店", distanceMeters: 500),
                            afterSalesStoreJSON(dealershipCode: "DC_FAR", name: "较远门店", distanceMeters: 3000)
                          ])
        let config = ServiceAfterSalesConfig(radiusMeters: 8000)
        guard case let .content(content)? = load(service, config: config) else {
            return XCTFail("FRESH 分支应返回 content")
        }
        XCTAssertEqual(content.nearestStore?.dealershipCode, "DC_NEAR", "第一条为最近门店")
        XCTAssertEqual(content.stores.map(\.dealershipCode), ["DC_NEAR", "DC_FAR"])
        XCTAssertEqual(content.stores.map(\.distanceMeters), [500, 3000])
        XCTAssertEqual(content.config.radiusMeters, 8000)
        XCTAssertFalse(content.location.isStale)
        XCTAssertEqual(content.location.latitude, 31.2304, accuracy: 0.000001)
        XCTAssertEqual(content.location.longitude, 121.4737, accuracy: 0.000001)

        let requests = StubURLProtocol.requests
        XCTAssertEqual(requests.count, 2, "FRESH：1 次 TSP status + 1 次 AFS list")
        XCTAssertTrue(statusRequest(requests[0]))
        XCTAssertTrue(listRequest(requests[1]))
        let query = queryItems(requests[1])
        XCTAssertEqual(query["lng"], "121.4737")
        XCTAssertEqual(query["lat"], "31.2304")
        XCTAssertEqual(query["radiusMeters"], "8000")
    }

    func testRadiusMetersPropagatesDirectlyForBoundaries() {
        for (meters, expected) in [(100, "100"), (5000, "5000"), (50000, "50000")] {
            StubURLProtocol.reset()
            let context = defaultContext()
            let service = makeService(context: { context })
            stubStatusAndList(status: energyStatusSnapshotJSON())
            guard case .content? = load(service, config: ServiceAfterSalesConfig(radiusMeters: meters)) else {
                XCTFail("应返回 content")
                continue
            }
            guard let list = StubURLProtocol.requests.first(where: listRequest) else {
                XCTFail("缺少 list 请求")
                continue
            }
            XCTAssertEqual(queryItems(list)["radiusMeters"], expected)
            XCTAssertNil(queryItems(list)["radius"])
        }
    }

    func testNotLoggedInMakesZeroRequests() {
        let context = defaultContext(loggedIn: false)
        let service = makeService(context: { context })
        stubStatusAndList(status: energyStatusSnapshotJSON())
        XCTAssertEqual(load(service), .loginRequired)
        XCTAssertTrue(StubURLProtocol.requests.isEmpty, "未登录零 TSP / 零门店查询")
    }

    func testUnboundWithoutVinMakesZeroRequests() {
        for vin in [nil, "", "   "] {
            StubURLProtocol.reset()
            let context = defaultContext(vin: vin)
            let service = makeService(context: { context })
            stubStatusAndList(status: energyStatusSnapshotJSON())
            XCTAssertEqual(load(service), .unbound)
            XCTAssertTrue(StubURLProtocol.requests.isEmpty, "未绑定车辆零 TSP / 零门店查询")
        }
    }

    func testLocationUnauthorizedCallsStatusOnlyAndNeverList() {
        let context = defaultContext()
        let service = makeService(context: { context })
        stubStatusAndList(status: energyStatusSnapshotJSON(latitude: nil,
                                                           longitude: nil,
                                                           quality: "UNKNOWN",
                                                           collectedAt: nil,
                                                           expiresAt: nil,
                                                           reasonCode: "PRIVACY_NOT_GRANTED"))
        XCTAssertEqual(load(service), .locationUnauthorized)
        let requests = StubURLProtocol.requests
        XCTAssertEqual(requests.count, 1, "未授权位置只调 TSP status，不调 list")
        XCTAssertTrue(statusRequest(requests[0]))
        XCTAssertEqual(requests.filter(listRequest).count, 0)
    }

    func testLocationUnavailableCallsStatusOnlyAndNeverList() {
        let snapshots = [
            energyStatusSnapshotJSON(latitude: nil, longitude: nil, quality: "UNKNOWN",
                                     collectedAt: nil, expiresAt: nil, reasonCode: nil),
            energyStatusSnapshotJSON(latitude: 31.23, longitude: 121.47, quality: "INVALID"),
            energyStatusSnapshotJSON(includeLocationFields: false)
        ]
        for snapshot in snapshots {
            StubURLProtocol.reset()
            let context = defaultContext()
            let service = makeService(context: { context })
            stubStatusAndList(status: snapshot)
            XCTAssertEqual(load(service), .locationUnavailable)
            let requests = StubURLProtocol.requests
            XCTAssertEqual(requests.count, 1, "位置不可用只调 TSP status，不调 list")
            XCTAssertTrue(statusRequest(requests[0]))
            XCTAssertEqual(requests.filter(listRequest).count, 0)
        }
    }

    func testStaleUsesLastKnownLocationAndSurfacesCollectedAt() {
        let context = defaultContext()
        let service = makeService(context: { context })
        stubStatusAndList(status: energyStatusSnapshotJSON(quality: "STALE",
                                                           collectedAt: "2026-12-28T09:00:00Z",
                                                           expiresAt: "2026-12-28T10:00:00Z"))
        guard case let .content(content)? = load(service) else {
            return XCTFail("STALE 应按车辆最后位置正常返回 content，不阻断")
        }
        XCTAssertTrue(content.location.isStale)
        XCTAssertEqual(content.location.quality, .stale)
        XCTAssertEqual(content.location.collectedAt, TspManager.parseTimestamp(from: "2026-12-28T09:00:00Z"))
        XCTAssertEqual(content.nearestStore?.dealershipCode, "DC001")
        XCTAssertEqual(StubURLProtocol.requests.count, 2)
        XCTAssertEqual(StubURLProtocol.requests.filter(listRequest).count, 1)
        XCTAssertFalse(StubURLProtocol.requests.contains { ($0.url?.path ?? "").contains("/status/refresh") })
    }

    func testReadSideExpiredValidLocationAlsoUsesLastKnownLocation() {
        let context = defaultContext()
        let service = makeService(context: { context })
        stubStatusAndList(status: energyStatusSnapshotJSON(quality: "VALID",
                                                           collectedAt: "2026-12-28T09:00:00Z",
                                                           expiresAt: "2026-12-28T10:00:00Z"))
        guard case let .content(content)? = load(service) else {
            return XCTFail("读侧派生 STALE 应正常展示")
        }
        XCTAssertTrue(content.location.isStale)
        XCTAssertEqual(content.location.collectedAt, TspManager.parseTimestamp(from: "2026-12-28T09:00:00Z"))
    }

    // MARK: - 错误映射 / 空态 / 门店状态

    func testEmptyListIsEmptyStateNotError() {
        let context = defaultContext()
        let service = makeService(context: { context })
        stubStatusAndList(status: energyStatusSnapshotJSON(), list: [])
        XCTAssertEqual(load(service), .empty)
        XCTAssertEqual(StubURLProtocol.requests.filter(listRequest).count, 1)
    }

    func testTSP401202MapsToUnboundAnd401MapsToLoginRequired() {
        var context = defaultContext()
        var service = makeService(context: { context })
        stubStatusAndList(status: energyStatusSnapshotJSON(), statusEnvelopeCode: "401202")
        XCTAssertEqual(load(service), .unbound)
        XCTAssertEqual(StubURLProtocol.requests.count, 1)
        XCTAssertEqual(StubURLProtocol.requests.filter(listRequest).count, 0)

        StubURLProtocol.reset()
        context = defaultContext()
        service = makeService(context: { context })
        StubURLProtocol.handler = { _ in
            StubURLProtocol.StubResponse(status: 401, body: Data(), headers: ["Content-Type": "application/json"])
        }
        XCTAssertEqual(load(service), .loginRequired)
        XCTAssertEqual(StubURLProtocol.requests.count, 1)
        XCTAssertEqual(StubURLProtocol.requests.filter(listRequest).count, 0)
    }

    func testListErrorStatesAreRetryableAndNeverFakeEmpty() {
        let cases: [(list: Any?, httpStatus: Int, code: String, raw: Data?, expected: ServiceAfterSalesFailure)] = [
            (nil, 200, "501005", nil, .dataSource),
            (nil, 200, "501011", nil, .invalidParameter),
            (nil, 500, "000000", nil, .dataSource),
            (nil, 200, "000000", Data("not-json".utf8), .invalidResponse)
        ]
        for testCase in cases {
            StubURLProtocol.reset()
            let context = defaultContext()
            let service = makeService(context: { context })
            stubStatusAndList(status: energyStatusSnapshotJSON(),
                              list: testCase.list,
                              listHTTPStatus: testCase.httpStatus,
                              listEnvelopeCode: testCase.code,
                              listRawBody: testCase.raw)
            guard case let .error(failure)? = load(service) else {
                XCTFail("错误应进入 error 而非 empty: \(testCase.code)")
                continue
            }
            XCTAssertEqual(failure, testCase.expected)
            XCTAssertTrue(failure.isRetryable, "查询异常 / 网络 / 解码错误应可重试")
            XCTAssertEqual(failure.messageKey, "service_after_sales_error")
        }
    }

    func testList401RequiresLoginAndStoreErrorMapping() {
        var context = defaultContext()
        var service = makeService(context: { context })
        stubStatusAndList(status: energyStatusSnapshotJSON(),
                          list: nil,
                          listHTTPStatus: 401,
                          listEnvelopeCode: "")
        XCTAssertEqual(load(service), .loginRequired)
        XCTAssertEqual(StubURLProtocol.requests.filter(listRequest).count, 1)

        StubURLProtocol.reset()
        StubURLProtocol.handler = { _ in
            .json(serviceEnvelope(data: nil, code: "501005"))
        }
        let client = makeStubbedAPIClient()
        let api = AfterSalesAPI(client: client)
        context = defaultContext()
        service = RealServiceAfterSalesService(afterSalesAPI: api,
                                               remoteControlAPI: RemoteControlAPI(client: client),
                                               contextProvider: { context })
        let dataSource = waitForAfterSalesStore { service.loadStore(dealershipCode: "DC001", completion: $0) }
        XCTAssertEqual(dataSource?.afterSalesFailureValue, .dataSource)
        XCTAssertTrue(dataSource?.afterSalesFailureValue?.isRetryable == true)

        StubURLProtocol.reset()
        StubURLProtocol.handler = { _ in
            StubURLProtocol.StubResponse(status: 200,
                                         body: Data("bad-json".utf8),
                                         headers: ["Content-Type": "application/json"])
        }
        let decode = waitForAfterSalesStore { service.loadStore(dealershipCode: "DC002", completion: $0) }
        XCTAssertEqual(decode?.afterSalesFailureValue, .invalidResponse)
        XCTAssertTrue(decode?.afterSalesFailureValue?.isRetryable == true)
    }

    func testStoreStatusesDistanceDisplayLabelAndBookingAvailability() {
        let context = defaultContext()
        let service = makeService(context: { context })
        let stores = [
            afterSalesStoreJSON(dealershipCode: "DC_TRUE",
                                displayLabel: "营业中",
                                canInitiateBooking: true,
                                distanceMeters: 4321),
            afterSalesStoreJSON(dealershipCode: "DC_FALSE",
                                displayLabel: NSNull(),
                                canInitiateBooking: false,
                                distanceMeters: 5300),
            afterSalesStoreJSON(dealershipCode: "DC_NULL",
                                displayLabel: nil,
                                canInitiateBooking: NSNull(),
                                distanceMeters: NSNull()),
            afterSalesStoreJSON(dealershipCode: "DC_UNKNOWN",
                                canInitiateBooking: "unknown-state",
                                distanceMeters: "900")
        ]
        stubStatusAndList(status: energyStatusSnapshotJSON(), list: stores)
        guard case let .content(content)? = load(service) else { return XCTFail("应返回 content") }
        XCTAssertEqual(content.stores.map(\.dealershipCode), ["DC_TRUE", "DC_FALSE", "DC_NULL", "DC_UNKNOWN"])
        XCTAssertEqual(content.nearestStore?.dealershipCode, "DC_TRUE")

        let first = content.stores[0]
        XCTAssertTrue(first.isBookingAvailable)
        XCTAssertEqual(first.distanceMeters, 4321, "distanceMeters 唯一权威，不二次计算")
        XCTAssertEqual(ServiceAfterSalesPresenter.distanceDisplayText(meters: first.distanceMeters), "4.3 km")
        XCTAssertEqual(first.displayLabel, "营业中")

        let second = content.stores[1]
        XCTAssertFalse(second.isBookingAvailable)
        XCTAssertNil(second.displayLabel, "displayLabel 缺失不编造")
        XCTAssertEqual(ServiceAfterSalesPresenter.distanceDisplayText(meters: second.distanceMeters), "5.3 km")

        let third = content.stores[2]
        XCTAssertFalse(third.isBookingAvailable, "canInitiateBooking=nil 视为不可预约")
        XCTAssertNil(third.distanceMeters)
        XCTAssertEqual(ServiceAfterSalesPresenter.distanceText(meters: nil), nil)
        XCTAssertFalse(ServiceAfterSalesPresenter.distanceDisplayText(meters: nil).isEmpty,
                       "缺失距离展示占位文案")

        let fourth = content.stores[3]
        XCTAssertFalse(fourth.isBookingAvailable, "未知状态不可预约")
        XCTAssertEqual(fourth.distanceMeters, 900)
    }

    func testStoreDetailSuccessNotFoundAndLoginGate() {
        let client = makeStubbedAPIClient()
        let api = AfterSalesAPI(client: client)
        StubURLProtocol.reset()
        StubURLProtocol.handler = { request in
            if request.url?.path.contains("DC_404") == true {
                return .json(serviceEnvelope(data: nil, code: "501001"))
            }
            if request.url?.path.contains("DC_HIDDEN") == true {
                return .json(serviceEnvelope(data: afterSalesStoreJSON(dealershipCode: "DC_HIDDEN",
                                                                       effectiveVisible: false)))
            }
            return .json(serviceEnvelope(data: afterSalesStoreJSON(dealershipCode: "DC001")))
        }
        var context = defaultContext()
        let service = RealServiceAfterSalesService(afterSalesAPI: api,
                                                   remoteControlAPI: RemoteControlAPI(client: client),
                                                   contextProvider: { context })
        let ok = waitForAfterSalesStore { service.loadStore(dealershipCode: "DC001", completion: $0) }
        guard case let .success(store)? = ok else { return XCTFail("详情应成功") }
        XCTAssertEqual(store.dealershipCode, "DC001")
        XCTAssertEqual(store.name, "示例售后门店")
        XCTAssertEqual(store.businessHours, "09:00-18:00")
        XCTAssertEqual(store.capabilityCodes, ["MAINTENANCE", "REPAIR"])

        let notFound = waitForAfterSalesStore { service.loadStore(dealershipCode: "DC_404", completion: $0) }
        XCTAssertEqual(notFound?.afterSalesFailureValue, .notFound)
        let hidden = waitForAfterSalesStore { service.loadStore(dealershipCode: "DC_HIDDEN", completion: $0) }
        XCTAssertEqual(hidden?.afterSalesFailureValue, .notFound, "effectiveVisible=false 按不可用")

        StubURLProtocol.reset()
        StubURLProtocol.handler = { _ in
            StubURLProtocol.StubResponse(status: 401, body: Data(), headers: ["Content-Type": "application/json"])
        }
        let unauthorized = waitForAfterSalesStore { service.loadStore(dealershipCode: "DC401", completion: $0) }
        XCTAssertEqual(unauthorized?.afterSalesFailureValue, .unauthorized)

        // 未登录本地零请求
        StubURLProtocol.reset()
        context = defaultContext(loggedIn: false)
        let localUnauthorized = waitForAfterSalesStore { service.loadStore(dealershipCode: "DC001", completion: $0) }
        XCTAssertEqual(localUnauthorized?.afterSalesFailureValue, .unauthorized)
        XCTAssertTrue(StubURLProtocol.requests.isEmpty)
    }
}

private extension Result where Failure == ServiceAfterSalesFailure {
    var afterSalesFailureValue: ServiceAfterSalesFailure? {
        if case let .failure(error) = self { return error }
        return nil
    }
}
