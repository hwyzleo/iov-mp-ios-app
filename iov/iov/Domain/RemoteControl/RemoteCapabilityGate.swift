//
//  RemoteCapabilityGate.swift
//  iov
//
//  Created by CR IOS-APP-DSN-CR-014 on 2026/11/30.
//
//  能力门禁（IOS-APP-DSN-CR-014 §5.5 / D-014-16 / MAJ-03）
//
//  入口可用性与字段展示**以 `capabilities` 为准**；
//  本地静态白名单仅在 `capabilities == nil`（旧云端 / 降级）时兼底。
//

import Foundation

// MARK: - 字段目录（IOS-APP-DSN-CR-016：与 TSP CR-026 的 29 个 P0 字段一一对应）

enum RemoteControlFieldCatalog {

    // 门窗锁 / 车窗（CR-023 基线 5 项）
    static let lockState = "LOCK_STATE"
    static let windowFrontLeft = "WINDOW_FRONT_LEFT_POSITION"
    static let windowFrontRight = "WINDOW_FRONT_RIGHT_POSITION"
    static let windowRearLeft = "WINDOW_REAR_LEFT_POSITION"
    static let windowRearRight = "WINDOW_REAR_RIGHT_POSITION"

    // 能源（CR-026 新增）
    static let batterySoc = "BATTERY_SOC"
    static let fuelLevelPercent = "FUEL_LEVEL_PERCENT"
    static let totalRange = "TOTAL_RANGE"
    static let evRange = "EV_RANGE"

    // 四门锁（CR-026 新增，独立于整车锁态）
    static let doorFrontLeftLock = "DOOR_FRONT_LEFT_LOCK_STATE"
    static let doorFrontRightLock = "DOOR_FRONT_RIGHT_LOCK_STATE"
    static let doorRearLeftLock = "DOOR_REAR_LEFT_LOCK_STATE"
    static let doorRearRightLock = "DOOR_REAR_RIGHT_LOCK_STATE"

    // 行驶与充电（CR-026 新增）
    static let drivingState = "DRIVING_STATE"
    static let gearState = "GEAR_STATE"
    static let powerMode = "POWER_MODE"
    static let chargingState = "CHARGING_STATE"
    static let odometer = "ODOMETER"
    static let chargePortDoorState = "CHARGE_PORT_DOOR_STATE"
    static let fuelDoorState = "FUEL_DOOR_STATE"

    // 轮胎（CR-026 新增）
    static let tirePressureFrontLeft = "TIRE_PRESSURE_FRONT_LEFT"
    static let tirePressureFrontRight = "TIRE_PRESSURE_FRONT_RIGHT"
    static let tirePressureRearLeft = "TIRE_PRESSURE_REAR_LEFT"
    static let tirePressureRearRight = "TIRE_PRESSURE_REAR_RIGHT"

    // 位置（CR-026 新增；未授权时 reasonCode=PRIVACY_NOT_GRANTED）
    static let locationLatitude = "LOCATION_LATITUDE"
    static let locationLongitude = "LOCATION_LONGITUDE"
    static let locationAltitude = "LOCATION_ALTITUDE"
    static let vehicleHeading = "VEHICLE_HEADING"
    static let vehicleSpeed = "VEHICLE_SPEED"

    // P2 占位（未启用，不属于 29 项默认支持集）
    static let climateState = "CLIMATE_STATE"
    static let climateTargetTemp = "CLIMATE_TARGET_TEMP"
    static let climateCabinTemp = "CLIMATE_CABIN_TEMP"

