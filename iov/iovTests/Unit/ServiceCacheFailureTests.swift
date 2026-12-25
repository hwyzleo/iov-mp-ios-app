//
//  ServiceCacheFailureTests.swift
//  iovTests
//
//  Created by CR IOS-APP-DSN-CR-044 on 2026/12/25.
//

import XCTest
import Alamofire
@testable import iov

/// CR-044：服务错误码分类、ETag/304 语义、上下文键控缓存与真实服务兜底。
final class ServiceCacheFailureTests: XCTestCase {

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

    // MARK: - 失败分类

    func testServiceFailureCodeClassification() {
        XCTAssertEqual(ServiceFailure.from(code: "105024"), .invalidArgument)
        XCTAssertEqual(ServiceFailure.from(code: "105025"), .pageUnavailable)
        XCTAssertEqual(ServiceFailure.from(code: "105026"), .conflict)
        XCTAssertEqual(ServiceFailure.from(code: "105027"), .conflict)
        XCTAssertEqual(ServiceFailure.from(code: "105028"), .conflict)
        XCTAssertEqual(ServiceFailure.from(code: "105029"), .conflict)
        XCTAssertEqual(ServiceFailure.from(code: "105030"), .temporarilyUnavailable)
        XCTAssertEqual(ServiceFailure.from(code: "105099"), .unknown, "未识别 105xxx 统一兜底")
        XCTAssertEqual(ServiceFailure.from(code: ""), .invalidResponse)
        XCTAssertEqual(ServiceFailure.from(code: "000000"), .invalidResponse)

        XCTAssertEqual(ServiceFailure.from(statusCode: 401, code: "anything"), .unauthorized)
        XCTAssertEqual(ServiceFailure.from(statusCode: 503, code: ""), .temporarilyUnavailable)
        XCTAssertEqual(ServiceFailure.from(statusCode: 404, code: ""), .pageUnavailable)
        XCTAssertEqual(ServiceFailure.from(statusCode: 200, code: "701304"), .unauthorized)
        XCTAssertEqual(ServiceFailure.from(statusCode: 200, code: "701403"), .unauthorized)
        XCTAssertEqual(ServiceFailure.from(statusCode: 200, code: "SGW-401001"), .unauthorized)
        XCTAssertEqual(ServiceFailure.from(statusCode: 200, code: "401123"), .unauthorized)
    }

    func testServiceFailureErrorLayerClassification() {
        let decodeError = NSError(domain: "NetworkAPIError", code: 0)
        XCTAssertEqual(ServiceFailure.from(error: decodeError), .invalidResponse)

        let timeout = NSError(domain: NSURLErrorDomain, code: NSURLErrorTimedOut)
        XCTAssertEqual(ServiceFailure.from(error: timeout), .network)

        XCTAssertEqual(ServiceFailure.from(error: AuthError.sessionExpired), .unauthorized)
        XCTAssertEqual(ServiceFailure.from(error: AuthError.networkUnavailable), .unknown)

        XCTAssertTrue(ServiceFailure.unauthorized.requiresSessionExpiry)
        XCTAssertFalse(ServiceFailure.network.requiresSessionExpiry)
        XCTAssertFalse(ServiceFailure.unauthorized.allowsDefaultFallback)
        XCTAssertTrue(ServiceFailure.network.allowsDefaultFallback)
        XCTAssertTrue(ServiceFailure.temporarilyUnavailable.isRetryable)
        XCTAssertTrue(ServiceFailure.network.isRetryable)
        XCTAssertFalse(ServiceFailure.unauthorized.isRetryable)
        XCTAssertTrue(ServiceFailure.from(code: "105024").messageKey.contains("invalid_argument"))
        XCTAssertFalse(ServiceFailure.from(code: "105099").messageKey.contains("105099"))
    }

    // MARK: - ETag / 304 / 动态组件语义

