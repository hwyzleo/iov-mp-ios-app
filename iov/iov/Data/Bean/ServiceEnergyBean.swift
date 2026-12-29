//
//  ServiceEnergyBean.swift
//  iov
//
//  Created by CR IOS-APP-DSN-CR-045 on 2026/12/28.
//
//  服务页能源组件消费的下游契约 DTO：
//  - IOV-ES `GET /api/mobile/energy/v1/stations/nearby`（IOV-ES-DSN-CR-003）
//  - 车辆位置复用 `VehicleStatusSnapshotDTO`（IOV-TSP-DSN-CR-030）
//

import Foundation

// MARK: - SERVICE_ENERGY 可配置跳转位解析（IOS-APP-DSN-CR-045）

/// `SERVICE_ENERGY` 组件层 `mapTarget / stationTarget / moreTarget` 解析：
/// 复用 `ServiceTargetDTO` 契约与 `ServiceViewStateMapper.mapTarget` 校验；
/// 缺省 / `NONE` / 未知类型 / 非法 H5 / 缺少 routeCode 等一律返回 nil（不可点，不跳转、不报错）。
enum ServiceEnergyTargetParser {
    static func clickableTarget(from dto: ServiceTargetDTO?) -> ServiceTargetViewState? {
        guard let dto = dto else { return nil }
        switch ServiceViewStateMapper.mapTarget(dto) {
        case let .native(routeCode, params):
            return .native(routeCode: routeCode, params: params)
        case let .h5(url):
            return .h5(url)
        case .none, .unknown, .invalid:
            return nil
        }
    }
}

// MARK: - 站点级价格摘要（IOV-ES-DSN-CR-003 §3.3）

struct ServiceEnergyPriceDTO: Codable, Equatable {
    var electricityFee: Double?
    var serviceFee: Double?
    var parkingFee: String?
    var currency: String?
    var unit: String?
    var known: Bool?
    var sourceUpdateTime: String?

    enum CodingKeys: String, CodingKey {
        case electricityFee, serviceFee, parkingFee, currency, unit, known, sourceUpdateTime
    }

    init(electricityFee: Double? = nil,
         serviceFee: Double? = nil,
         parkingFee: String? = nil,
         currency: String? = nil,
         unit: String? = nil,
         known: Bool? = nil,
         sourceUpdateTime: String? = nil) {
        self.electricityFee = electricityFee
        self.serviceFee = serviceFee
        self.parkingFee = parkingFee
        self.currency = currency
        self.unit = unit
        self.known = known
        self.sourceUpdateTime = sourceUpdateTime
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        electricityFee = ServiceEnergyFieldDecoding.double(container, forKey: .electricityFee)
        serviceFee = ServiceEnergyFieldDecoding.double(container, forKey: .serviceFee)
        parkingFee = ServiceEnergyFieldDecoding.string(container, forKey: .parkingFee)
        currency = ServiceEnergyFieldDecoding.string(container, forKey: .currency)
        unit = ServiceEnergyFieldDecoding.string(container, forKey: .unit)
        known = ServiceEnergyFieldDecoding.bool(container, forKey: .known)
        sourceUpdateTime = ServiceEnergyFieldDecoding.timestampText(container, forKey: .sourceUpdateTime)
    }
}

// MARK: - 附近站点列表项（IOV-ES-DSN-CR-003 §3.1）

struct ServiceEnergyStationDTO: Codable, Equatable {
    var id: String?
    var stationCode: String?
    var stationName: String?
    var adcode: String?
    var address: String?
    var longitude: Double?
    var latitude: Double?
    var coordinateSystem: String?
    var distanceMeters: Int?
    var occupiedGunCount: Int?
    var idleGunCount: Int?
    var unknownGunCount: Int?
    var disabledGunCount: Int?
    var price: ServiceEnergyPriceDTO?
    var priceKnown: Bool?
    var simulated: Bool?
    var sourceName: String?
    var sourceType: String?
    var sourceUpdateTime: String?

    enum CodingKeys: String, CodingKey {
        case id, stationCode, stationName, adcode, address
        case longitude, latitude, coordinateSystem
        case distanceMeters, occupiedGunCount, idleGunCount, unknownGunCount, disabledGunCount
        case price, priceKnown, simulated, sourceName, sourceType, sourceUpdateTime
    }

