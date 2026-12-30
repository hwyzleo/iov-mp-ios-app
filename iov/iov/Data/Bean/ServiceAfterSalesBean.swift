//
//  ServiceAfterSalesBean.swift
//  iov
//
//  Created by CR IOS-APP-DSN-CR-048 on 2026/12/30.
//
//  售后服务网点 DTO（AFS-ASC-DSN-CR-002 / EDD-SGW-DSN-CR-010）：
//  GET /api/mobile/service-network/v1/list 与 /{dealershipCode}
//

import Foundation

/// 售后服务网点 DTO（所有字段缺失 / 非法均容错，不令整页或列表解码失败）。
struct ServiceAfterSalesStoreDTO: Codable, Equatable {
    var dealershipCode: String?
    var name: String?
    var shortName: String?
    var address: String?
    var lon: Double?
    var lat: Double?
    var provinceCode: String?
    var cityCode: String?
    var countyCode: String?
    var regionCode: String?
    var areaCode: String?
    var businessHours: String?
    var serviceType: String?
    var capabilityCodes: [String]?
    var displayStatus: String?
    var acceptStatus: String?
    var displayLabel: String?
    var canAcceptOrder: Bool?
    var canInitiateBooking: Bool?
    var effectiveVisible: Bool?
    /// 服务端 WGS84 椭球取整米；唯一权威，客户端不复算
    var distanceMeters: Int?

    enum CodingKeys: String, CodingKey {
        case dealershipCode, name, shortName, address, lon, lat
        case provinceCode, cityCode, countyCode, regionCode, areaCode
        case businessHours, serviceType, capabilityCodes
        case displayStatus, acceptStatus, displayLabel
        case canAcceptOrder, canInitiateBooking, effectiveVisible, distanceMeters
    }

    init(dealershipCode: String? = nil,
         name: String? = nil,
         shortName: String? = nil,
         address: String? = nil,
         lon: Double? = nil,
         lat: Double? = nil,
         provinceCode: String? = nil,
         cityCode: String? = nil,
         countyCode: String? = nil,
         regionCode: String? = nil,
         areaCode: String? = nil,
         businessHours: String? = nil,
         serviceType: String? = nil,
         capabilityCodes: [String]? = nil,
         displayStatus: String? = nil,
         acceptStatus: String? = nil,
         displayLabel: String? = nil,
         canAcceptOrder: Bool? = nil,
         canInitiateBooking: Bool? = nil,
         effectiveVisible: Bool? = nil,
         distanceMeters: Int? = nil) {
        self.dealershipCode = dealershipCode
        self.name = name
        self.shortName = shortName
        self.address = address
        self.lon = lon
        self.lat = lat
        self.provinceCode = provinceCode
        self.cityCode = cityCode
        self.countyCode = countyCode
        self.regionCode = regionCode
        self.areaCode = areaCode
        self.businessHours = businessHours
        self.serviceType = serviceType
        self.capabilityCodes = capabilityCodes
        self.displayStatus = displayStatus
        self.acceptStatus = acceptStatus
        self.displayLabel = displayLabel
        self.canAcceptOrder = canAcceptOrder
        self.canInitiateBooking = canInitiateBooking
        self.effectiveVisible = effectiveVisible
        self.distanceMeters = distanceMeters
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        dealershipCode = ServiceAfterSalesFieldDecoding.string(container, forKey: .dealershipCode)
        name = ServiceAfterSalesFieldDecoding.string(container, forKey: .name)
        shortName = ServiceAfterSalesFieldDecoding.string(container, forKey: .shortName)
        address = ServiceAfterSalesFieldDecoding.string(container, forKey: .address)
        lon = ServiceAfterSalesFieldDecoding.double(container, forKey: .lon)
        lat = ServiceAfterSalesFieldDecoding.double(container, forKey: .lat)
        provinceCode = ServiceAfterSalesFieldDecoding.string(container, forKey: .provinceCode)
        cityCode = ServiceAfterSalesFieldDecoding.string(container, forKey: .cityCode)
        countyCode = ServiceAfterSalesFieldDecoding.string(container, forKey: .countyCode)
        regionCode = ServiceAfterSalesFieldDecoding.string(container, forKey: .regionCode)
        areaCode = ServiceAfterSalesFieldDecoding.string(container, forKey: .areaCode)
        businessHours = ServiceAfterSalesFieldDecoding.string(container, forKey: .businessHours)
        serviceType = ServiceAfterSalesFieldDecoding.string(container, forKey: .serviceType)
        capabilityCodes = ServiceAfterSalesFieldDecoding.stringArray(container, forKey: .capabilityCodes)
        displayStatus = ServiceAfterSalesFieldDecoding.string(container, forKey: .displayStatus)
        acceptStatus = ServiceAfterSalesFieldDecoding.string(container, forKey: .acceptStatus)
        displayLabel = ServiceAfterSalesFieldDecoding.string(container, forKey: .displayLabel)
        canAcceptOrder = ServiceAfterSalesFieldDecoding.bool(container, forKey: .canAcceptOrder)
        canInitiateBooking = ServiceAfterSalesFieldDecoding.bool(container, forKey: .canInitiateBooking)
        effectiveVisible = ServiceAfterSalesFieldDecoding.bool(container, forKey: .effectiveVisible)
        distanceMeters = ServiceAfterSalesFieldDecoding.int(container, forKey: .distanceMeters)
    }
}