    func testETagDerivationAndDynamicComponentConditionalGate() {
        XCTAssertEqual(ServiceCachePolicy.deriveETag(from: "sr_1"), "\"sr_1\"")
        XCTAssertNil(ServiceCachePolicy.deriveETag(from: "  "))
        XCTAssertTrue(ServiceCachePolicy.isDynamicDataComponent(type: "SERVICE_DYNAMIC_CHARGE"))
        XCTAssertTrue(ServiceCachePolicy.isDynamicDataComponent(type: "service_live_data"))
        XCTAssertFalse(ServiceCachePolicy.isDynamicDataComponent(type: "SERVICE_GRID"))
        XCTAssertFalse(ServiceCachePolicy.isDynamicDataComponent(type: nil))

        let staticPage = makeServicePageState(releaseId: "sr_static")
        XCTAssertTrue(ServiceCachePolicy.allowsConditionalGET(for: staticPage))
        XCTAssertEqual(ServiceCachePolicy.etag(for: staticPage), "\"sr_static\"")

        let dynamicPage = makeServicePageState(releaseId: "sr_dynamic", hasDynamicDataComponent: true)
        XCTAssertFalse(ServiceCachePolicy.allowsConditionalGET(for: dynamicPage))
        XCTAssertNil(ServiceCachePolicy.etag(for: dynamicPage))

        let dynamicComponent = ServiceComponentViewState(id: "dyn",
                                                         sortNo: 1,
                                                         titleKey: nil,
                                                         content: .notice(bodyKey: "service_empty"),
                                                         rawType: "SERVICE_DYNAMIC_CHARGE",
                                                         isDynamicData: true)
        let mixedPage = makeServicePageState(releaseId: "sr_mixed", components: [dynamicComponent])
        XCTAssertFalse(ServiceCachePolicy.allowsConditionalGET(for: mixedPage))
    }

    func testContextKeyedCacheIsolationAndNotModifiedReuseValidation() {
        let cache = ServicePageCache()
        let anonymous = makeServiceContext(isLoggedIn: false, userId: nil)
        let userA = makeServiceContext(isLoggedIn: true, userId: "user-a")
        let userB = makeServiceContext(isLoggedIn: true, userId: "user-b")
        XCTAssertNotEqual(anonymous, userA)
        XCTAssertNotEqual(userA, userB)
        XCTAssertNotEqual(userA, ServicePageContext(isLoggedIn: true, userId: "user-a", regionCode: "310000",
                                                    appVersion: "1.0", clientId: "iphone-capp"))

        let pageA = makeServicePageState(releaseId: "sr_a")
        let pageB = makeServicePageState(releaseId: "sr_b")
        cache.store(pageA, for: userA)
        cache.store(pageB, for: userB)

        XCTAssertEqual(cache.entry(for: userA)?.page.releaseId, "sr_a")
        XCTAssertEqual(cache.entry(for: userB)?.page.releaseId, "sr_b")
        XCTAssertNil(cache.entry(for: anonymous), "缓存不得跨身份复用")
        XCTAssertEqual(ServiceCachePolicy.conditionalTag(for: cache.entry(for: userA)), "\"sr_a\"")

        let entryA = cache.entry(for: userA)
        XCTAssertTrue(ServiceCachePolicy.canReuseNotModified(cached: entryA,
                                                             context: userA,
                                                             responseETag: "\"sr_a\""))
        XCTAssertTrue(ServiceCachePolicy.canReuseNotModified(cached: entryA,
                                                             context: userA,
                                                             responseETag: nil))
        XCTAssertFalse(ServiceCachePolicy.canReuseNotModified(cached: entryA,
                                                              context: userB,
                                                              responseETag: "\"sr_a\""),
                       "不同上下文不得复用 304")
        XCTAssertFalse(ServiceCachePolicy.canReuseNotModified(cached: entryA,
                                                              context: userA,
                                                              responseETag: "\"sr_other\""),
                       "304 ETag 与命中版本不一致不得复用")

        let dynamicEntry = ServicePageCache.Entry(context: userA,
                                                  page: makeServicePageState(releaseId: "sr_dyn",
                                                                             hasDynamicDataComponent: true),
                                                  etag: "\"sr_dyn\"")
        XCTAssertNil(ServiceCachePolicy.conditionalTag(for: dynamicEntry))
        XCTAssertFalse(ServiceCachePolicy.canReuseNotModified(cached: dynamicEntry,
                                                              context: userA,
                                                              responseETag: "\"sr_dyn\""))
    }

