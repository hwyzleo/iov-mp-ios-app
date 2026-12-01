//
//  SnapshotFieldPresenter.swift
//  iov
//
//  Created by CR IOS-APP-DSN-CR-014 on 2026/11/30.
//
//  快照展示口径（IOS-APP-DSN-CR-014 §7.2 / §10 / D-014-7）
//
//  纪律（严禁默认值或 mock 冒充）：
//  - 判定顺序：① 能力门禁隐藏 → 不渲染；② `quality` 非 VALID → 对应质量文案；
//    ③ VALID 但 `value == nil` → 「未知」；④ VALID 且 `now > expiresAt` → 过期口径（标注但不当作有效）；
//    ⑤ 其余 → 值 + `collectedAt`（本地时区）；
//  - 顶层 `overallQuality`（4 值）与字段 `quality`（5 值）是**两套独立命名空间**，不得交叉回退；
//  - 不使用字段 `receivedAt` 作为采集时间或新鲜度；
//  - 未登记 `fieldCode` 显示原值，不猜测语义。
//

import Foundation

// MARK: - 值展示

enum FieldValueDisplay: Equatable {
    /// 已格式化数值，如 `50%` / `24.5℃`
    case text(String)
    /// 本地化文案 key，如 `remote_field_value_unknown`
    case localizedKey(String)
}

struct SnapshotFieldViewState: Equatable, Identifiable {
    var id: String { fieldCode }
    var fieldCode: String
    /// 有映射的标题 key；nil = 未登记字段（显示原 `fieldCode`）
    var titleKey: String?
    /// 未登记字段的提示 key（`remote_field_unsupported_title`）
    var unsupportedTitleKey: String?
    var valueDisplay: FieldValueDisplay
    var isValueKnown: Bool
    var quality: FieldQuality
    var qualityKey: String
    /// VALID 但已过 `expiresAt`：值可展示但必须标注过期
    var isExpired: Bool
    var reasonKey: String?
    var collectedAt: Date?
    var unit: String?
}

struct SnapshotViewState: Equatable {
    var overallQuality: OverallQuality
    var overallQualityKey: String
    var snapshotAt: Date?
    var oldestCollectedAt: Date?
    /// `overallQuality ∈ {PARTIAL, STALE}` 或最旧字段明显早于 `snapshotAt`
    var showsOldestField: Bool
    var isRealtime: Bool
    /// 非实时固定提示 key（契约恒 false）
    var notRealtimeKey: String?
    var snapshotVersion: String?
    var fields: [SnapshotFieldViewState]
    var isEmpty: Bool
}

// MARK: - Presenter

enum SnapshotFieldPresenter {

    static let valueUnknownKey = "remote_field_value_unknown"
    static let valueLockedKey = "remote_field_value_locked"
    static let valueUnlockedKey = "remote_field_value_unlocked"
    static let unsupportedTitleKey = "remote_field_unsupported_title"
    static let emptyKey = "remote_snapshot_empty"
    static let notRealtimeKey = "remote_snapshot_not_realtime"
    static let oldestFieldKey = "remote_snapshot_oldest_field"

    /// 最旧字段与 `snapshotAt` 相差超过该阈值才提示（避免无意义噪声）
    static let oldestFieldThreshold: TimeInterval = 5 * 60

    /// 字段码 → 标题 key（**不新增目录外字段**，C-014-4）
    static func titleKey(for fieldCode: String) -> String? {
        switch fieldCode.uppercased() {
        case RemoteControlFieldCatalog.lockState: return "remote_field_lock_state"
        case RemoteControlFieldCatalog.windowFrontLeft: return "remote_field_window_front_left"
        case RemoteControlFieldCatalog.windowFrontRight: return "remote_field_window_front_right"
        case RemoteControlFieldCatalog.windowRearLeft: return "remote_field_window_rear_left"
        case RemoteControlFieldCatalog.windowRearRight: return "remote_field_window_rear_right"
        case RemoteControlFieldCatalog.climateState: return "remote_field_climate_state"
        case RemoteControlFieldCatalog.climateTargetTemp: return "remote_field_climate_target_temp"
        case RemoteControlFieldCatalog.climateCabinTemp: return "remote_field_climate_cabin_temp"
        default: return nil
        }
    }

