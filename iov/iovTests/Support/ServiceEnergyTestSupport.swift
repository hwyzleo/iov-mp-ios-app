//
//  ServiceEnergyTestSupport.swift
//  iovTests
//
//  Created by CR IOS-APP-DSN-CR-045 on 2026/12/28.
//

import Foundation
import XCTest
@testable import iov

// MARK: - 组件 / 页面夹具

func serviceEnergyComponentJSON(_ componentId: String = "sc_energy",
                                sortNo: Any? = 15,
                                titleKey: Any? = "service_energy_title",
                                visible: Any? = true,
                                radiusMeters: Any? = 5000,
                                onlyAvailable: Any? = false,
                                sourceScope: Any? = "ALL",
                                mapTarget: Any? = nil,
                                stationTarget: Any? = nil,
                                moreTarget: Any? = nil,
                                items: Any? = nil) -> [String: Any] {
    var payload = serviceComponentJSON(componentId,
                                       type: "SERVICE_ENERGY",
                                       sortNo: sortNo,
                                       titleKey: titleKey,
                                       visible: visible,
                                       items: items)
    if let radiusMeters = radiusMeters { payload["radiusMeters"] = radiusMeters }
    if let onlyAvailable = onlyAvailable { payload["onlyAvailable"] = onlyAvailable }
    if let sourceScope = sourceScope { payload["sourceScope"] = sourceScope }
    if let mapTarget = mapTarget { payload["mapTarget"] = mapTarget }
    if let stationTarget = stationTarget { payload["stationTarget"] = stationTarget }
    if let moreTarget = moreTarget { payload["moreTarget"] = moreTarget }
    return payload
}

func energyTargetJSON(_ type: String = "H5",
                      routeCode: String? = nil,
                      params: [String: Any]? = nil,
                      url: String? = nil) -> [String: Any] {
    var payload: [String: Any] = ["type": type]
    if let routeCode = routeCode { payload["routeCode"] = routeCode }
    if let params = params { payload["params"] = params }
    if let url = url { payload["url"] = url }
    return payload
}

func makeServiceEnergyComponent(id: String = "sc_energy",
                                sortNo: Int = 15,
                                titleKey: String? = "service_energy_title",
                                config: ServiceEnergyConfig = ServiceEnergyConfig(),
                                isDynamicData: Bool = true) -> ServiceComponentViewState {
    return ServiceComponentViewState(id: id,
                                     sortNo: sortNo,
                                     titleKey: titleKey,
                                     content: .energy(config),
                                     rawType: "SERVICE_ENERGY",
                                     isDynamicData: isDynamicData)
}

func makeEnergyPageState(releaseId: String = "sr_energy",
                         energyComponent: ServiceComponentViewState? = nil) -> ServicePageViewState {
    let energy = energyComponent ?? makeServiceEnergyComponent()
    return ServicePageViewState(schemaVersion: 1,
                                pageCode: "SERVICE",
                                releaseId: releaseId,
                                publishedAt: nil,
                                components: [energy],
                                hasDynamicDataComponent: true)
}

// MARK: - TSP status 夹具（IOV-TSP-DSN-CR-030）

func energyLocationFieldJSON(code: String,
                             value: Any?,
                             quality: String?,
                             collectedAt: Any? = nil,
                             expiresAt: Any? = nil,
                             reasonCode: String? = nil) -> [String: Any] {
    var payload: [String: Any] = ["fieldCode": code]
    if let value = value { payload["value"] = value } else { payload["value"] = NSNull() }
    if let quality = quality { payload["quality"] = quality }
    if let collectedAt = collectedAt { payload["collectedAt"] = collectedAt }
    if let expiresAt = expiresAt { payload["expiresAt"] = expiresAt }
    if let reasonCode = reasonCode { payload["reasonCode"] = reasonCode }
    return payload
}

func energyStatusSnapshotJSON(latitude: Any? = 31.2304,
                              longitude: Any? = 121.4737,
                              quality: String? = "VALID",
                              collectedAt: Any? = "2026-12-28T10:00:00Z",
                              expiresAt: Any? = "2027-01-20T00:00:00Z",
                              reasonCode: String? = nil,
                              includeLocationFields: Bool = true) -> [String: Any] {
    var fields: [[String: Any]] = []
    if includeLocationFields {
        fields.append(energyLocationFieldJSON(code: "LOCATION_LATITUDE",
                                              value: latitude,
                                              quality: quality,
                                              collectedAt: collectedAt,
                                              expiresAt: expiresAt,
                                              reasonCode: reasonCode))
        fields.append(energyLocationFieldJSON(code: "LOCATION_LONGITUDE",
                                              value: longitude,
                                              quality: quality,
                                              collectedAt: collectedAt,
                                              expiresAt: expiresAt,
                                              reasonCode: reasonCode))
    }
    return [
        "vin": "LSVAA123456789012",
        "snapshotAt": "2026-12-28T10:00:00Z",
        "oldestCollectedAt": "2026-12-28T10:00:00Z",
        "overallQuality": "FRESH",
        "isRealtime": false,
        "snapshotVersion": "v1",
        "fields": fields
    ]
}