    // MARK: - 真实服务：条件请求 / 上下文隔离 / 兜底

    func testRealServiceConditionalGET304AndReleaseIdChangeReload() {
        let cache = ServicePageCache()
        var context = makeServiceContext(isLoggedIn: true, userId: "user-1")
        var expiryCount = 0
        let service = RealServiceService(api: ServiceAPI(client: makeStubbedAPIClient()),
                                         cache: cache,
                                         contextProvider: { context },
                                         sessionExpiryHandler: { expiryCount += 1 })

        var releaseToServe = "sr_1"
        StubURLProtocol.handler = { _ in
            .json(serviceEnvelope(data: self.servicePageFixture(releaseId: releaseToServe)))
        }

        let first = waitServiceResult { service.loadCurrentPage(completion: $0) }
        guard case let .success(outcome1) = first else { return XCTFail("首次加载应成功") }
        XCTAssertEqual(outcome1.source, .network)
        XCTAssertEqual(outcome1.page.releaseId, "sr_1")
        XCTAssertEqual(outcome1.etag, "\"sr_1\"")
        XCTAssertTrue(outcome1.page.hasRenderableComponent)
        XCTAssertNil(StubURLProtocol.requests.first?.value(forHTTPHeaderField: "If-None-Match"))
        XCTAssertEqual(StubURLProtocol.requests.first?.url?.path, "/api/mobile/service/v1/pages/current")

        // 同上下文二次请求：携带由 releaseId 派生的 If-None-Match，304 复用同版本缓存
        StubURLProtocol.reset()
        StubURLProtocol.handler = { _ in
            StubURLProtocol.StubResponse(status: 304,
                                         body: Data(),
                                         headers: ["ETag": "\"sr_1\""])
        }
        let second = waitServiceResult { service.loadCurrentPage(completion: $0) }
        guard case let .success(outcome2) = second else { return XCTFail("304 应成功") }
        XCTAssertTrue(outcome2.isNotModified)
        XCTAssertEqual(outcome2.source, .cache)
        XCTAssertEqual(outcome2.page.releaseId, "sr_1")
        XCTAssertEqual(StubURLProtocol.requests.first?.value(forHTTPHeaderField: "If-None-Match"), "\"sr_1\"")

        // releaseId 变化：服务端 200 返回新版本 → 整页重载并替换同上下文缓存
        StubURLProtocol.reset()
        releaseToServe = "sr_2"
        StubURLProtocol.handler = { _ in
            .json(serviceEnvelope(data: self.servicePageFixture(releaseId: "sr_2")))
        }
        let third = waitServiceResult { service.loadCurrentPage(completion: $0) }
        guard case let .success(outcome3) = third else { return XCTFail("新版本应成功") }
        XCTAssertFalse(outcome3.isNotModified)
        XCTAssertEqual(outcome3.source, .network)
        XCTAssertEqual(outcome3.page.releaseId, "sr_2")
        XCTAssertEqual(StubURLProtocol.requests.first?.value(forHTTPHeaderField: "If-None-Match"), "\"sr_1\"")
        XCTAssertEqual(cache.entry(for: context)?.page.releaseId, "sr_2")

        // 账号切换：不同上下文不带上一账号的 If-None-Match，不复用旧缓存
        StubURLProtocol.reset()
        context = makeServiceContext(isLoggedIn: true, userId: "user-2")
        releaseToServe = "sr_3"
        StubURLProtocol.handler = { _ in
            .json(serviceEnvelope(data: self.servicePageFixture(releaseId: "sr_3")))
        }
        let fourth = waitServiceResult { service.loadCurrentPage(completion: $0) }
        guard case let .success(outcome4) = fourth else { return XCTFail("账号切换应成功") }
        XCTAssertEqual(outcome4.page.releaseId, "sr_3")
        XCTAssertNil(StubURLProtocol.requests.first?.value(forHTTPHeaderField: "If-None-Match"))
        XCTAssertEqual(cache.entry(for: context)?.page.releaseId, "sr_3")
        XCTAssertEqual(cache.entry(for: makeServiceContext(isLoggedIn: true, userId: "user-1"))?.page.releaseId, "sr_2")
        XCTAssertEqual(expiryCount, 0)
    }

