//
//  VehicleTypes.swift
//  iov
//
//  Created by hwyz_leo on 2024/9/1.
//

enum VehicleTypes {
    enum Intent {}
    enum Model {}
}

// MARK: - 远控入口动作（IOS-APP-DSN-CR-014）

/// 车窗入口动作。
///
/// **P1/P2 · TBD-P12**：契约目标口径（`WINDOW:FRONT_LEFT` / `positionPercent` 等）尚有
/// 「目标口径·待需求细化」标注，本期只渲染入口、不提供参数交互、**不调接口**。
enum VehicleWindowAction: String, Equatable {
    case open
    case close

    /// 契约 `operationType`
    var operationType: RemoteOperationType {
        self == .open ? .windowOpen : .windowClose
    }

    var isParameterInteractionAvailable: Bool { false }
}

/// 空调入口动作。
///
/// **P1/P2 · TBD-P12**：温度 / 风区 / 时长参数控件与本地校验矩阵待需求细化，本期只渲染入口、
/// 不提供参数交互、**不调接口**。
enum VehicleClimateAction: String, Equatable {
    case on
    case off

    /// 契约 `operationType`（「急速升温」→ `CLIMATE_ON`，「急速降温」→ `CLIMATE_OFF`）
    var operationType: RemoteOperationType {
        self == .on ? .climateOn : .climateOff
    }

    var isParameterInteractionAvailable: Bool { false }
}

/// P1/P2 待需求细化标注的文案 key（参数级交互一律不可用）
enum VehicleRemoteTodo {
    /// 车窗：目标口径·待需求细化（§22.7.3 / TC-014-26）
    static let tbdP12WindowKey = "remote_tbd_p12_window"
    /// 空调：参数级校验矩阵待需求细化（§22.5.3）
    static let tbdP12ClimateKey = "remote_tbd_p12_climate"
}

/// 高风险动作的二次确认（脱敏 VIN + 目标动作；禁止无确认批量操作）
struct RemoteControlConfirmation: Identifiable, Equatable {
    var id: String { "\(type.rawValue)" }
    var type: RemoteOperationType
    var maskedVin: String

    var titleKey: String { "remote_confirm_title" }

    var messageKey: String {
        switch type {
        case .unlock: return "remote_confirm_unlock"
        case .windowOpen: return "remote_confirm_window_open"
        case .lock: return "remote_confirm_lock"
        case .windowClose: return "remote_confirm_window_close"
        case .findVehicle: return "remote_confirm_find"
        case .climateOn: return "remote_confirm_climate_on"
        case .climateOff: return "remote_confirm_climate_off"
        case .stateRefresh: return "remote_confirm_refresh"
        }
    }
}