    /// 字段级 `reasonCode` → 说明 key（未登记 → 通用「数据异常」，不展示原始码）
    static func reasonKey(for reasonCode: String?) -> String? {
        guard let code = reasonCode?.uppercased(), !code.isEmpty else { return nil }
        switch code {
        case "NOT_YET_REPORTED": return "remote_field_reason_not_yet_reported"
        case "STALE_BEYOND_TTL": return "remote_field_reason_stale_beyond_ttl"
        case "INVALID": return "remote_field_reason_invalid"
        case "TIME_SKEW": return "remote_field_reason_time_skew"
        case "MISSING_COLLECTED_AT": return "remote_field_reason_missing_collected_at"
        case "OUT_OF_ORDER": return "remote_field_reason_out_of_order"
        case "NOT_SUPPORTED": return "remote_field_reason_not_supported"
        default: return "remote_field_reason_invalid"
        }
    }

    // MARK: 单字段

    /// 单字段视图态；`nil` 表示按 `capabilities` 不渲染
    static func make(field: VehicleSnapshotFieldDTO,
                    capability: RemoteCapability,
                    now: Date = Date()) -> SnapshotFieldViewState? {
        guard RemoteCapabilityGate.shouldRenderField(field.fieldCode, in: capability) == .visible else {
            return nil
        }
        let quality = field.parsedQuality
        let mappedTitle = titleKey(for: field.fieldCode)

        var display: FieldValueDisplay
        var isKnown = false

        if quality.isUsableValue {
            if field.value == nil {
                display = .localizedKey(valueUnknownKey)
            } else {
                let formatted = format(field: field)
                display = formatted ?? .localizedKey(valueUnknownKey)
                isKnown = formatted != nil
            }
        } else {
            // 非 VALID：一律未知口径（附带质量文案），不得把值当作有效
            display = .localizedKey(valueUnknownKey)
        }

        let expired: Bool = {
            guard quality.isUsableValue, let expiresAt = field.expiresDate else { return false }
            return now > expiresAt
        }()

        return SnapshotFieldViewState(
            fieldCode: field.fieldCode,
            titleKey: mappedTitle,
            unsupportedTitleKey: mappedTitle == nil ? unsupportedTitleKey : nil,
            valueDisplay: display,
            isValueKnown: isKnown && !expired,
            quality: quality,
            qualityKey: quality.localizationKey,
            isExpired: expired,
            reasonKey: reasonKey(for: field.reasonCode),
            collectedAt: field.collectedDate,
            unit: field.unit
        )
    }

    /// 值格式化：`valueType` + `unit` 决定展示串；任何不合契约的形态 → nil（未知）
    static func format(field: VehicleSnapshotFieldDTO) -> FieldValueDisplay? {
        let code = field.fieldCode.uppercased()
        switch code {
        case RemoteControlFieldCatalog.lockState:
            guard let text = field.value?.value as? String else { return nil }
            switch text.uppercased() {
            case "LOCKED": return .localizedKey(valueLockedKey)
            case "UNLOCKED": return .localizedKey(valueUnlockedKey)
            default: return nil   // "1" / "2" / "LOCK" / 数字 → 未知识别（漂移）
            }
        case RemoteControlFieldCatalog.windowFrontLeft,
             RemoteControlFieldCatalog.windowFrontRight,
             RemoteControlFieldCatalog.windowRearLeft,
             RemoteControlFieldCatalog.windowRearRight:
            guard let percent = integerValue(field.value) else { return nil }
            guard percent >= 0, percent <= 100 else { return nil }
            return .text("\(percent)%")
        case RemoteControlFieldCatalog.climateState:
            guard let text = field.value?.value as? String else { return nil }
            let normalized = text.uppercased()
            guard ["OFF", "AUTO", "COOLING", "HEATING", "VENTILATION"].contains(normalized) else {
                return nil
            }
            return .localizedKey("remote_climate_state_\(normalized.lowercased())")
        case RemoteControlFieldCatalog.climateTargetTemp,
             RemoteControlFieldCatalog.climateCabinTemp:
            guard let celsius = decimalValue(field.value) else { return nil }
            // 合同隐含的合理区间；越界视为异常（未知），不做截断
            guard celsius >= -50, celsius <= 80 else { return nil }
            return .text(String(format: "%.1f℃", celsius))
        default:
            // 未登记字段：不猜测语义，不格式化
            return nil
        }
    }