    func testRealServiceDisablesConditionalRequestWhenCacheHasDynamicComponent() {
        let cache = ServicePageCache()
        let context = makeServiceContext(isLoggedIn: true, userId: "user-1")
        let dynamicPage = makeServicePageState(releaseId: "sr_dynamic",
                                              hasDynamicDataComponent: true)
        cache.store(dynamicPage, for: context)

        StubURLProtocol.handler = { _ in
            .json(serviceEnvelope(data: self.servicePageFixture(releaseId: "sr_new")))
        }
        let service = RealServiceService(api: ServiceAPI(client: makeStubbedAPIClient()),
                                         cache: cache,
                                         contextProvider: { context },
                                         sessionExpiryHandler: {})
        let result = waitServiceResult { service.loadCurrentPage(completion: $0) }
        guard case let .success(outcome) = result else { return XCTFail("应成功加载新页") }
        XCTAssertEqual(outcome.page.releaseId, "sr_new")
        XCTAssertNil(StubURLProtocol.requests.first?.value(forHTTPHeaderField: "If-None-Match"),
                     "含动态组件缓存不得发送 If-None-Match")
    }

    func testRealServiceParametersAndHeadersCarryNoForbiddenContext() {
        let context = makeServiceContext(isLoggedIn: true, userId: "user-1")
        let service = RealServiceService(api: ServiceAPI(client: makeStubbedAPIClient()),
                                         cache: ServicePageCache(),
                                         contextProvider: { context },
                                         sessionExpiryHandler: {})
        StubURLProtocol.handler = { _ in
            .json(serviceEnvelope(data: self.servicePageFixture(releaseId: "sr_ctx")))
        }
        let result = waitServiceResult { service.loadCurrentPage(completion: $0) }
        guard case .success = result else { return XCTFail("应成功") }

        let request = StubURLProtocol.requests.first
        XCTAssertEqual(request?.httpMethod, "GET")
        XCTAssertEqual(request?.url?.path, "/api/mobile/service/v1/pages/current")
        let queryItems = URLComponents(url: request!.url!, resolvingAgainstBaseURL: false)?.queryItems ?? []
        XCTAssertTrue(queryItems.isEmpty, "服务页请求不得携带定向查询参数")

        for header in ["X-Client-Id", "X-Device-Id", "X-Client-Type"] {
            XCTAssertNotNil(request?.value(forHTTPHeaderField: header), "应保留标准头 \(header)")
        }
        let forbiddenHeaders = ["X-Account-Id", "X-User-Id", "X-Owner-Id", "X-Vehicle-Id",
                                "X-Vin", "X-Model-Code", "X-Region-Code", "X-Ab-Bucket",
                                "regionCode", "ownerId", "vehicleId", "vin", "bucket"]
        for header in forbiddenHeaders {
            XCTAssertNil(request?.value(forHTTPHeaderField: header), "不得携带未授权上下文头 \(header)")
        }
        let forbiddenQuery = ["ownerId", "boundVehicle", "vehicleId", "vin", "modelCode",
                              "regionCode", "abBucket", "bucket", "userId", "accountId"]
        for name in forbiddenQuery {
            XCTAssertFalse(queryItems.contains { $0.name == name }, "不得携带定向参数 \(name)")
        }
        XCTAssertNil(request?.httpBody)
    }

