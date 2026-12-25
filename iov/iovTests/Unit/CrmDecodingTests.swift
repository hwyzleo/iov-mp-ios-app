//
//  CrmDecodingTests.swift
//  iovTests
//
//  Created by CR IOS-APP-DSN-CR-043 on 2026/12/24.
//

import XCTest
@testable import iov

/// TC-043-1：CRM DTO 解码（数值/布尔容错、ISO 日期、状态未知兜底、分页）。
final class CrmDecodingTests: XCTestCase {

    private func decode<T: Decodable>(_ type: T.Type, _ payload: Any) throws -> T {
        let data = try JSONSerialization.data(withJSONObject: payload)
        return try JSONDecoder().decode(type, from: data)
    }

    // MARK: - 预约单

    func testAppointmentDecodesAllFields() throws {
        let payload = crmAppointmentJSON(appointmentNo: "cta_9",
                                         seriesName: "XREHC",
                                         dealershipName: "体验中心",
                                         slotTime: "09:00-10:00",
                                         status: "CONFIRMED",
                                         originAppointmentNo: "cta_1",
                                         cancelReason: nil,
                                         createdAt: "2026-12-24T10:00:00.506874710Z")
        let dto = try decode(CrmTestDriveAppointmentDTO.self, payload)

        XCTAssertEqual(dto.appointmentNo, "cta_9")
        XCTAssertEqual(dto.userId, "u1")
        XCTAssertEqual(dto.userName, "张三")
        XCTAssertEqual(dto.phone, "13800000000")
        XCTAssertEqual(dto.seriesCode, "S_1")
        XCTAssertEqual(dto.seriesName, "XREHC")
        XCTAssertEqual(dto.dealershipCode, "D_1")
        XCTAssertEqual(dto.dealershipName, "体验中心")
        XCTAssertEqual(dto.testDriveDate, "2026-12-25")
        XCTAssertEqual(dto.slotCode, "S1")
        XCTAssertEqual(dto.slotTime, "09:00-10:00")
        XCTAssertEqual(dto.status, .confirmed)
        XCTAssertEqual(dto.hasLicense, true)
        XCTAssertEqual(dto.originNo, "cta_1")
        XCTAssertNotNil(dto.createdAt, "ISO-8601（9 位小数秒）必须走统一解析成功")
        XCTAssertEqual(dto.remark, "请提前联系")
    }

    func testAppointmentToleratesMissingOptionalFields() throws {
        let dto = try decode(CrmTestDriveAppointmentDTO.self, [
            "appointmentNo": "cta_1",
            "status": "PENDING_CONFIRM"
        ])

        XCTAssertEqual(dto.appointmentNo, "cta_1")
        XCTAssertNil(dto.seriesName)
        XCTAssertNil(dto.dealershipName)
        XCTAssertNil(dto.slotTime)
        XCTAssertNil(dto.remark)
        XCTAssertNil(dto.hasLicense)
        XCTAssertNil(dto.originNo)
        XCTAssertNil(dto.createdAt)
        XCTAssertTrue(dto.isValid)
    }

    func testAppointmentMissingNoIsInvalid() throws {
        let dto = try decode(CrmTestDriveAppointmentDTO.self, ["status": "PENDING_CONFIRM"])
        XCTAssertFalse(dto.isValid)
    }

