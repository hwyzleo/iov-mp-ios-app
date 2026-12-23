//
//  CommunityPostLocation.swift
//  iov
//
//  Created by CR IOS-APP-DSN-CR-039 on 2026/12/23.
//

import Foundation

/// 帖子地点领域值（IOS-APP-DSN-CR-039 §47.3 / §47.8）。
///
/// 纪律：
/// - 服务端只存不解析，客户端只按契约校验与透传；
/// - 支持坐标系仅 `GCJ-02 / BD-09 / WGS-84`，非法值不伪造（映射层归一为 nil）；
/// - 缺失字段保持缺失（不补 0）；全空视为未定位；
/// - 文本去首尾空白，空白串归一为空串。
struct CommunityPostLocation: Equatable {
    /// 地图 POI 标识（MapKit 无原生 poiId，提交空串；服务端允许）
    var poiId: String
    /// 地点名称（≤128）
    var name: String
    /// 结构化地址（≤255）
    var address: String
    /// 经度 `[-180, 180]`（与纬度成对）
    var longitude: Double?
    /// 纬度 `[-90, 90]`（与经度成对）
    var latitude: Double?
    /// 坐标系（受控枚举之一）；缺失 / 非法为 nil
    var coordType: String?

    static let supportedCoordTypes: Set<String> = ["GCJ-02", "BD-09", "WGS-84"]
    static let maxPoiIdLength = 64
    static let maxNameLength = 128
    static let maxAddressLength = 255
    /// MapKit 中国大陆坐标系（真机实测确认；全链路单点常量）
    static let appleMapsCoordType = "GCJ-02"

    init(poiId: String = "",
         name: String = "",
         address: String = "",
         longitude: Double? = nil,
         latitude: Double? = nil,
         coordType: String? = nil) {
        self.poiId = poiId
        self.name = name
        self.address = address
        self.longitude = longitude
        self.latitude = latitude
        self.coordType = coordType
    }

    /// 归一化：文本去首尾空白；`coordType` 空白归 nil，非受控取值也归 nil（不伪造）
    var normalized: CommunityPostLocation {
        let trimmedCoordType = coordType?.trimmingCharacters(in: .whitespacesAndNewlines)
        let validCoordType = trimmedCoordType.flatMap {
            Self.supportedCoordTypes.contains($0) ? $0 : nil
        }
        return CommunityPostLocation(
            poiId: poiId.trimmingCharacters(in: .whitespacesAndNewlines),
            name: name.trimmingCharacters(in: .whitespacesAndNewlines),
            address: address.trimmingCharacters(in: .whitespacesAndNewlines),
            longitude: longitude,
            latitude: latitude,
            coordType: validCoordType
        )
    }

    /// 全空 = 未定位
    var isEmpty: Bool {
        return poiId.isEmpty
            && name.isEmpty
            && address.isEmpty
            && longitude == nil
            && latitude == nil
            && coordType == nil
    }

    /// 是否有可展示文本（至少 name 或 address 非空；缺失不伪造、不补 0）
    var hasDisplayText: Bool {
        return !name.isEmpty || !address.isEmpty
    }

    /// 是否具备可跳转系统地图的合法坐标（经纬度成对、有限、在范围内，且坐标系受控）
    var hasValidCoordinate: Bool {
        guard let longitude = longitude, let latitude = latitude else { return false }
        guard longitude.isFinite, latitude.isFinite else { return false }
        guard (-180.0...180.0).contains(longitude), (-90.0...90.0).contains(latitude) else {
            return false
        }
        guard let coordType = coordType, Self.supportedCoordTypes.contains(coordType) else {
            return false
        }
        return true
    }

    /// 提交校验（以服务端 `CommPostLocation.validate()` 口径为准，本地提前拦截）：
    /// - 全空合法（等价未定位）；
    /// - 字段超长非法；
    /// - 坐标系非受控值非法；
    /// - 经纬度必须成对，有坐标时必须指定坐标系且在范围内。
    var isValidForSubmission: Bool {
        let value = normalized
        if value.poiId.count > Self.maxPoiIdLength { return false }
        if value.name.count > Self.maxNameLength { return false }
        if value.address.count > Self.maxAddressLength { return false }
        if value.isEmpty { return true }
        let rawCoordType = coordType?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        if !rawCoordType.isEmpty, !Self.supportedCoordTypes.contains(rawCoordType) {
            return false
        }
        let hasLongitude = value.longitude != nil
        let hasLatitude = value.latitude != nil
        if hasLongitude != hasLatitude { return false }
        if hasLongitude {
            guard let longitude = value.longitude, let latitude = value.latitude else { return false }
            guard let coordType = value.coordType, Self.supportedCoordTypes.contains(coordType) else {
                return false
            }
            guard longitude.isFinite, latitude.isFinite else { return false }
            guard (-180.0...180.0).contains(longitude), (-90.0...90.0).contains(latitude) else {
                return false
            }
        }
        return true
    }

    /// 请求体用的归一化值：全空返回 nil（不编码 `location` 字段）
    var normalizedForSubmission: CommunityPostLocation? {
        let value = normalized
        return value.isEmpty ? nil : value
    }
}

/// 系统地图跳转目标（纯逻辑，独立可单测；实际打开由视图层执行）
struct CommunityPostLocationMapTarget: Equatable {
    let name: String
    let latitude: Double
    let longitude: Double

    init?(location: CommunityPostLocation?) {
        guard let value = location?.normalized,
              value.hasValidCoordinate,
              let latitude = value.latitude,
              let longitude = value.longitude else {
            return nil
        }
        self.name = value.name.isEmpty ? value.address : value.name
        self.latitude = latitude
        self.longitude = longitude
    }
}
