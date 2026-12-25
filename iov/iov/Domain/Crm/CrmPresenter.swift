//
//  CrmPresenter.swift
//  iov
//
//  Created by CR IOS-APP-DSN-CR-043 on 2026/12/24.
//

import Foundation

/// 预约单状态语义色调（视图映射为 AppTheme 颜色，Domain 不写死色值）
enum CrmStatusTone: Equatable {
    case success
    case warning
    case danger
    case neutral
    case muted
}

/// 预约试驾展示层映射（纯函数，可单测）。
///
/// 纪律：
/// - 状态未知走 unknown 兜底不猜测；
/// - 名称回显缺失回退编码，不伪造；
/// - 改期关系由「新单.originAppointmentNo == 旧单.appointmentNo」推导，未加载到新单时旧单仅按服务端状态展示。
enum CrmPresenter {

    // MARK: - 分页

    /// `hasMore = (page + 1) * size < total`，加法/乘法溢出保护
    static func hasMore(page: Int, size: Int, total: Int64) -> Bool {
        guard page >= 0, size > 0, total > 0 else { return false }
        let (next, addOverflow) = page.addingReportingOverflow(1)
        if addOverflow { return false }
        let (product, mulOverflow) = Int64(next).multipliedReportingOverflow(by: Int64(size))
        if mulOverflow { return false }
        return product < total
    }

    // MARK: - 状态映射

    static func statusTitleKey(_ status: CrmTestDriveStatus) -> String {
        switch status {
        case .pendingConfirm: return "crm_status_pending_confirm"
        case .confirmed: return "crm_status_confirmed"
        case .completed: return "crm_status_completed"
        case .noShow: return "crm_status_no_show"
        case .cancelled: return "crm_status_cancelled"
        case .unknown: return "crm_status_unknown"
        }
    }

    static func statusTone(_ status: CrmTestDriveStatus) -> CrmStatusTone {
        switch status {
        case .pendingConfirm: return .warning
        case .confirmed, .completed: return .success
        case .noShow: return .danger
        case .cancelled: return .muted
        case .unknown: return .muted
        }
    }

    static let rescheduledTitleKey = "crm_status_rescheduled"

    // MARK: - 字段回显

    static func seriesDisplayName(_ appointment: CrmTestDriveAppointmentDTO) -> String {
        if let name = appointment.seriesName, !name.isEmpty { return name }
        return appointment.seriesCode
    }

    static func dealershipDisplayName(_ appointment: CrmTestDriveAppointmentDTO) -> String {
        if let name = appointment.dealershipName, !name.isEmpty { return name }
        return appointment.dealershipCode
    }

    static func slotDisplayText(_ appointment: CrmTestDriveAppointmentDTO) -> String {
        if let time = appointment.slotTime, !time.isEmpty { return time }
        return appointment.slotCode
    }

    static func dateDisplayText(_ testDriveDate: String?) -> String {
        guard let value = testDriveDate?.trimmingCharacters(in: .whitespacesAndNewlines), !value.isEmpty else {
            return ""
        }
        return value
    }

    static func timeText(_ date: Date?) -> String? {
        guard let date = date else { return nil }
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.dateFormat = "yyyy-MM-dd HH:mm"
        return formatter.string(from: date)
    }

    // MARK: - 时段

    /// 时段标题：`startTime-endTime`（缺失回退 slotCode）
    static func slotTitle(_ slot: CrmTestDriveSlotDTO) -> String {
        let start = slot.startTime?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        let end = slot.endTime?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
        if !start.isEmpty && !end.isEmpty {
            return "\(start)-\(end)"
        }
        if !start.isEmpty { return start }
        return slot.slotCode
    }

    /// 剩余配额展示（nil 表示服务端未返回，不伪造数字）
    static func slotRemainingText(_ slot: CrmTestDriveSlotDTO) -> String? {
        guard let remaining = slot.remainingCount else { return nil }
        return String(format: NSLocalizedString("crm_slot_remaining_format", comment: ""), max(remaining, 0))
    }

    // MARK: - 改期两条关系

    /// 旧单的新单号：查找 `new.originAppointmentNo == old.appointmentNo` 的新单（仅基于已加载列表，不伪造）
    static func rescheduledTargetNo(for appointmentNo: String,
                                    in items: [CrmTestDriveAppointmentDTO]) -> String? {
        let target = appointmentNo.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !target.isEmpty else { return nil }
        return items.first(where: { $0.originNo == target && $0.appointmentNo != target })?.appointmentNo
    }

    /// 行点击目标：旧单若在已加载列表中可推导出新单则跳新单，否则进本单详情
    static func tapTargetNo(for appointment: CrmTestDriveAppointmentDTO,
                            in items: [CrmTestDriveAppointmentDTO]) -> String {
        if let newNo = rescheduledTargetNo(for: appointment.appointmentNo, in: items) {
            return newNo
        }
        return appointment.appointmentNo
    }

    /// 是否展示「已改期」标记：仅旧单且当前已加载列表中能对应到新单
    static func isRescheduledOld(_ appointment: CrmTestDriveAppointmentDTO,
                                 in items: [CrmTestDriveAppointmentDTO]) -> Bool {
        rescheduledTargetNo(for: appointment.appointmentNo, in: items) != nil
    }
}