    private static func integerValue(_ value: AnyCodable?) -> Int? {
        switch value?.value {
        case let int as Int: return int
        case let double as Double: return double == double.rounded() ? Int(double) : nil
        case let text as String: return Int(text.trimmingCharacters(in: .whitespaces))
        default: return nil
        }
    }

    private static func decimalValue(_ value: AnyCodable?) -> Double? {
        switch value?.value {
        case let int as Int: return Double(int)
        case let double as Double: return double
        case let text as String: return Double(text.trimmingCharacters(in: .whitespaces))
        default: return nil
        }
    }

    // MARK: 整包

    /// 整包视图态；`fields` 为空即空态（不得回落到 `Vehicle` 旧结构或 mock）
    static func make(snapshot: VehicleStatusSnapshotDTO?,
                    capability: RemoteCapability,
                    now: Date = Date()) -> SnapshotViewState {
        guard let snapshot else {
            return SnapshotViewState(overallQuality: .unknown,
                                     overallQualityKey: OverallQuality.unknown.localizationKey,
                                     snapshotAt: nil,
                                     oldestCollectedAt: nil,
                                     showsOldestField: false,
                                     isRealtime: false,
                                     notRealtimeKey: notRealtimeKey,
                                     snapshotVersion: nil,
                                     fields: [],
                                     isEmpty: true)
        }
        let order = RemoteControlFieldCatalog.windowFieldCodes
        let rendered: [SnapshotFieldViewState] = (snapshot.fields ?? []).compactMap { field in
            make(field: field, capability: capability, now: now)
        }.sorted { lhs, rhs in
            let li = fieldOrderIndex(lhs.fieldCode, windowOrder: order)
            let ri = fieldOrderIndex(rhs.fieldCode, windowOrder: order)
            if li == ri { return lhs.fieldCode < rhs.fieldCode }
            return li < ri
        }

        let overall = snapshot.parsedOverallQuality
        let showsOldest: Bool = {
            if overall == .partial || overall == .stale { return true }
            guard let snapshotDate = snapshot.snapshotDate,
                  let oldest = snapshot.oldestCollectedDate else { return false }
            return snapshotDate.timeIntervalSince(oldest) > oldestFieldThreshold
        }()

        return SnapshotViewState(
            overallQuality: overall,
            overallQualityKey: overall.localizationKey,
            snapshotAt: snapshot.snapshotDate,
            oldestCollectedAt: snapshot.oldestCollectedDate,
            showsOldestField: showsOldest,
            isRealtime: snapshot.isRealtimeOrUnknown,
            notRealtimeKey: snapshot.isRealtimeOrUnknown ? nil : notRealtimeKey,
            snapshotVersion: snapshot.snapshotVersion,
            fields: rendered,
            isEmpty: rendered.isEmpty
        )
    }

    private static func fieldOrderIndex(_ code: String, windowOrder: [String]) -> Int {
        let normalized = code.uppercased()
        if normalized == RemoteControlFieldCatalog.lockState { return 0 }
        if let index = windowOrder.firstIndex(of: normalized) { return 1 + index }
        if normalized == RemoteControlFieldCatalog.climateState { return 5 }
        if normalized == RemoteControlFieldCatalog.climateCabinTemp { return 6 }
        if normalized == RemoteControlFieldCatalog.climateTargetTemp { return 7 }
        return 100
    }

    /// `snapshotVersion` 未变 → 不重渲染（避免无意义刷新闪烁）
    static func shouldReplace(previous: String?, next: String?) -> Bool {
        guard let next, !next.isEmpty else { return true }
        return previous != next
    }
}