    func testRealServiceFallsBackToCacheOrDefaultOnTransportAndBusinessFailures() {
        let context = makeServiceContext(isLoggedIn: false, userId: nil)
        let cache = ServicePageCache()

        // 1) 网络/解析失败无缓存 → 回退默认配置
        var service = RealServiceService(api: ServiceAPI(client: makeStubbedAPIClient()),
                                         cache: cache,
                                         contextProvider: { context },
                                         sessionExpiryHandler: {})
        StubURLProtocol.handler = { _ in
            StubURLProtocol.StubResponse(status: 200,
                                         body: Data("not-json".utf8),
                                         headers: ["Content-Type": "application/json"])
        }
        var result = waitServiceResult { service.loadCurrentPage(completion: $0) }
        guard case let .success(defaultOutcome) = result else { return XCTFail("解析失败应回退默认配置") }
        XCTAssertEqual(defaultOutcome.source, .defaultConfig)
        XCTAssertEqual(defaultOutcome.failure, .invalidResponse)
        XCTAssertTrue(defaultOutcome.page.components.flatMap { component -> [ServiceItemViewState] in
            if case let .grid(_, items) = component.content { return items }
            return []
        }.contains { $0.entryKey == "roadside_assistance" }, "解析失败仍保留强兜底入口")

        // 2) 有缓存时解析失败 → 回退最近真实缓存
        StubURLProtocol.reset()
        StubURLProtocol.handler = { _ in
            .json(serviceEnvelope(data: self.servicePageFixture(releaseId: "sr_cached")))
        }
        result = waitServiceResult { service.loadCurrentPage(completion: $0) }
        guard case let .success(cachedSeed) = result else { return XCTFail("缓存种子应成功") }
        XCTAssertEqual(cachedSeed.source, .network)

        StubURLProtocol.reset()
        StubURLProtocol.handler = { _ in
            StubURLProtocol.StubResponse(status: 200, body: Data(), headers: ["Content-Type": "application/json"])
        }
        result = waitServiceResult { service.loadCurrentPage(completion: $0) }
        guard case let .success(cacheOutcome) = result else { return XCTFail("失败应回退缓存") }
        XCTAssertEqual(cacheOutcome.source, .cache)
        XCTAssertEqual(cacheOutcome.failure, .invalidResponse)
        XCTAssertEqual(cacheOutcome.page.releaseId, "sr_cached")

        // 3) 业务码分类与回退
        let cases: [(String, ServiceFailure)] = [
            ("105024", .invalidArgument),
            ("105025", .pageUnavailable),
            ("105026", .conflict),
            ("105027", .conflict),
            ("105028", .conflict),
            ("105029", .conflict),
            ("105030", .temporarilyUnavailable),
            ("105099", .unknown)
        ]
        for (code, expected) in cases {
            StubURLProtocol.reset()
            let freshCache = ServicePageCache()
            let freshContext = makeServiceContext(isLoggedIn: true, userId: "user-\(code)")
            service = RealServiceService(api: ServiceAPI(client: makeStubbedAPIClient()),
                                         cache: freshCache,
                                         contextProvider: { freshContext },
                                         sessionExpiryHandler: {})
            StubURLProtocol.handler = { _ in
                .json(serviceEnvelope(data: nil, code: code))
            }
            let outcome = waitServiceResult { service.loadCurrentPage(completion: $0) }
            guard case let .success(fallback) = outcome else {
                XCTFail("业务码 \(code) 应走默认兜底而非直接失败")
                continue
            }
            XCTAssertEqual(fallback.failure, expected, "业务码 \(code) 分类错误")
            XCTAssertEqual(fallback.source, .defaultConfig)
            XCTAssertTrue(fallback.page.hasRenderableComponent)
        }

        // 4) 配置为空 / 全部未知组件 → 回退默认配置
        for payload in [servicePageJSON(releaseId: "sr_empty", components: []),
                        servicePageJSON(releaseId: "sr_unknown", components: [
                            serviceComponentJSON("unknown", type: "SERVICE_UNKNOWN", sortNo: 10, items: [])
                        ])] {
            StubURLProtocol.reset()
            let freshCache = ServicePageCache()
            let freshContext = makeServiceContext(isLoggedIn: true, userId: "user-empty")
            service = RealServiceService(api: ServiceAPI(client: makeStubbedAPIClient()),
                                         cache: freshCache,
                                         contextProvider: { freshContext },
                                         sessionExpiryHandler: {})
            StubURLProtocol.handler = { _ in .json(serviceEnvelope(data: payload)) }
            let outcome = waitServiceResult { service.loadCurrentPage(completion: $0) }
            guard case let .success(fallback) = outcome else {
                XCTFail("空配置 / 全未知应回退默认配置")
                continue
            }
            XCTAssertEqual(fallback.source, .defaultConfig)
            XCTAssertEqual(fallback.failure, .invalidResponse)
            XCTAssertTrue(fallback.page.hasRenderableComponent)
        }
    }

