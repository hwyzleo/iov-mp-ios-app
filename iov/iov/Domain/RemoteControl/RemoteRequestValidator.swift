//
//  RemoteRequestValidator.swift
//  iov
//
//  Created by CR IOS-APP-DSN-CR-014 on 2026/11/30.
//
//  `targets` / `requestedFields` / `parameters` 校验矩阵（IOS-APP-DSN-CR-014 §7.1）
//
//  纯函数：违规一律**本地拦截、不发请求**（服务端 `401204` 兜底）。
//  违规分类归 `.requestConflict`，提示修正后以**新意图（新幂等键）**重新提交。
//

import Foundation

// MARK: - 契约目录（非第二事实源：仅用于本地校验，能力门禁见 `RemoteCapabilityGate`）

enum RemoteControlTargetCatalog {

    /// 五个白名单目标键（023 §3.2）
    static let all: Set<String> = [
        "WINDOW:FRONT_LEFT",
        "WINDOW:FRONT_RIGHT",
        "WINDOW:REAR_LEFT",
        "WINDOW:REAR_RIGHT",
        "WINDOW:ALL"
    ]

    /// `WINDOW:ALL` 与具体窗互斥
    static let allKey = "WINDOW:ALL"

    /// 最大目标数
    static let maxTargets = 8

    /// `targetKey` → 本地化标题 key（未映射显示原值，不做猜测性翻译）
    static let titleKeys: [String: String] = [
        "WINDOW:ALL": "remote_target_all",
        "WINDOW:FRONT_LEFT": "remote_target_front_left",
        "WINDOW:FRONT_RIGHT": "remote_target_front_right",
        "WINDOW:REAR_LEFT": "remote_target_rear_left",
        "WINDOW:REAR_RIGHT": "remote_target_rear_right"
    ]
}

// MARK: - 校验器

enum RemoteRequestValidator {

    /// 违规项（每一项都可单测断言；不合并为一句“参数非法”）
    enum Violation: Equatable {
        case targetsRequired
        case targetsNotAllowed
        case tooManyTargets(count: Int)
        case unknownTargetKey(String)
        case duplicateTargetKey(String)
        case allTargetConflictsWithSpecific
        case unknownOperationType(String)
        case actionMismatch(targetKey: String, action: String?)
        case positionOutOfRange(targetKey: String, position: Int)
        case positionNotAllowed(targetKey: String, position: Int)
        case requestedFieldsNotAllowed
        case requestedFieldsEmpty
        case tooManyRequestedFields(count: Int)
        case unknownRequestedField(String)
        case unknownParameterKey(String)
        case parameterOutOfRange(key: String)
        case missingVIN

        /// 统一归类（§9.1）
        var error: RemoteControlError { .requestConflict }
    }

    /// 校验提交请求；返回全部违规项（空数组 = 通过）
    static func validate(_ request: RemoteOperationSubmitRequest,
                         fieldCatalog: Set<String> = RemoteControlFieldCatalog.all) -> [Violation] {
        var violations: [Violation] = []
        if request.vin.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            violations.append(.missingVIN)
        }
        guard let type = RemoteOperationType(rawValue: request.operationType) else {
            violations.append(.unknownOperationType(request.operationType))
            return violations
        }

