//
//  CrmBean.swift
//  iov
//
//  Created by CR IOS-APP-DSN-CR-043 on 2026/12/24.
//

import Foundation

// MARK: - 状态枚举

/// 试驾预约单状态（MKT-CRM `TestDriveAppointmentStatus`）。
///
/// 纪律：未知枚举走 `.unknown(raw:)` 兜底，不猜测语义；终态/可自助操作判定只在此处。
enum CrmTestDriveStatus: Equatable {
    case pendingConfirm
    case confirmed
    case completed
    case noShow
    case cancelled
    case unknown(String)

    init(raw: String?) {
        let value = (raw ?? "").trimmingCharacters(in: .whitespacesAndNewlines).uppercased()
        switch value {
        case "PENDING_CONFIRM": self = .pendingConfirm
        case "CONFIRMED": self = .confirmed
        case "COMPLETED": self = .completed
        case "NO_SHOW": self = .noShow
        case "CANCELLED": self = .cancelled
        default: self = .unknown(value)
        }
    }

    /// 服务端原始字符串（`.unknown` 保留原始串，可能为空）
    var rawValue: String {
        switch self {
        case .pendingConfirm: return "PENDING_CONFIRM"
        case .confirmed: return "CONFIRMED"
        case .completed: return "COMPLETED"
        case .noShow: return "NO_SHOW"
        case .cancelled: return "CANCELLED"
        case let .unknown(raw): return raw
        }
    }

    /// 终态：不可再流转（已完成 / 爽约 / 已取消）
    var isTerminal: Bool {
        switch self {
        case .completed, .noShow, .cancelled:
            return true
        default:
            return false
        }
    }

    /// 进行中：允许自助取消 / 改期（时间窗仍以服务端为准）
    var allowsSelfService: Bool {
        switch self {
        case .pendingConfirm, .confirmed:
            return true
        default:
            return false
        }
    }
}

// MARK: - 门店 / 车系

/// 门店主数据（`GET /api/mobile/crm/v1/test-drive/meta/dealerships` 的 `data[]`）
struct CrmDealershipDTO: Codable, Equatable {
    var code: String
    var name: String
    var address: String?

    enum CodingKeys: String, CodingKey {
        case code, name, address
    }

    init(code: String = "", name: String = "", address: String? = nil) {
        self.code = code
        self.name = name
        self.address = address
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        code = TolerantNumber.nonEmptyString(container, forKey: .code) ?? ""
        name = TolerantNumber.nonEmptyString(container, forKey: .name) ?? ""
        address = TolerantNumber.nonEmptyString(container, forKey: .address)
    }

    /// 缺 code / name 的条目无法展示或提交，服务层过滤
    var isValid: Bool { !code.isEmpty && !name.isEmpty }
}

/// 车系主数据（`GET /api/mobile/crm/v1/test-drive/meta/series` 的 `data[]`）
struct CrmVehicleSeriesDTO: Codable, Equatable {
    var code: String
    var name: String

    enum CodingKeys: String, CodingKey {
        case code, name
    }

    init(code: String = "", name: String = "") {
        self.code = code
        self.name = name
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        code = TolerantNumber.nonEmptyString(container, forKey: .code) ?? ""
        name = TolerantNumber.nonEmptyString(container, forKey: .name) ?? ""
    }

    var isValid: Bool { !code.isEmpty && !name.isEmpty }
}

// MARK: - 时段

/// 试驾时段配额（`GET /api/mobile/crm/v1/test-drive/meta/slots` 的 `data[]`）
struct CrmTestDriveSlotDTO: Codable, Equatable {
    var id: Int64?
    var dealershipCode: String
    var testDriveDate: String?
    var slotCode: String
    /// 变长字符串（`HH:mm` 或 `HH:mm:ss`），直接透传，不本地改写
    var startTime: String?
    var endTime: String?
    var quota: Int64?
    var bookedCount: Int64?
    var remainingCount: Int64?