    func testAppointmentStatusMappingAndUnknownFallback() {
        XCTAssertEqual(CrmTestDriveStatus(raw: "PENDING_CONFIRM"), .pendingConfirm)
        XCTAssertEqual(CrmTestDriveStatus(raw: "CONFIRMED"), .confirmed)
        XCTAssertEqual(CrmTestDriveStatus(raw: "COMPLETED"), .completed)
        XCTAssertEqual(CrmTestDriveStatus(raw: "NO_SHOW"), .noShow)
        XCTAssertEqual(CrmTestDriveStatus(raw: "CANCELLED"), .cancelled)
        XCTAssertEqual(CrmTestDriveStatus(raw: "confirmed"), .confirmed, "大小写不敏感归一")
        XCTAssertEqual(CrmTestDriveStatus(raw: "SOMETHING_NEW"), .unknown("SOMETHING_NEW"))
        XCTAssertEqual(CrmTestDriveStatus(raw: nil), .unknown(""))
        XCTAssertTrue(CrmTestDriveStatus(raw: "COMPLETED").isTerminal)
        XCTAssertTrue(CrmTestDriveStatus(raw: "NO_SHOW").isTerminal)
        XCTAssertTrue(CrmTestDriveStatus(raw: "CANCELLED").isTerminal)
        XCTAssertFalse(CrmTestDriveStatus(raw: "CONFIRMED").isTerminal)
        XCTAssertTrue(CrmTestDriveStatus(raw: "PENDING_CONFIRM").allowsSelfService)
        XCTAssertTrue(CrmTestDriveStatus(raw: "CONFIRMED").allowsSelfService)
        XCTAssertFalse(CrmTestDriveStatus(raw: "CANCELLED").allowsSelfService)
        XCTAssertFalse(CrmTestDriveStatus(raw: "WHATEVER").allowsSelfService)
    }

    // MARK: - 门店 / 车系

    func testDealershipDecodeTolerantAndValidity() throws {
        let dto = try decode(CrmDealershipDTO.self, [
            "code": 123,
            "name": " 体验中心 ",
            "address": "  北京市  "
        ])
        // 数字 code 不在 nonEmptyString 接受范围 → 空 → 无效（不猜测）
        XCTAssertEqual(dto.code, "")
        XCTAssertEqual(dto.name, "体验中心")
        XCTAssertEqual(dto.address, "北京市")
        XCTAssertFalse(dto.isValid)

        let valid = try decode(CrmDealershipDTO.self, crmDealershipJSON(code: "D_1", name: "体验中心", address: nil))
        XCTAssertTrue(valid.isValid)
        XCTAssertNil(valid.address)
    }

    func testSeriesDecodeTolerantAndValidity() throws {
        let dto = try decode(CrmVehicleSeriesDTO.self, crmSeriesJSON(code: "S_1", name: "XREHC"))
        XCTAssertEqual(dto.code, "S_1")
        XCTAssertEqual(dto.name, "XREHC")
        XCTAssertTrue(dto.isValid)

        let invalid = try decode(CrmVehicleSeriesDTO.self, ["code": "S_1"])
        XCTAssertFalse(invalid.isValid)
    }

    // MARK: - 时段

    func testSlotDecodesTolerantNumbersAndStrings() throws {
        let dto = try decode(CrmTestDriveSlotDTO.self, [
            "id": "123",
            "dealershipCode": "D_1",
            "testDriveDate": "2026-12-25",
            "slotCode": "S1",
            "startTime": "09:00",
            "endTime": "10:00:00",
            "quota": "3",
            "bookedCount": 1,
            "remainingCount": "2"
        ])
        XCTAssertEqual(dto.id, 123)
        XCTAssertEqual(dto.startTime, "09:00")
        XCTAssertEqual(dto.endTime, "10:00:00")
        XCTAssertEqual(dto.quota, 3)
        XCTAssertEqual(dto.bookedCount, 1)
        XCTAssertEqual(dto.remainingCount, 2)
        XCTAssertFalse(dto.isFull)
        XCTAssertTrue(dto.isValid)
    }

