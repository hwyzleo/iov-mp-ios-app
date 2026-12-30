//
//  ServiceAfterSalesTestSupport.swift
//  iovTests
//
//  Created by CR IOS-APP-DSN-CR-048 on 2026/12/30.
//

import Foundation
import XCTest
@testable import iov

// MARK: - 组件 / 页面夹具

func serviceAfterSalesComponentJSON(_ componentId: String = "sc_after_sales",
                                    sortNo: Any? = 25,
                                    titleKey: Any? = nil,
                                    visible: Any? = true,
                                    radiusMeters: Any? = 5000,
                                    imageUrl: Any? = "https://cdn.example.com/after-sales.png",
                                    imageTarget: Any? = nil,
                                    storeTarget: Any? = nil,
                                    bookingTarget: Any? = nil,
                                    moreTarget: Any? = nil,
                                    items: Any? = nil) -> [String: Any] {
    var payload = serviceComponentJSON(componentId,
                                       type: "SERVICE_AFTER_SALES",
                                       sortNo: sortNo,
                                       titleKey: titleKey,
                                       visible: visible,
                                       items: items)
    if let radiusMeters = radiusMeters { payload["radiusMeters"] = radiusMeters }
    if let imageUrl = imageUrl { payload["imageUrl"] = imageUrl }
    if let imageTarget = imageTarget { payload["imageTarget"] = imageTarget }
    if let storeTarget = storeTarget { payload["storeTarget"] = storeTarget }
    if let bookingTarget = bookingTarget { payload["bookingTarget"] = bookingTarget }
    if let moreTarget = moreTarget { payload["moreTarget"] = moreTarget }
    return payload
}

func afterSalesTargetJSON(_ type: String = "H5",
                          routeCode: String? = nil,
                          params: [String: Any]? = nil,
                          url: String? = nil) -> [String: Any] {
    var payload: [String: Any] = ["type": type]
    if let routeCode = routeCode { payload["routeCode"] = routeCode }
    if let params = params { payload["params"] = params }
    if let url = url { payload["url"] = url }
    return payload
}

func afterSalesStoreJSON(dealershipCode: Any? = "DC001",
                         name: Any? = "示例售后门店",
                         shortName: Any? = "示例门店",
                         address: Any? = "示例路 100 号",
                         lon: Any? = 121.48,
                         lat: Any? = 31.24,
                         provinceCode: Any? = "310000",
                         cityCode: Any? = "310100",
                         countyCode: Any? = "310105",
                         regionCode: Any? = "310105",
                         areaCode: Any? = "310105",
                         businessHours: Any? = "09:00-18:00",
                         serviceType: Any? = "AFTER_SALES",
                         capabilityCodes: Any? = ["MAINTENANCE", "REPAIR"],
                         displayStatus: Any? = "SHOW",
                         acceptStatus: Any? = "ACCEPTING",
                         displayLabel: Any? = "营业中",
                         canAcceptOrder: Any? = true,
                         canInitiateBooking: Any? = true,
                         effectiveVisible: Any? = true,
                         distanceMeters: Any? = 1234) -> [String: Any] {
    var payload: [String: Any] = [:]
    if let dealershipCode = dealershipCode { payload["dealershipCode"] = dealershipCode }
    if let name = name { payload["name"] = name }
    if let shortName = shortName { payload["shortName"] = shortName }
    if let address = address { payload["address"] = address }
    if let lon = lon { payload["lon"] = lon }
    if let lat = lat { payload["lat"] = lat }
    if let provinceCode = provinceCode { payload["provinceCode"] = provinceCode }
    if let cityCode = cityCode { payload["cityCode"] = cityCode }
    if let countyCode = countyCode { payload["countyCode"] = countyCode }
    if let regionCode = regionCode { payload["regionCode"] = regionCode }
    if let areaCode = areaCode { payload["areaCode"] = areaCode }
    if let businessHours = businessHours { payload["businessHours"] = businessHours }
    if let serviceType = serviceType { payload["serviceType"] = serviceType }
    if let capabilityCodes = capabilityCodes { payload["capabilityCodes"] = capabilityCodes }
    if let displayStatus = displayStatus { payload["displayStatus"] = displayStatus }
    if let acceptStatus = acceptStatus { payload["acceptStatus"] = acceptStatus }
    if let displayLabel = displayLabel { payload["displayLabel"] = displayLabel }
    if let canAcceptOrder = canAcceptOrder { payload["canAcceptOrder"] = canAcceptOrder }
    if let canInitiateBooking = canInitiateBooking { payload["canInitiateBooking"] = canInitiateBooking }
    if let effectiveVisible = effectiveVisible { payload["effectiveVisible"] = effectiveVisible }
    if let distanceMeters = distanceMeters { payload["distanceMeters"] = distanceMeters }
    return payload
}

func makeServiceAfterSalesComponent(id: String = "sc_after_sales",
                                    sortNo: Int = 25,
                                    config: ServiceAfterSalesConfig = ServiceAfterSalesConfig(),
                                    isDynamicData: Bool = true) -> ServiceComponentViewState {
    return ServiceComponentViewState(id: id,
                                     sortNo: sortNo,
                                     titleKey: nil,
                                     content: .afterSales(config),
                                     rawType: "SERVICE_AFTER_SALES",
                                     isDynamicData: isDynamicData)
}