    init(id: String? = nil,
         stationCode: String? = nil,
         stationName: String? = nil,
         adcode: String? = nil,
         address: String? = nil,
         longitude: Double? = nil,
         latitude: Double? = nil,
         coordinateSystem: String? = nil,
         distanceMeters: Int? = nil,
         occupiedGunCount: Int? = nil,
         idleGunCount: Int? = nil,
         unknownGunCount: Int? = nil,
         disabledGunCount: Int? = nil,
         price: ServiceEnergyPriceDTO? = nil,
         priceKnown: Bool? = nil,
         simulated: Bool? = nil,
         sourceName: String? = nil,
         sourceType: String? = nil,
         sourceUpdateTime: String? = nil) {
        self.id = id
        self.stationCode = stationCode
        self.stationName = stationName
        self.adcode = adcode
        self.address = address
        self.longitude = longitude
        self.latitude = latitude
        self.coordinateSystem = coordinateSystem
        self.distanceMeters = distanceMeters
        self.occupiedGunCount = occupiedGunCount
        self.idleGunCount = idleGunCount
        self.unknownGunCount = unknownGunCount
        self.disabledGunCount = disabledGunCount
        self.price = price
        self.priceKnown = priceKnown
        self.simulated = simulated
        self.sourceName = sourceName
        self.sourceType = sourceType
        self.sourceUpdateTime = sourceUpdateTime
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = ServiceEnergyFieldDecoding.identifier(container, forKey: .id)
        stationCode = ServiceEnergyFieldDecoding.string(container, forKey: .stationCode)
        stationName = ServiceEnergyFieldDecoding.string(container, forKey: .stationName)
        adcode = ServiceEnergyFieldDecoding.string(container, forKey: .adcode)
        address = ServiceEnergyFieldDecoding.string(container, forKey: .address)
        longitude = ServiceEnergyFieldDecoding.double(container, forKey: .longitude)
        latitude = ServiceEnergyFieldDecoding.double(container, forKey: .latitude)
        coordinateSystem = ServiceEnergyFieldDecoding.string(container, forKey: .coordinateSystem)
        distanceMeters = ServiceEnergyFieldDecoding.int(container, forKey: .distanceMeters)
        occupiedGunCount = ServiceEnergyFieldDecoding.int(container, forKey: .occupiedGunCount)
        idleGunCount = ServiceEnergyFieldDecoding.int(container, forKey: .idleGunCount)
        unknownGunCount = ServiceEnergyFieldDecoding.int(container, forKey: .unknownGunCount)
        disabledGunCount = ServiceEnergyFieldDecoding.int(container, forKey: .disabledGunCount)
        price = try? container.decodeIfPresent(ServiceEnergyPriceDTO.self, forKey: .price)
        priceKnown = ServiceEnergyFieldDecoding.bool(container, forKey: .priceKnown)
        simulated = ServiceEnergyFieldDecoding.bool(container, forKey: .simulated)
        sourceName = ServiceEnergyFieldDecoding.string(container, forKey: .sourceName)
        sourceType = ServiceEnergyFieldDecoding.string(container, forKey: .sourceType)
        sourceUpdateTime = ServiceEnergyFieldDecoding.timestampText(container, forKey: .sourceUpdateTime)
    }
}

// MARK: - nearby 分页响应（页级字段 total / radiusStationTotal 与 page/size 同级）

struct ServiceEnergyNearbyPageDTO: Codable, Equatable {
    var items: [ServiceEnergyStationDTO]
    var total: Int?
    var radiusStationTotal: Int?
    var page: Int?
    var size: Int?

    enum CodingKeys: String, CodingKey {
        case items, total, radiusStationTotal, page, size
    }

    init(items: [ServiceEnergyStationDTO] = [],
         total: Int? = nil,
         radiusStationTotal: Int? = nil,
         page: Int? = nil,
         size: Int? = nil) {
        self.items = items
        self.total = total
        self.radiusStationTotal = radiusStationTotal
        self.page = page
        self.size = size
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        items = TolerantArrayDecoding.decode(container, forKey: .items)
        total = ServiceEnergyFieldDecoding.int(container, forKey: .total)
        radiusStationTotal = ServiceEnergyFieldDecoding.int(container, forKey: .radiusStationTotal)
        page = ServiceEnergyFieldDecoding.int(container, forKey: .page)
        size = ServiceEnergyFieldDecoding.int(container, forKey: .size)
    }
}

// MARK: - 字段级容错解码工具

enum ServiceEnergyFieldDecoding {

    static func string<K: CodingKey>(_ container: KeyedDecodingContainer<K>, forKey key: K) -> String? {
        guard let raw = try? container.decode(String.self, forKey: key) else { return nil }
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }

    static func identifier<K: CodingKey>(_ container: KeyedDecodingContainer<K>, forKey key: K) -> String? {
        if let text = string(container, forKey: key) { return text }
        if let value = try? container.decode(Int64.self, forKey: key) { return String(value) }
        if let value = try? container.decode(Double.self, forKey: key), value.isFinite {
            return value == value.rounded() ? String(Int64(value)) : String(value)
        }
        return nil
    }

    static func int<K: CodingKey>(_ container: KeyedDecodingContainer<K>, forKey key: K) -> Int? {
        if let value = try? container.decode(Int.self, forKey: key) { return value }
        if let value = try? container.decode(Double.self, forKey: key), value.isFinite {
            return Int(value)
        }
        if let text = try? container.decode(String.self, forKey: key) {
            return Int(text.trimmingCharacters(in: .whitespacesAndNewlines))
        }
        return nil
    }

    static func double<K: CodingKey>(_ container: KeyedDecodingContainer<K>, forKey key: K) -> Double? {
        if let value = try? container.decode(Double.self, forKey: key), value.isFinite { return value }
        if let value = try? container.decode(Int.self, forKey: key) { return Double(value) }
        if let text = try? container.decode(String.self, forKey: key),
           let value = Double(text.trimmingCharacters(in: .whitespacesAndNewlines)),
           value.isFinite {
            return value
        }
        return nil
    }

    static func bool<K: CodingKey>(_ container: KeyedDecodingContainer<K>, forKey key: K) -> Bool? {
        if let value = try? container.decode(Bool.self, forKey: key) { return value }
        if let value = try? container.decode(Int.self, forKey: key) { return value != 0 }
        if let text = try? container.decode(String.self, forKey: key) {
            switch text.trimmingCharacters(in: .whitespacesAndNewlines).lowercased() {
            case "true", "1": return true
            case "false", "0": return false
            default: return nil
            }
        }
        return nil
    }

    static func timestampText<K: CodingKey>(_ container: KeyedDecodingContainer<K>, forKey key: K) -> String? {
        if let text = string(container, forKey: key) { return text }
        if let value = try? container.decode(Int64.self, forKey: key) { return String(value) }
        if let value = try? container.decode(Double.self, forKey: key), value.isFinite { return String(value) }
        return nil
    }
}