    func testSlotFullOnlyWhenExplicitlyZeroOrNegative() throws {
        let zero = try decode(CrmTestDriveSlotDTO.self, crmSlotJSON(remainingCount: 0))
        XCTAssertTrue(zero.isFull)
        let negative = try decode(CrmTestDriveSlotDTO.self, crmSlotJSON(remainingCount: -1))
        XCTAssertTrue(negative.isFull)
        let missing = try decode(CrmTestDriveSlotDTO.self, crmSlotJSON(remainingCount: nil))
        XCTAssertFalse(missing.isFull, "字段缺失不伪造约满")
        let invalid = try decode(CrmTestDriveSlotDTO.self, ["dealershipCode": "D_1"])
        XCTAssertFalse(invalid.isValid)
    }

    // MARK: - 分页

    func testPageDecodeClampsNegativeAndMissingItems() throws {
        let dto = try decode(CrmPageDTO<CrmTestDriveAppointmentDTO>.self, [
            "total": "3",
            "page": -1,
            "size": 0
        ])
        XCTAssertTrue(dto.items.isEmpty)
        XCTAssertEqual(dto.total, 3)
        XCTAssertEqual(dto.page, 0)
        XCTAssertEqual(dto.size, 0)

        let normal = try decode(CrmPageDTO<CrmTestDriveAppointmentDTO>.self,
                                crmPagePayload(items: [crmAppointmentJSON(appointmentNo: "cta_1")],
                                               total: 3, page: 0, size: 2))
        XCTAssertEqual(normal.items.map(\.appointmentNo), ["cta_1"])
        XCTAssertEqual(normal.total, 3)
        XCTAssertEqual(normal.size, 2)
    }

    // MARK: - 请求体

    func testCreateRequestParameters() {
        let request = CrmTestDriveCreateRequest(userName: "张三",
                                                phone: "13800000000",
                                                seriesCode: "S_1",
                                                dealershipCode: "D_1",
                                                testDriveDate: "2026-12-25",
                                                slotCode: "S1",
                                                remark: "   ",
                                                hasLicense: true)
        let params = request.parameters
        XCTAssertEqual(params["userName"] as? String, "张三")
        XCTAssertEqual(params["phone"] as? String, "13800000000")
        XCTAssertEqual(params["seriesCode"] as? String, "S_1")
        XCTAssertEqual(params["dealershipCode"] as? String, "D_1")
        XCTAssertEqual(params["testDriveDate"] as? String, "2026-12-25")
        XCTAssertEqual(params["slotCode"] as? String, "S1")
        XCTAssertEqual(params["hasLicense"] as? Bool, true)
        XCTAssertNil(params["remark"], "空备注不携带")
    }

    func testRescheduleRequestParametersOptionalOmission() {
        let request = CrmTestDriveRescheduleRequest(testDriveDate: "2026-12-26",
                                                    slotCode: "S2",
                                                    remark: nil,
                                                    dealershipCode: "  ",
                                                    seriesCode: nil)
        let params = request.parameters
        XCTAssertEqual(params["testDriveDate"] as? String, "2026-12-26")
        XCTAssertEqual(params["slotCode"] as? String, "S2")
        XCTAssertNil(params["remark"])
        XCTAssertNil(params["dealershipCode"])
        XCTAssertNil(params["seriesCode"])

        let full = CrmTestDriveRescheduleRequest(testDriveDate: "2026-12-26",
                                                 slotCode: "S2",
                                                 remark: "改期",
                                                 dealershipCode: "D_2",
                                                 seriesCode: "S_2")
        XCTAssertEqual(full.parameters["dealershipCode"] as? String, "D_2")
        XCTAssertEqual(full.parameters["seriesCode"] as? String, "S_2")
        XCTAssertEqual(full.parameters["remark"] as? String, "改期")
    }

    func testCancelRequestParameters() {
        XCTAssertTrue(CrmTestDriveCancelRequest(cancelReason: nil).parameters.isEmpty)
        XCTAssertTrue(CrmTestDriveCancelRequest(cancelReason: "   ").parameters.isEmpty)
        XCTAssertEqual(CrmTestDriveCancelRequest(cancelReason: "行程冲突").parameters["cancelReason"] as? String,
                       "行程冲突")
    }
}