    enum CodingKeys: String, CodingKey {
        case id, dealershipCode, testDriveDate, slotCode, startTime, endTime, quota, bookedCount, remainingCount
    }

    init(id: Int64? = nil,
         dealershipCode: String = "",
         testDriveDate: String? = nil,
         slotCode: String = "",
         startTime: String? = nil,
         endTime: String? = nil,
         quota: Int64? = nil,
         bookedCount: Int64? = nil,
         remainingCount: Int64? = nil) {
        self.id = id
        self.dealershipCode = dealershipCode
        self.testDriveDate = testDriveDate
        self.slotCode = slotCode
        self.startTime = startTime
        self.endTime = endTime
        self.quota = quota
        self.bookedCount = bookedCount
        self.remainingCount = remainingCount
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        id = TolerantNumber.int64(container, forKey: .id)
        dealershipCode = TolerantNumber.nonEmptyString(container, forKey: .dealershipCode) ?? ""
        testDriveDate = TolerantNumber.nonEmptyString(container, forKey: .testDriveDate)
        slotCode = TolerantNumber.nonEmptyString(container, forKey: .slotCode) ?? ""
        startTime = TolerantNumber.nonEmptyString(container, forKey: .startTime)
        endTime = TolerantNumber.nonEmptyString(container, forKey: .endTime)
        quota = TolerantNumber.int64(container, forKey: .quota)
        bookedCount = TolerantNumber.int64(container, forKey: .bookedCount)
        remainingCount = TolerantNumber.int64(container, forKey: .remainingCount)
    }

    /// 缺 slotCode 的时段无法提交
    var isValid: Bool { !slotCode.isEmpty }

    /// 明确剩余配额为 0（或负值）时按约满处理；字段缺失不伪造约满，交由服务端兜底
    var isFull: Bool {
        guard let remainingCount = remainingCount else { return false }
        return remainingCount <= 0
    }
}

// MARK: - 预约单

/// 试驾预约单视图（`CrmTestDriveAppointmentView`）
struct CrmTestDriveAppointmentDTO: Codable, Equatable {
    var appointmentNo: String
    var userId: String
    var userName: String
    var phone: String
    var seriesCode: String
    /// 主数据回显名称（缺失时展示层回退编码）
    var seriesName: String?
    var dealershipCode: String
    var dealershipName: String?
    /// ISO LocalDate（`yyyy-MM-dd`），保持字符串不转时区
    var testDriveDate: String?
    var slotCode: String
    /// 时段展示（如 `09:00-10:00`，缺失时展示层回退 slotCode）
    var slotTime: String?
    var statusRaw: String
    var salesStaffId: String?
    var remark: String?
    var hasLicense: Bool?
    var originAppointmentNo: String?
    var cancelReason: String?
    var reminderSent: Bool?
    var createdAtText: String?
    var updatedAtText: String?

    enum CodingKeys: String, CodingKey {
        case appointmentNo, userId, userName, phone, seriesCode, seriesName
        case dealershipCode, dealershipName, testDriveDate, slotCode, slotTime
        case statusRaw = "status"
        case salesStaffId, remark, hasLicense, originAppointmentNo, cancelReason, reminderSent
        case createdAtText = "createdAt"
        case updatedAtText = "updatedAt"
    }

