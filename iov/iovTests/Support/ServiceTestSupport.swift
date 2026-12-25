//
//  ServiceTestSupport.swift
//  iovTests
//
//  Created by CR IOS-APP-DSN-CR-044 on 2026/12/25.
//

import Foundation
import Combine
import XCTest
@testable import iov

// MARK: - 响应包络

func serviceEnvelope(data: Any?, code: String = "000000", message: String? = nil) -> Data {
    var payload: [String: Any] = [
        "code": code,
        "message": message ?? (code == "000000" ? "ok" : "error"),
        "ts": 1_700_000_000_000,
        "timestamp": 1_700_000_000_000
    ]
    if let data = data {
        payload["data"] = data
    }
    return try! JSONSerialization.data(withJSONObject: payload)
}

func serviceJSON(_ payload: Any) -> Data {
    return try! JSONSerialization.data(withJSONObject: payload)
}

func decodeService<T: Decodable>(_ type: T.Type, _ payload: Any) throws -> T {
    let data = try JSONSerialization.data(withJSONObject: payload)
    return try TspManager.makeDecoder().decode(type, from: data)
}

func decodeServiceEnvelope(_ payload: Any, code: String = "000000") throws -> TspResponse<ServicePageDTO> {
    let data = serviceEnvelope(data: payload, code: code)
    return try TspManager.makeDecoder().decode(TspResponse<ServicePageDTO>.self, from: data)
}

// MARK: - JSON 夹具

func servicePageJSON(releaseId: String = "sr_1",
                     schemaVersion: Any = 1,
                     pageCode: String = "SERVICE",
                     publishedAt: Any? = "2026-12-25T10:00:00.000+08:00",
                     components: [Any]) -> [String: Any] {
    var payload: [String: Any] = [
        "schemaVersion": schemaVersion,
        "pageCode": pageCode,
        "releaseId": releaseId,
        "components": components
    ]
    if let publishedAt = publishedAt { payload["publishedAt"] = publishedAt }
    return payload
}

func serviceComponentJSON(_ componentId: String,
                          type: String,
                          sortNo: Any? = 10,
                          titleKey: Any? = nil,
                          style: Any? = nil,
                          columns: Any? = nil,
                          intervalSeconds: Any? = nil,
                          bodyKey: Any? = nil,
                          visible: Any? = nil,
                          items: Any? = nil,
                          conditions: Any? = nil) -> [String: Any] {
    var payload: [String: Any] = [
        "componentId": componentId,
        "type": type
    ]
    if let sortNo = sortNo { payload["sortNo"] = sortNo }
    if let titleKey = titleKey { payload["titleKey"] = titleKey }
    if let style = style { payload["style"] = style }
    if let columns = columns { payload["columns"] = columns }
    if let intervalSeconds = intervalSeconds { payload["intervalSeconds"] = intervalSeconds }
    if let bodyKey = bodyKey { payload["bodyKey"] = bodyKey }
    if let visible = visible { payload["visible"] = visible }
    if let items = items { payload["items"] = items }
    if let conditions = conditions { payload["conditions"] = conditions }
    return payload
}

func serviceItemJSON(itemId: String? = "si_1",
                     entryKey: Any? = "pickup_delivery",
                     sortNo: Any? = 10,
                     titleKey: Any? = "pick_up_and_drop_off",
                     subtitleKey: Any? = nil,
                     icon: Any? = nil,
                     target: Any? = ["type": "NONE"],
                     badge: Any? = nil,
                     loginRequired: Any? = nil,
                     imageUrl: Any? = nil,
                     conditions: Any? = nil) -> [String: Any] {
    var payload: [String: Any] = [:]
    if let itemId = itemId { payload["itemId"] = itemId }
    if let entryKey = entryKey { payload["entryKey"] = entryKey }
    if let sortNo = sortNo { payload["sortNo"] = sortNo }
    if let titleKey = titleKey { payload["titleKey"] = titleKey }
    if let subtitleKey = subtitleKey { payload["subtitleKey"] = subtitleKey }
    if let icon = icon { payload["icon"] = icon }
    if let target = target { payload["target"] = target }
    if let badge = badge { payload["badge"] = badge }
    if let loginRequired = loginRequired { payload["loginRequired"] = loginRequired }
    if let imageUrl = imageUrl { payload["imageUrl"] = imageUrl }
    if let conditions = conditions { payload["conditions"] = conditions }
    return payload
}

// MARK: - ViewState 夹具

func makeServiceContext(isLoggedIn: Bool = false,
                        userId: String? = nil,
                        regionCode: String? = nil) -> ServicePageContext {
    return ServicePageContext(isLoggedIn: isLoggedIn,
                              userId: userId,
                              regionCode: regionCode,
                              appVersion: "1.0",
                              clientId: "iphone-capp")
}

