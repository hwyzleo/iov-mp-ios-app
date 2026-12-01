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

// MARK: - 字段目录（§7.2 本期 8 个字段码）

enum RemoteControlFieldCatalog {

    static let lockState = "LOCK_STATE"
    static let windowFrontLeft = "WINDOW_FRONT_LEFT_POSITION"
    static let windowFrontRight = "WINDOW_FRONT_RIGHT_POSITION"
    static let windowRearLeft = "WINDOW_REAR_LEFT_POSITION"
    static let windowRearRight = "WINDOW_REAR_RIGHT_POSITION"
    static let climateState = "CLIMATE_STATE"
    static let climateTargetTemp = "CLIMATE_TARGET_TEMP"
    static let climateCabinTemp = "CLIMATE_CABIN_TEMP"

    /// 本期字段目录（8 个）。
    /// 不在目录的四项（车外温度 / 空气质量 / 胎压 / 胎温）本设计**不建模、不定常量、不估算**（C-014-4）。
    static let all: Set<String> = [
        lockState,
        windowFrontLeft, windowFrontRight, windowRearLeft, windowRearRight,
        climateState, climateTargetTemp, climateCabinTemp
    ]

    /// 四个车窗位置字段码（按契约顺序）
    static let windowFieldCodes: [String] = [
        windowFrontLeft, windowFrontRight, windowRearLeft, windowRearRight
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
/// 8 个 `operationType` + 本期 8 个字段码。
/// **FALLBACK: capabilities 缺失时的兼底，不是第二事实源**（服务端 `401203` 才是最终裁判）。
enum RemoteControlCapabilityFallback {

    static let capability = RemoteCapability(
        supportedOperations: Set(RemoteOperationType.allCases),
        supportedFields: RemoteControlFieldCatalog.all,
        unsupportedFields: [],
        version: nil,
        isFromCloud: false
    )
}