    init(appointmentNo: String = "",
         userId: String = "",
         userName: String = "",
         phone: String = "",
         seriesCode: String = "",
         seriesName: String? = nil,
         dealershipCode: String = "",
         dealershipName: String? = nil,
         testDriveDate: String? = nil,
         slotCode: String = "",
         slotTime: String? = nil,
         statusRaw: String = "",
         salesStaffId: String? = nil,
         remark: String? = nil,
         hasLicense: Bool? = nil,
         originAppointmentNo: String? = nil,
         cancelReason: String? = nil,
         reminderSent: Bool? = nil,
         createdAtText: String? = nil,
         updatedAtText: String? = nil) {
        self.appointmentNo = appointmentNo
        self.userId = userId
        self.userName = userName
        self.phone = phone
        self.seriesCode = seriesCode
        self.seriesName = seriesName
        self.dealershipCode = dealershipCode
        self.dealershipName = dealershipName
        self.testDriveDate = testDriveDate
        self.slotCode = slotCode
        self.slotTime = slotTime
        self.statusRaw = statusRaw
        self.salesStaffId = salesStaffId
        self.remark = remark
        self.hasLicense = hasLicense
        self.originAppointmentNo = originAppointmentNo
        self.cancelReason = cancelReason
        self.reminderSent = reminderSent
        self.createdAtText = createdAtText
        self.updatedAtText = updatedAtText
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        appointmentNo = TolerantNumber.nonEmptyString(container, forKey: .appointmentNo) ?? ""
        userId = TolerantNumber.nonEmptyString(container, forKey: .userId) ?? ""
        userName = TolerantNumber.nonEmptyString(container, forKey: .userName) ?? ""
        phone = TolerantNumber.nonEmptyString(container, forKey: .phone) ?? ""
        seriesCode = TolerantNumber.nonEmptyString(container, forKey: .seriesCode) ?? ""
        seriesName = TolerantNumber.nonEmptyString(container, forKey: .seriesName)
        dealershipCode = TolerantNumber.nonEmptyString(container, forKey: .dealershipCode) ?? ""
        dealershipName = TolerantNumber.nonEmptyString(container, forKey: .dealershipName)
        testDriveDate = TolerantNumber.nonEmptyString(container, forKey: .testDriveDate)
        slotCode = TolerantNumber.nonEmptyString(container, forKey: .slotCode) ?? ""
        slotTime = TolerantNumber.nonEmptyString(container, forKey: .slotTime)
        statusRaw = TolerantNumber.nonEmptyString(container, forKey: .statusRaw) ?? ""
        salesStaffId = TolerantNumber.nonEmptyString(container, forKey: .salesStaffId)
        remark = TolerantNumber.nonEmptyString(container, forKey: .remark)
        hasLicense = TolerantNumber.bool(container, forKey: .hasLicense)
        originAppointmentNo = TolerantNumber.nonEmptyString(container, forKey: .originAppointmentNo)
        cancelReason = TolerantNumber.nonEmptyString(container, forKey: .cancelReason)
        reminderSent = TolerantNumber.bool(container, forKey: .reminderSent)
        createdAtText = TolerantNumber.timestampText(container, forKey: .createdAtText)
        updatedAtText = TolerantNumber.timestampText(container, forKey: .updatedAtText)
    }

    /// 缺 appointmentNo 的条目无法作为分页去重键 / 详情跳转键，服务层过滤
    var isValid: Bool { !appointmentNo.isEmpty }

    /// 状态映射（未知枚举走 unknown 兜底）
    var status: CrmTestDriveStatus { CrmTestDriveStatus(raw: statusRaw) }

    /// 创建时间（ISO-8601 走统一解析入口；解析失败为 nil，不用「此刻」兜底）
    var createdAt: Date? {
        guard let createdAtText else { return nil }
        return TspManager.parseTimestamp(from: createdAtText)
    }

    var updatedAt: Date? {
        guard let updatedAtText else { return nil }
        return TspManager.parseTimestamp(from: updatedAtText)
    }

    /// 改期来源原单号（仅新单有值，指向旧单）
    var originNo: String? {
        guard let originAppointmentNo, !originAppointmentNo.isEmpty else { return nil }
        return originAppointmentNo
    }
}

// MARK: - 泛型分页

/// 物理分页（`CrmPageView<T>`）：`{items,total,page,size}`
struct CrmPageDTO<Item: Codable & Equatable>: Codable, Equatable {
    var items: [Item]
    var total: Int64
    var page: Int
    var size: Int

    enum CodingKeys: String, CodingKey {
        case items, total, page, size
    }