    /// 29 个 P0 字段目录（与 TSP `vss-fields-2` / `cap-v2` 的 default-fields 对应）。
    /// P2 三项不在目录内，不得据此启用。
    static let all: Set<String> = [
        lockState,
        windowFrontLeft, windowFrontRight, windowRearLeft, windowRearRight,
        batterySoc, fuelLevelPercent, totalRange, evRange,
        doorFrontLeftLock, doorFrontRightLock, doorRearLeftLock, doorRearRightLock,
        drivingState, gearState, powerMode, chargingState, odometer,
        chargePortDoorState, fuelDoorState,
        tirePressureFrontLeft, tirePressureFrontRight, tirePressureRearLeft, tirePressureRearRight,
        locationLatitude, locationLongitude, locationAltitude, vehicleHeading, vehicleSpeed
    ]

    /// 四个车窗位置字段码（按契约顺序）
    static let windowFieldCodes: [String] = [
        windowFrontLeft, windowFrontRight, windowRearLeft, windowRearRight
    ]

    /// 四个车门锁字段码
    static let doorLockFieldCodes: [String] = [
        doorFrontLeftLock, doorFrontRightLock, doorRearLeftLock, doorRearRightLock
    ]

    /// 四个胎压字段码
    static let tirePressureFieldCodes: [String] = [
        tirePressureFrontLeft, tirePressureFrontRight, tirePressureRearLeft, tirePressureRearRight
    ]

    /// 位置四字段（未授权时由云端隐私投影为 PRIVACY_NOT_GRANTED）
    static let locationFieldCodes: [String] = [
        locationLatitude, locationLongitude, locationAltitude, vehicleHeading
    ]
}

// MARK: - 能力描述

struct RemoteCapability: Equatable {
    var supportedOperations: Set<RemoteOperationType>
    var supportedFields: Set<String>
    var unsupportedFields: Set<String>
    var version: String?
    /// false = 本地 FALLBACK 兼底（不是第二事实源）
    var isFromCloud: Bool
}

/// 字段渲染策略
enum FieldRenderPolicy: Equatable {
    case visible
    case hidden
}

// MARK: - 门禁

enum RemoteCapabilityGate {

    /// `capabilities != nil` → 以云端为准；否则走本地兼底
    static func resolve(snapshot: VehicleStatusSnapshotDTO?) -> RemoteCapability {
        guard let capabilities = snapshot?.capabilities else {
            return RemoteControlCapabilityFallback.capability
        }
        var operations: Set<RemoteOperationType> = []
        for raw in capabilities.supportedOperations ?? [] {
            if let type = RemoteOperationType(rawValue: raw.uppercased()) {
                operations.insert(type)
            }
            // 未识别的 operationType 不加白：能力未知即 fail-closed
        }
        return RemoteCapability(
            supportedOperations: operations,
            supportedFields: Set((capabilities.supportedFields ?? []).map { $0.uppercased() }),
            unsupportedFields: Set((capabilities.unsupportedFields ?? []).map { $0.uppercased() }),
            version: capabilities.version,
            isFromCloud: true
        )
    }

    static func isOperationEnabled(_ type: RemoteOperationType, in capability: RemoteCapability) -> Bool {
        return capability.supportedOperations.contains(type)
    }

    /// 判定顺序：`unsupportedFields` 命中 → 隐藏；否则以 `supportedFields` 为准
    static func shouldRenderField(_ code: String, in capability: RemoteCapability) -> FieldRenderPolicy {
        let normalized = code.uppercased()
        if capability.unsupportedFields.contains(normalized) {
            return .hidden
        }
        return capability.supportedFields.contains(normalized) ? .visible : .hidden
    }
}

// MARK: - 本地兼底（唯一的 FALLBACK 定义处）

/// `capabilities == nil` 时的本地静态白名单：
/// 8 个 `operationType` + 29 个 P0 字段码。
/// **FALLBACK: capabilities 缺失时的兜底，不是第二事实源**（服务端 `401203` 才是最终裁判）。
enum RemoteControlCapabilityFallback {

    static let capability = RemoteCapability(
        supportedOperations: Set(RemoteOperationType.allCases),
        supportedFields: RemoteControlFieldCatalog.all,
        unsupportedFields: [],
        version: nil,
        isFromCloud: false
    )
}
