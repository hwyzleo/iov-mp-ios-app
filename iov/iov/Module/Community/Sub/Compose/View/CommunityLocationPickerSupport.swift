//
//  CommunityLocationPickerSupport.swift
//  iov
//
//  Created by CR IOS-APP-DSN-CR-039 on 2026/12/23.
//

import Foundation
import CoreLocation

/// 地图选点搜索结果（纯值，UI 列表与回传映射共用）
struct CommunityLocationSearchResult: Identifiable, Equatable {
    let id: String
    let name: String
    let address: String
    let latitude: Double
    let longitude: Double

    var coordinate: CLLocationCoordinate2D {
        return CLLocationCoordinate2D(latitude: latitude, longitude: longitude)
    }
}

/// 定位权限状态分类（未授权不崩溃，仍可纯搜索选点）
enum CommunityLocationPermission: Equatable {
    case notDetermined
    case authorized
    case denied
    case restricted
    case unavailable

    static func from(_ status: CLAuthorizationStatus) -> CommunityLocationPermission {
        switch status {
        case .notDetermined: return .notDetermined
        case .authorizedWhenInUse, .authorizedAlways: return .authorized
        case .denied: return .denied
        case .restricted: return .restricted
        @unknown default: return .unavailable
        }
    }

    /// 需要提示用户的文案 key（nil = 无需提示）
    var messageKey: String? {
        switch self {
        case .denied, .restricted:
            return "community_location_permission_denied"
        case .unavailable:
            return "community_location_unavailable"
        case .notDetermined, .authorized:
            return nil
        }
    }
}

/// 选点页自动定位决策（进入选点页时展示手机附近位置）：
/// 已有初始选中位置（编辑预填）时不自动定位；未决定权限时自动请求一次；
/// 已授权直接定位；拒绝 / 受限 / 服务不可用只提示，仍可搜索与拖图选点。
enum CommunityLocationAutoLocateAction: Equatable {
    case none
    case requestAuthorization
    case startLocating
    case showHint(String)
}

/// 选点页纯映射与规则（IOS-APP-DSN-CR-039 §47.5）：
/// MapKit 无原生 poiId → 提交空串；坐标系统一 GCJ-02；缺失字段不补 0。
enum CommunityLocationPickerSupport {

    /// 全链路单点常量（真机实测确认；有偏差只改 `CommunityPostLocation.appleMapsCoordType`）
    static let coordType = CommunityPostLocation.appleMapsCoordType

    /// 候选点默认地图中心（北京天安门；仅用于无初始位置时展示底图，不作为选择结果）
    static let defaultCenter = CLLocationCoordinate2D(latitude: 39.9087, longitude: 116.3975)

    /// 地址拼接：过滤空串、连续重复；中文区划直接拼接，非中文用逗号分隔
    static func composedAddress(parts: [String?]) -> String {
        var values: [String] = []
        for part in parts {
            guard let raw = part?.trimmingCharacters(in: .whitespacesAndNewlines),
                  !raw.isEmpty,
                  !values.contains(raw) else { continue }
            values.append(raw)
        }
        guard !values.isEmpty else { return "" }
        let containsCJK = values.contains { value in
            value.range(of: "\\p{Han}", options: .regularExpression) != nil
        }
        return values.joined(separator: containsCJK ? "" : ", ")
    }

    /// 由地名 / 地址 / 坐标构造回传地点：名称与地址全空或坐标非法时返回 nil（不伪造）
    static func makeLocation(name: String?,
                             address: String?,
                             latitude: Double,
                             longitude: Double) -> CommunityPostLocation? {
        let trimmedName = name?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let trimmedAddress = address?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        guard !trimmedName.isEmpty || !trimmedAddress.isEmpty else { return nil }
        guard latitude.isFinite, longitude.isFinite,
              (-90.0...90.0).contains(latitude),
              (-180.0...180.0).contains(longitude) else {
            return nil
        }
        return CommunityPostLocation(poiId: "",
                                     name: trimmedName,
                                     address: trimmedAddress,
                                     longitude: longitude,
                                     latitude: latitude,
                                     coordType: coordType)
    }

    /// 搜索结果条目 → 选点结果（名称缺失用地址兜底，坐标非法丢弃）
    static func makeSearchResult(name: String?,
                                 address: String?,
                                 latitude: Double,
                                 longitude: Double) -> CommunityLocationSearchResult? {
        guard let location = makeLocation(name: name,
                                          address: address,
                                          latitude: latitude,
                                          longitude: longitude) else {
            return nil
        }
        let displayName = !location.name.isEmpty ? location.name : location.address
        return CommunityLocationSearchResult(id: "\(displayName)-\(latitude)-\(longitude)",
                                             name: location.name,
                                             address: location.address,
                                             latitude: latitude,
                                             longitude: longitude)
    }

    /// 地图选点 / 定位结果 → 可选中地点（必须有名称或地址）
    static func makeSelection(name: String?,
                              address: String?,
                              latitude: Double,
                              longitude: Double) -> CommunityPostLocation? {
        return makeLocation(name: name, address: address, latitude: latitude, longitude: longitude)
    }

    /// 进入选点页时的自动定位决策
    static func autoLocateAction(locationServicesEnabled: Bool,
                                 permission: CommunityLocationPermission,
                                 hasSelection: Bool) -> CommunityLocationAutoLocateAction {
        if hasSelection { return .none }
        guard locationServicesEnabled else {
            return .showHint("community_location_unavailable")
        }
        switch permission {
        case .notDetermined:
            return .requestAuthorization
        case .authorized:
            return .startLocating
        case .denied, .restricted:
            return .showHint(permission.messageKey ?? "community_location_unavailable")
        case .unavailable:
            return .showHint("community_location_unavailable")
        }
    }
}
