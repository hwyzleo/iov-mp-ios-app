//
//  CrmServiceProtocol.swift
//  iov
//
//  Created by CR IOS-APP-DSN-CR-043 on 2026/12/24.
//

import Foundation

/// 预约试驾服务（MKT-CRM `/api/mobile/crm/v1/test-drive`，IOS-APP-DSN-CR-043 §51.2）。
///
/// 只保留 Protocol + Real：**不提供 mock 成功实现**，避免假预约/假时段回流。
/// 失败统一为 `CrmFailure`，调用方只消费分类结果与文案 key。
protocol CrmServiceProtocol {

    /// 门店列表（`GET /meta/dealerships`）
    func loadDealerships(serviceType: String?,
                         provinceCode: String?,
                         cityCode: String?,
                         completion: @escaping (Result<[CrmDealershipDTO], CrmFailure>) -> Void)

    /// 车系列表（`GET /meta/series`）
    func loadSeries(brandCode: String?,
                    completion: @escaping (Result<[CrmVehicleSeriesDTO], CrmFailure>) -> Void)

    /// 可用时段（`GET /meta/slots`，dealershipCode 与 testDriveDate 必填）
    func loadSlots(dealershipCode: String,
                   testDriveDate: String,
                   completion: @escaping (Result<[CrmTestDriveSlotDTO], CrmFailure>) -> Void)

    /// 创建预约（`POST /appointments`）
    func createAppointment(_ request: CrmTestDriveCreateRequest,
                           completion: @escaping (Result<CrmTestDriveAppointmentDTO, CrmFailure>) -> Void)

    /// 我的预约分页（`GET /appointments`，page 0 基）
    func loadAppointments(page: Int,
                          size: Int,
                          completion: @escaping (Result<CrmPageDTO<CrmTestDriveAppointmentDTO>, CrmFailure>) -> Void)

    /// 预约详情（`GET /appointments/{appointmentNo}`）
    func loadAppointmentDetail(appointmentNo: String,
                               completion: @escaping (Result<CrmTestDriveAppointmentDTO, CrmFailure>) -> Void)

    /// 取消预约（`POST /appointments/{appointmentNo}/action/cancel`）
    func cancelAppointment(appointmentNo: String,
                           cancelReason: String?,
                           completion: @escaping (Result<CrmTestDriveAppointmentDTO, CrmFailure>) -> Void)

    /// 改期（`POST /appointments/{appointmentNo}/action/reschedule`）
    func rescheduleAppointment(appointmentNo: String,
                               request: CrmTestDriveRescheduleRequest,
                               completion: @escaping (Result<CrmTestDriveAppointmentDTO, CrmFailure>) -> Void)
}

// MARK: - 分页口径

/// 预约分页常量（与服务端默认 10 / 上限 50 一致）
enum CrmPaging {
    static let defaultPageSize = CrmAPI.crmDefaultPageSize
    static let maxPageSize = CrmAPI.crmMaxPageSize

    static func clampPage(_ page: Int) -> Int {
        max(page, 0)
    }

    static func clampPageSize(_ size: Int) -> Int {
        min(max(size, 1), maxPageSize)
    }
}

// MARK: - 表单校验（本地拦截，零请求）

/// 手机号 / 必填项本地校验（手机号 11 位大陆手机号；`hasLicense` 必填）
enum CrmValidation {

    static func trimmed(_ text: String) -> String {
        text.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    static func isNonEmpty(_ text: String) -> Bool {
        !trimmed(text).isEmpty
    }

    /// 11 位大陆手机号：1 开头，第二位 3~9，其余为 ASCII 数字
    static func isValidPhone(_ text: String) -> Bool {
        let value = trimmed(text)
        guard value.count == 11 else { return false }
        let chars = Array(value)
        guard chars.allSatisfy({ $0 >= "0" && $0 <= "9" }) else { return false }
        guard chars[0] == "1" else { return false }
        return chars[1] >= "3" && chars[1] <= "9"
    }

    /// 当前本地日期格式化为 ISO LocalDate（`yyyy-MM-dd`）
    static func isoDateString(from date: Date, timeZone: TimeZone = .current) -> String {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.calendar = Calendar(identifier: .gregorian)
        formatter.timeZone = timeZone
        formatter.dateFormat = "yyyy-MM-dd"
        return formatter.string(from: date)
    }

    /// ISO LocalDate（`yyyy-MM-dd`）解析为本地日期（失败回退当前日期）
    static func date(fromISODate text: String, timeZone: TimeZone = .current) -> Date {
        let formatter = DateFormatter()
        formatter.locale = Locale(identifier: "en_US_POSIX")
        formatter.calendar = Calendar(identifier: .gregorian)
        formatter.timeZone = timeZone
        formatter.dateFormat = "yyyy-MM-dd"
        return formatter.date(from: trimmed(text)) ?? Date()
    }
}