    func testRealServiceUnauthorizedTriggersSessionExpiryFlow() {
        let context = makeServiceContext(isLoggedIn: true, userId: "user-1")
        var expiryCount = 0
        let service = RealServiceService(api: ServiceAPI(client: makeStubbedAPIClient()),
                                         cache: ServicePageCache(),
                                         contextProvider: { context },
                                         sessionExpiryHandler: { expiryCount += 1 })

        // HTTP 401 无包络：APIClient 条件 GET 归类 AuthError.sessionExpired
        StubURLProtocol.handler = { _ in
            StubURLProtocol.StubResponse(status: 401, body: Data(), headers: ["Content-Type": "application/json"])
        }
        let result401 = waitServiceResult { service.loadCurrentPage(completion: $0) }
        XCTAssertEqual(result401.serviceFailureValue, .unauthorized)
        XCTAssertEqual(expiryCount, 1)

        // 业务码 701403
        StubURLProtocol.reset()
        StubURLProtocol.handler = { _ in
            .json(serviceEnvelope(data: nil, code: "701403"))
        }
        let result403 = waitServiceResult { service.loadCurrentPage(completion: $0) }
        XCTAssertEqual(result403.serviceFailureValue, .unauthorized)
        XCTAssertEqual(expiryCount, 2)

        // 业务码 SGW-401001（网关鉴权失败）
        StubURLProtocol.reset()
        StubURLProtocol.handler = { _ in
            .json(serviceEnvelope(data: nil, code: "SGW-401001"))
        }
        let resultGateway = waitServiceResult { service.loadCurrentPage(completion: $0) }
        XCTAssertEqual(resultGateway.serviceFailureValue, .unauthorized)
        XCTAssertEqual(expiryCount, 3)
    }

    // MARK: - 工具

    private func servicePageFixture(releaseId: String) -> [String: Any] {
        return servicePageJSON(releaseId: releaseId, components: [
            serviceComponentJSON("grid_1",
                                 type: "SERVICE_GRID",
                                 sortNo: 10,
                                 titleKey: "convenient_service",
                                 columns: 4,
                                 items: [
                                    serviceItemJSON(itemId: "si_1",
                                                    entryKey: "roadside_assistance",
                                                    sortNo: 10,
                                                    titleKey: "roadside_assistance",
                                                    icon: ["kind": "RESOURCE_KEY", "value": "roadside_assistance"],
                                                    target: ["type": "NONE"])
                                 ])
        ])
    }

    private func waitServiceResult(_ action: (@escaping (Result<ServicePageLoadOutcome, ServiceFailure>) -> Void) -> Void) -> Result<ServicePageLoadOutcome, ServiceFailure> {
        var captured: Result<ServicePageLoadOutcome, ServiceFailure>?
        action { result in captured = result }
        waitUntil(timeout: 3, description: "service load") { captured != nil }
        return captured ?? .failure(.unknown)
    }
}

private extension Result {
    var serviceFailureValue: Failure? {
        if case let .failure(error) = self { return error }
        return nil
    }
}