func makeServiceItem(entryKey: String = "roadside_assistance",
                     titleKey: String? = "roadside_assistance",
                     sortNo: Int = 10,
                     icon: ServiceIconViewState? = nil,
                     target: ServiceTargetViewState = .none,
                     loginRequired: Bool = false,
                     imageURL: URL? = nil) -> ServiceItemViewState {
    return ServiceItemViewState(id: "\(entryKey)_\(sortNo)",
                                entryKey: entryKey,
                                sortNo: sortNo,
                                titleKey: titleKey,
                                subtitleKey: nil,
                                icon: icon ?? .resourceKey(entryKey),
                                target: target,
                                badge: nil,
                                loginRequired: loginRequired,
                                imageURL: imageURL)
}

func makeServiceGridComponent(id: String = "grid_1",
                              sortNo: Int = 10,
                              titleKey: String? = "convenient_service",
                              columns: Int = 4,
                              items: [ServiceItemViewState] = [makeServiceItem()]) -> ServiceComponentViewState {
    return ServiceComponentViewState(id: id,
                                     sortNo: sortNo,
                                     titleKey: titleKey,
                                     content: .grid(columns: columns, items: items),
                                     rawType: "SERVICE_GRID",
                                     isDynamicData: false)
}

func makeServicePageState(releaseId: String = "sr_1",
                          components: [ServiceComponentViewState] = [makeServiceGridComponent()],
                          hasDynamicDataComponent: Bool = false) -> ServicePageViewState {
    return ServicePageViewState(schemaVersion: 1,
                                pageCode: "SERVICE",
                                releaseId: releaseId,
                                publishedAt: nil,
                                components: components,
                                hasDynamicDataComponent: hasDynamicDataComponent)
}

// MARK: - 服务替身（仅 MVI 单测；生产链路无 mock 实现）

final class ServiceStubService: ServiceServiceProtocol {

    var context: ServicePageContext
    var currentContext: ServicePageContext { context }

    var results: [Result<ServicePageLoadOutcome, ServiceFailure>] = []
    var hold = false
    var handler: ((String?, @escaping (Result<ServicePageLoadOutcome, ServiceFailure>) -> Void) -> Void)?

    private(set) var calls: [String?] = []
    private var held: [(Result<ServicePageLoadOutcome, ServiceFailure>) -> Void] = []

    init(context: ServicePageContext = makeServiceContext(isLoggedIn: true, userId: "user-1")) {
        self.context = context
    }

    func enqueue(_ result: Result<ServicePageLoadOutcome, ServiceFailure>) {
        results.append(result)
    }

    func completeHeld(_ result: Result<ServicePageLoadOutcome, ServiceFailure>) {
        guard !held.isEmpty else { return }
        let completion = held.removeFirst()
        completion(result)
    }

    func loadCurrentPage(ifNoneMatch: String?,
                         completion: @escaping (Result<ServicePageLoadOutcome, ServiceFailure>) -> Void) {
        calls.append(ifNoneMatch)
        if let handler = handler {
            handler(ifNoneMatch, completion)
            return
        }
        if hold {
            held.append(completion)
            return
        }
        guard !results.isEmpty else {
            completion(.failure(.invalidResponse))
            return
        }
        completion(results.removeFirst())
    }
}

func makeServiceOutcome(page: ServicePageViewState = makeServicePageState(),
                        source: ServicePageSource = .network,
                        failure: ServiceFailure? = nil,
                        isNotModified: Bool = false,
                        context: ServicePageContext = makeServiceContext(isLoggedIn: true, userId: "user-1"),
                        etag: String? = nil) -> ServicePageLoadOutcome {
    return ServicePageLoadOutcome(page: page,
                                  source: source,
                                  failure: failure,
                                  isNotModified: isNotModified,
                                  context: context,
                                  etag: etag ?? ServiceCachePolicy.deriveETag(from: page.releaseId))
}

// MARK: - 登录门禁替身

final class ServiceFakeLoginGate: LoginGateProviding {
    var isLoggedIn: Bool
    private let subject: CurrentValueSubject<Bool, Never>

    init(isLoggedIn: Bool = false) {
        self.isLoggedIn = isLoggedIn
        subject = CurrentValueSubject(isLoggedIn)
    }

    var loginState: AnyPublisher<Bool, Never> {
        subject.eraseToAnyPublisher()
    }

    func completeLogin() {
        isLoggedIn = true
        subject.send(true)
    }

    func logout() {
        isLoggedIn = false
        subject.send(false)
    }
}