    init(items: [Item] = [], total: Int64 = 0, page: Int = 0, size: Int = 10) {
        self.items = items
        self.total = total
        self.page = page
        self.size = size
    }

    init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        items = (try? container.decode([Item].self, forKey: .items)) ?? []
        // 负值归 0（不伪造有效分页）
        total = max(TolerantNumber.int64(container, forKey: .total) ?? 0, 0)
        page = max(Int(TolerantNumber.int64(container, forKey: .page) ?? 0), 0)
        size = max(Int(TolerantNumber.int64(container, forKey: .size) ?? 0), 0)
    }
}

// MARK: - 请求体

/// 创建预约请求（`POST /appointments`）
struct CrmTestDriveCreateRequest: Codable, Equatable {
    var userName: String
    var phone: String
    var seriesCode: String
    var dealershipCode: String
    var testDriveDate: String
    var slotCode: String
    var remark: String?
    var hasLicense: Bool

    init(userName: String,
         phone: String,
         seriesCode: String,
         dealershipCode: String,
         testDriveDate: String,
         slotCode: String,
         remark: String? = nil,
         hasLicense: Bool) {
        self.userName = userName
        self.phone = phone
        self.seriesCode = seriesCode
        self.dealershipCode = dealershipCode
        self.testDriveDate = testDriveDate
        self.slotCode = slotCode
        self.remark = remark
        self.hasLicense = hasLicense
    }

    /// 请求体字典：仅携带契约字段，remark 为空不携带
    var parameters: [String: Any] {
        var body: [String: Any] = [
            "userName": userName,
            "phone": phone,
            "seriesCode": seriesCode,
            "dealershipCode": dealershipCode,
            "testDriveDate": testDriveDate,
            "slotCode": slotCode,
            "hasLicense": hasLicense
        ]
        if let remark = remark?.trimmingCharacters(in: .whitespacesAndNewlines), !remark.isEmpty {
            body["remark"] = remark
        }
        return body
    }
}

/// 改期请求（`POST /appointments/{appointmentNo}/action/reschedule`）
struct CrmTestDriveRescheduleRequest: Codable, Equatable {
    var testDriveDate: String
    var slotCode: String
    var remark: String?
    /// 可选：未传沿用原单门店
    var dealershipCode: String?
    /// 可选：未传沿用原单车系
    var seriesCode: String?

    init(testDriveDate: String,
         slotCode: String,
         remark: String? = nil,
         dealershipCode: String? = nil,
         seriesCode: String? = nil) {
        self.testDriveDate = testDriveDate
        self.slotCode = slotCode
        self.remark = remark
        self.dealershipCode = dealershipCode
        self.seriesCode = seriesCode
    }

    var parameters: [String: Any] {
        var body: [String: Any] = [
            "testDriveDate": testDriveDate,
            "slotCode": slotCode
        ]
        if let remark = remark?.trimmingCharacters(in: .whitespacesAndNewlines), !remark.isEmpty {
            body["remark"] = remark
        }
        if let dealershipCode = dealershipCode?.trimmingCharacters(in: .whitespacesAndNewlines), !dealershipCode.isEmpty {
            body["dealershipCode"] = dealershipCode
        }
        if let seriesCode = seriesCode?.trimmingCharacters(in: .whitespacesAndNewlines), !seriesCode.isEmpty {
            body["seriesCode"] = seriesCode
        }
        return body
    }
}

/// 取消预约请求（`POST /appointments/{appointmentNo}/action/cancel`）
struct CrmTestDriveCancelRequest: Codable, Equatable {
    var cancelReason: String?

    init(cancelReason: String? = nil) {
        self.cancelReason = cancelReason
    }

    var parameters: [String: Any] {
        if let cancelReason = cancelReason?.trimmingCharacters(in: .whitespacesAndNewlines), !cancelReason.isEmpty {
            return ["cancelReason": cancelReason]
        }
        return [:]
    }
}