        violations.append(contentsOf: validateTargets(request.targets, for: type))
        violations.append(contentsOf: validateRequestedFields(request.requestedFields, for: type, fieldCatalog: fieldCatalog))
        violations.append(contentsOf: validateParameters(request.parameters, for: type))
        return violations
    }

    private static func validateTargets(_ targets: [TargetVo]?, for type: RemoteOperationType) -> [Violation] {
        if type.isWindowOperation {
            guard let targets, !targets.isEmpty else { return [.targetsRequired] }
            var violations: [Violation] = []
            if targets.count > RemoteControlTargetCatalog.maxTargets {
                violations.append(.tooManyTargets(count: targets.count))
            }
            var seen: Set<String> = []
            for target in targets {
                if !RemoteControlTargetCatalog.all.contains(target.targetKey) {
                    violations.append(.unknownTargetKey(target.targetKey))
                }
                if seen.contains(target.targetKey) {
                    violations.append(.duplicateTargetKey(target.targetKey))
                }
                seen.insert(target.targetKey)

                if let action = target.action, action.uppercased() != type.windowAction {
                    violations.append(.actionMismatch(targetKey: target.targetKey, action: action))
                }
                if let position = target.positionPercent {
                    if position < 0 || position > 100 {
                        violations.append(.positionOutOfRange(targetKey: target.targetKey, position: position))
                    }
                    // 仅 WINDOW_OPEN 有效；WINDOW_CLOSE 传非 0 → 401204
                    if type == .windowClose && position != 0 {
                        violations.append(.positionNotAllowed(targetKey: target.targetKey, position: position))
                    }
                }
            }
            // WINDOW:ALL 与具体窗互斥
            if seen.contains(RemoteControlTargetCatalog.allKey) && seen.count > 1 {
                violations.append(.allTargetConflictsWithSpecific)
            }
            return violations
        }
        // 非车窗类：targets 必须缺省或空数组
        if let targets, !targets.isEmpty {
            return [.targetsNotAllowed]
        }
        return []
    }

    private static func validateRequestedFields(_ requestedFields: [String]?,
                                                for type: RemoteOperationType,
                                                fieldCatalog: Set<String>) -> [Violation] {
        guard let requestedFields else { return [] }
        // 仅 STATE_REFRESH 可传
        guard type == .stateRefresh else {
            return requestedFields.isEmpty ? [] : [.requestedFieldsNotAllowed]
        }
        if requestedFields.isEmpty { return [.requestedFieldsEmpty] }
        var violations: [Violation] = []
        if requestedFields.count > 32 {
            violations.append(.tooManyRequestedFields(count: requestedFields.count))
        }
        for field in requestedFields where !fieldCatalog.contains(field) {
            violations.append(.unknownRequestedField(field))
        }
        return violations
    }

    private static func validateParameters(_ parameters: RemoteOperationParametersDTO?,
                                           for type: RemoteOperationType) -> [Violation] {
        guard let parameters else { return [] }
        var violations: [Violation] = []
        let allowed = allowedParameterKeys(for: type)
        for key in parameters.presentKeys where !allowed.contains(key) {
            violations.append(.unknownParameterKey(key))
        }

        switch type {
        case .findVehicle:
            if let mode = parameters.mode,
               !["LIGHT_ONLY", "HORN_ONLY", "LIGHT_AND_HORN"].contains(mode.uppercased()) {
                violations.append(.parameterOutOfRange(key: "mode"))
            }
            if let seconds = parameters.durationSeconds, seconds < 1 || seconds > 30 {
                violations.append(.parameterOutOfRange(key: "durationSeconds"))
            }
        case .climateOn:
            if let temp = parameters.targetTempCelsius {
                // 16.0...30.0，步长 0.5
                if temp < 16.0 || temp > 30.0 {
                    violations.append(.parameterOutOfRange(key: "targetTempCelsius"))
                } else {
                    let steps = (temp - 16.0) / 0.5
                    if abs(steps.rounded() - steps) > 0.0001 {
                        violations.append(.parameterOutOfRange(key: "targetTempCelsius"))
                    }
                }
            }
            if let zone = parameters.zone,
               !["DRIVER", "PASSENGER", "ALL"].contains(zone.uppercased()) {
                violations.append(.parameterOutOfRange(key: "zone"))
            }
            if let minutes = parameters.durationMinutes, minutes < 1 || minutes > 30 {
                violations.append(.parameterOutOfRange(key: "durationMinutes"))
            }
        case .climateOff:
            if let zone = parameters.zone, zone.uppercased() != "ALL" {
                violations.append(.parameterOutOfRange(key: "zone"))
            }
        default:
            break
        }
        return violations
    }

    /// `operationType` → 允许的参数键（§7.1 矩阵）
    static func allowedParameterKeys(for type: RemoteOperationType) -> Set<String> {
        switch type {
        case .findVehicle: return ["mode", "durationSeconds"]
        case .climateOn: return ["targetTempCelsius", "zone", "durationMinutes"]
        case .climateOff: return ["zone"]
        case .lock, .unlock, .windowOpen, .windowClose, .stateRefresh: return []
        }
    }
}