func makeAfterSalesPageState(releaseId: String = "sr_after_sales",
                             config: ServiceAfterSalesConfig = ServiceAfterSalesConfig()) -> ServicePageViewState {
    return ServicePageViewState(schemaVersion: 1,
                                pageCode: "SERVICE",
                                releaseId: releaseId,
                                publishedAt: nil,
                                components: [makeServiceAfterSalesComponent(config: config)],
                                hasDynamicDataComponent: true)
}

func makeAfterSalesContext(isLoggedIn: Bool = true,
                           userId: String? = "user-1",
                           vin: String? = "LSVAA123456789012") -> ServiceAfterSalesContext {
    ServiceAfterSalesContext(isLoggedIn: isLoggedIn,
                             userId: isLoggedIn ? userId : nil,
                             vin: vin)
}

func makeAfterSalesStore(dealershipCode: String? = "DC001",
                         name: String? = "示例售后门店",
                         address: String? = "示例路 100 号",
                         distanceMeters: Int? = 1234,
                         displayLabel: String? = "营业中",
                         canInitiateBooking: Bool? = true,
                         effectiveVisible: Bool? = true) -> ServiceAfterSalesStore {
    ServiceAfterSalesStore(dealershipCode: dealershipCode,
                           name: name,
                           address: address,
                           businessHours: "09:00-18:00",
                           capabilityCodes: ["MAINTENANCE", "REPAIR"],
                           displayLabel: displayLabel,
                           canInitiateBooking: canInitiateBooking,
                           effectiveVisible: effectiveVisible,
                           distanceMeters: distanceMeters)
}

// MARK: - 服务替身（仅测试使用；生产链路无 mock 实现）

final class ServiceAfterSalesStubService: ServiceAfterSalesServiceProtocol {
    var context: ServiceAfterSalesContext
    var currentContext: ServiceAfterSalesContext { context }

    var nearbyResults: [ServiceAfterSalesState] = []
    var nearbyCalls: [(config: ServiceAfterSalesConfig, context: ServiceAfterSalesContext)] = []
    var holdNearby = false
    private var heldNearby: [(ServiceAfterSalesState) -> Void] = []

    var storeResults: [Result<ServiceAfterSalesStore, ServiceAfterSalesFailure>] = []
    var storeCalls: [(code: String, context: ServiceAfterSalesContext)] = []
    var holdStore = false
    private var heldStore: [(Result<ServiceAfterSalesStore, ServiceAfterSalesFailure>) -> Void] = []

    init(context: ServiceAfterSalesContext = makeAfterSalesContext()) {
        self.context = context
    }

    func enqueueNearby(_ state: ServiceAfterSalesState) {
        nearbyResults.append(state)
    }

    func enqueueStore(_ result: Result<ServiceAfterSalesStore, ServiceAfterSalesFailure>) {
        storeResults.append(result)
    }

    func loadNearby(config: ServiceAfterSalesConfig,
                    completion: @escaping (ServiceAfterSalesState) -> Void) {
        nearbyCalls.append((config, context))
        if holdNearby {
            heldNearby.append(completion)
            return
        }
        guard !nearbyResults.isEmpty else {
            completion(.loading)
            return
        }
        completion(nearbyResults.removeFirst())
    }

    func loadStore(dealershipCode: String,
                   completion: @escaping (Result<ServiceAfterSalesStore, ServiceAfterSalesFailure>) -> Void) {
        storeCalls.append((dealershipCode, context))
        if holdStore {
            heldStore.append(completion)
            return
        }
        guard !storeResults.isEmpty else {
            completion(.failure(.dataSource))
            return
        }
        completion(storeResults.removeFirst())
    }

    func completeHeldNearby(_ state: ServiceAfterSalesState) {
        guard !heldNearby.isEmpty else { return }
        let completion = heldNearby.removeFirst()
        completion(state)
    }

    func completeHeldStore(_ result: Result<ServiceAfterSalesStore, ServiceAfterSalesFailure>) {
        guard !heldStore.isEmpty else { return }
        let completion = heldStore.removeFirst()
        completion(result)
    }
}

extension XCTestCase {
    func waitForAfterSalesState(_ action: (@escaping (ServiceAfterSalesState) -> Void) -> Void,
                                timeout: TimeInterval = 3,
                                description: String = "after-sales state") -> ServiceAfterSalesState? {
        var captured: ServiceAfterSalesState?
        action { state in captured = state }
        waitUntil(timeout: timeout, description: description) { captured != nil }
        return captured
    }

    func waitForAfterSalesStore(_ action: (@escaping (Result<ServiceAfterSalesStore, ServiceAfterSalesFailure>) -> Void) -> Void,
                                timeout: TimeInterval = 3,
                                description: String = "after-sales store") -> Result<ServiceAfterSalesStore, ServiceAfterSalesFailure>? {
        var captured: Result<ServiceAfterSalesStore, ServiceAfterSalesFailure>?
        action { result in captured = result }
        waitUntil(timeout: timeout, description: description) { captured != nil }
        return captured
    }
}