// MARK: - IOV-ES nearby 夹具（IOV-ES-DSN-CR-003）

func energyStationJSON(stationCode: String = "ST001",
                       stationName: String = "示例充电站",
                       address: String = "示例路 1 号",
                       longitude: Double = 121.48,
                       latitude: Double = 31.24,
                       distanceMeters: Any? = 1234,
                       idleGunCount: Any? = 2,
                       occupiedGunCount: Any? = 1,
                       unknownGunCount: Any? = 3,
                       simulated: Any? = false,
                       price: Any? = nil,
                       includePrice: Bool = true,
                       sourceType: String? = "SELF_REAL",
                       sourceUpdateTime: Any? = "2026-12-28T10:05:00Z") -> [String: Any] {
    var payload: [String: Any] = [
        "id": 1,
        "stationCode": stationCode,
        "stationName": stationName,
        "address": address,
        "longitude": longitude,
        "latitude": latitude,
        "coordinateSystem": "WGS84"
    ]
    if let distanceMeters = distanceMeters { payload["distanceMeters"] = distanceMeters }
    if let idleGunCount = idleGunCount { payload["idleGunCount"] = idleGunCount }
    if let occupiedGunCount = occupiedGunCount { payload["occupiedGunCount"] = occupiedGunCount }
    if let unknownGunCount = unknownGunCount { payload["unknownGunCount"] = unknownGunCount }
    if let simulated = simulated { payload["simulated"] = simulated }
    if includePrice {
        payload["price"] = price ?? [
            "electricityFee": 0.8,
            "serviceFee": 0.4,
            "parkingFee": NSNull(),
            "currency": "CNY",
            "unit": "CNY/kWh",
            "known": true,
            "sourceUpdateTime": "2026-12-28T10:05:00Z"
        ]
    }
    if let sourceType = sourceType { payload["sourceType"] = sourceType }
    if let sourceUpdateTime = sourceUpdateTime { payload["sourceUpdateTime"] = sourceUpdateTime }
    return payload
}

func energyNearbyPayload(items: [[String: Any]] = [energyStationJSON()],
                         total: Any? = 1,
                         radiusStationTotal: Any? = 3,
                         page: Any? = 1,
                         size: Any? = 1) -> [String: Any] {
    var payload: [String: Any] = ["items": items]
    if let total = total { payload["total"] = total }
    if let radiusStationTotal = radiusStationTotal { payload["radiusStationTotal"] = radiusStationTotal }
    if let page = page { payload["page"] = page }
    if let size = size { payload["size"] = size }
    return payload
}

// MARK: - Intent 用替身（仅测试；生产无 mock 成功实现）

final class ServiceEnergyStubService: ServiceEnergyServiceProtocol {
    var context: ServiceEnergyContext
    var currentContext: ServiceEnergyContext { context }

    var results: [ServiceEnergyState] = []
    var hold = false
    var calls: [(config: ServiceEnergyConfig, context: ServiceEnergyContext)] = []
    private var held: [(ServiceEnergyState) -> Void] = []

    init(context: ServiceEnergyContext = ServiceEnergyContext(isLoggedIn: true,
                                                              userId: "user-1",
                                                              vin: "LSVAA123456789012")) {
        self.context = context
    }

    func enqueue(_ state: ServiceEnergyState) {
        results.append(state)
    }

    func loadEnergy(config: ServiceEnergyConfig,
                    completion: @escaping (ServiceEnergyState) -> Void) {
        calls.append((config, context))
        if hold {
            held.append(completion)
            return
        }
        guard !results.isEmpty else {
            completion(.loading)
            return
        }
        completion(results.removeFirst())
    }

    func completeHeld(_ state: ServiceEnergyState) {
        guard !held.isEmpty else { return }
        let completion = held.removeFirst()
        completion(state)
    }
}

// MARK: - 等待

extension XCTestCase {
    func waitForEnergyState(_ action: (@escaping (ServiceEnergyState) -> Void) -> Void,
                            timeout: TimeInterval = 3,
                            description: String = "energy state") -> ServiceEnergyState? {
        var captured: ServiceEnergyState?
        action { state in captured = state }
        waitUntil(timeout: timeout, description: description) { captured != nil }
        return captured
    }
}