enum ServiceAfterSalesFieldDecoding {

    static func string<K: CodingKey>(_ container: KeyedDecodingContainer<K>, forKey key: K) -> String? {
        if let value = try? container.decode(String.self, forKey: key) {
            let trimmed = value.trimmingCharacters(in: .whitespacesAndNewlines)
            return trimmed.isEmpty ? nil : trimmed
        }
        if let value = try? container.decode(Int64.self, forKey: key) {
            return String(value)
        }
        return nil
    }

    static func int<K: CodingKey>(_ container: KeyedDecodingContainer<K>, forKey key: K) -> Int? {
        if let value = try? container.decode(Int.self, forKey: key) {
            return value
        }
        if let value = try? container.decode(Int64.self, forKey: key) {
            return Int(exactly: value)
        }
        if let value = try? container.decode(Double.self, forKey: key), value.isFinite {
            return Int(exactly: value.rounded(.towardZero))
        }
        if let text = try? container.decode(String.self, forKey: key) {
            let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
            if let value = Int(trimmed) { return value }
            if let value = Int64(trimmed) { return Int(exactly: value) }
            if let value = Double(trimmed), value.isFinite { return Int(exactly: value.rounded(.towardZero)) }
        }
        return nil
    }

    static func double<K: CodingKey>(_ container: KeyedDecodingContainer<K>, forKey key: K) -> Double? {
        if let value = try? container.decode(Double.self, forKey: key), value.isFinite {
            return value
        }
        if let value = try? container.decode(Int.self, forKey: key) {
            return Double(value)
        }
        if let text = try? container.decode(String.self, forKey: key) {
            let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
            if let value = Double(trimmed), value.isFinite { return value }
        }
        return nil
    }

    static func bool<K: CodingKey>(_ container: KeyedDecodingContainer<K>, forKey key: K) -> Bool? {
        if let value = try? container.decode(Bool.self, forKey: key) {
            return value
        }
        if let value = try? container.decode(Int.self, forKey: key) {
            return value != 0
        }
        if let text = try? container.decode(String.self, forKey: key) {
            switch text.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() {
            case "true", "1": return true
            case "false", "0": return false
            default: return nil
            }
        }
        return nil
    }

    static func stringArray<K: CodingKey>(_ container: KeyedDecodingContainer<K>, forKey key: K) -> [String]? {
        if let array = try? container.decode([TolerantElement<String>].self, forKey: key) {
            let values = array.compactMap { element -> String? in
                guard let raw = element.value?.trimmingCharacters(in: .whitespacesAndNewlines),
                      !raw.isEmpty else { return nil }
                return raw
            }
            return values.isEmpty ? nil : values
        }
        if let text = string(container, forKey: key) {
            return [text]
        }
        return nil
    }
}
