//
//  CrmPresenterTests.swift
//  iovTests
//
//  Created by CR IOS-APP-DSN-CR-043 on 2026/12/24.
//

import XCTest
@testable import iov

/// TC-043-3/4：状态映射、名称回显、时段剩余、分页溢出保护、改期两条关系、手机号校验。
final class CrmPresenterTests: XCTestCase {

    func testStatusTitleAndTone() {
        XCTAssertEqual(CrmPresenter.statusTitleKey(.pendingConfirm), "crm_status_pending_confirm")
        XCTAssertEqual(CrmPresenter.statusTitleKey(.confirmed), "crm_status_confirmed")
        XCTAssertEqual(CrmPresenter.statusTitleKey(.completed), "crm_status_completed")
        XCTAssertEqual(CrmPresenter.statusTitleKey(.noShow), "crm_status_no_show")
        XCTAssertEqual(CrmPresenter.statusTitleKey(.cancelled), "crm_status_cancelled")
        XCTAssertEqual(CrmPresenter.statusTitleKey(.unknown("X")), "crm_status_unknown")

        XCTAssertEqual(CrmPresenter.statusTone(.pendingConfirm), .warning)
        XCTAssertEqual(CrmPresenter.statusTone(.confirmed), .success)
        XCTAssertEqual(CrmPresenter.statusTone(.completed), .success)
        XCTAssertEqual(CrmPresenter.statusTone(.noShow), .danger)
        XCTAssertEqual(CrmPresenter.statusTone(.cancelled), .muted)
        XCTAssertEqual(CrmPresenter.statusTone(.unknown("X")), .muted)
    }

    func testDisplayNamesFallbackToCodes() {
        let withNames = makeCrmAppointment()
        XCTAssertEqual(CrmPresenter.seriesDisplayName(withNames), "XREHC")
        XCTAssertEqual(CrmPresenter.dealershipDisplayName(withNames), "体验中心")
        XCTAssertEqual(CrmPresenter.slotDisplayText(withNames), "09:00-10:00")

        let withoutNames = CrmTestDriveAppointmentDTO(appointmentNo: "cta_1",
                                                      seriesCode: "S_1",
                                                      dealershipCode: "D_1",
                                                      slotCode: "S1",
                                                      statusRaw: "PENDING_CONFIRM")
        XCTAssertEqual(CrmPresenter.seriesDisplayName(withoutNames), "S_1")
        XCTAssertEqual(CrmPresenter.dealershipDisplayName(withoutNames), "D_1")
        XCTAssertEqual(CrmPresenter.slotDisplayText(withoutNames), "S1")
    }

    func testSlotTitleAndRemaining() {
        let slot = CrmTestDriveSlotDTO(slotCode: "S1", startTime: "09:00", endTime: "10:00", remainingCount: 2)
        XCTAssertEqual(CrmPresenter.slotTitle(slot), "09:00-10:00")
        XCTAssertEqual(CrmPresenter.slotTitle(CrmTestDriveSlotDTO(slotCode: "S1", startTime: "09:00")), "09:00")
        XCTAssertEqual(CrmPresenter.slotTitle(CrmTestDriveSlotDTO(slotCode: "S1")), "S1")
        XCTAssertEqual(CrmPresenter.slotRemainingText(slot), "剩余 2")
        XCTAssertNil(CrmPresenter.slotRemainingText(CrmTestDriveSlotDTO(slotCode: "S1")))
    }

    func testHasMoreWithOverflowProtection() {
        XCTAssertTrue(CrmPresenter.hasMore(page: 0, size: 10, total: 11))
        XCTAssertFalse(CrmPresenter.hasMore(page: 1, size: 10, total: 10))
        XCTAssertFalse(CrmPresenter.hasMore(page: 0, size: 0, total: 10))
        XCTAssertFalse(CrmPresenter.hasMore(page: -1, size: 10, total: 10))
        XCTAssertFalse(CrmPresenter.hasMore(page: 0, size: 10, total: 0))
        XCTAssertFalse(CrmPresenter.hasMore(page: Int.max, size: 10, total: Int64.max))
        XCTAssertFalse(CrmPresenter.hasMore(page: 1, size: Int.max, total: Int64.max),
                       "乘法溢出不得崩溃")
    }

    func testRescheduleRelationshipFromLoadedItems() {
        let old = makeCrmAppointment(appointmentNo: "cta_1", statusRaw: "CANCELLED", cancelReason: "用户改期")
        let new = makeCrmAppointment(appointmentNo: "cta_2", statusRaw: "PENDING_CONFIRM", originAppointmentNo: "cta_1")
        let items = [new, old]

        XCTAssertEqual(CrmPresenter.rescheduledTargetNo(for: "cta_1", in: items), "cta_2")
        XCTAssertNil(CrmPresenter.rescheduledTargetNo(for: "cta_2", in: items))
        XCTAssertTrue(CrmPresenter.isRescheduledOld(old, in: items))
        XCTAssertFalse(CrmPresenter.isRescheduledOld(new, in: items))
        XCTAssertEqual(CrmPresenter.tapTargetNo(for: old, in: items), "cta_2", "旧单点击跳新单")
        XCTAssertEqual(CrmPresenter.tapTargetNo(for: new, in: items), "cta_2")
        XCTAssertEqual(new.originNo, "cta_1")
        XCTAssertNil(old.originNo)
    }

    func testRescheduledOldNotFabricatedWhenNewNotLoaded() {
        let old = makeCrmAppointment(appointmentNo: "cta_1", statusRaw: "CANCELLED", cancelReason: "用户改期")
        let items = [old]
        XCTAssertNil(CrmPresenter.rescheduledTargetNo(for: "cta_1", in: items))
        XCTAssertFalse(CrmPresenter.isRescheduledOld(old, in: items))
        XCTAssertEqual(CrmPresenter.tapTargetNo(for: old, in: items), "cta_1")
    }

    func testPhoneValidation() {
        XCTAssertTrue(CrmValidation.isValidPhone("13800000000"))
        XCTAssertTrue(CrmValidation.isValidPhone(" 19912345678 "))
        XCTAssertFalse(CrmValidation.isValidPhone("12800000000"), "第二位必须 3~9")
        XCTAssertFalse(CrmValidation.isValidPhone("1380000000"), "不足 11 位")
        XCTAssertFalse(CrmValidation.isValidPhone("138000000000"), "超过 11 位")
        XCTAssertFalse(CrmValidation.isValidPhone("1380000000a"))
        XCTAssertFalse(CrmValidation.isValidPhone("+8613800000000"))
        XCTAssertFalse(CrmValidation.isValidPhone(""))
    }

    func testISODateRoundTrip() {
        let date = Date(timeIntervalSince1970: 1_766_620_800)
        let text = CrmValidation.isoDateString(from: date, timeZone: TimeZone(identifier: "UTC")!)
        XCTAssertEqual(text, "2025-12-25")
        let parsed = CrmValidation.date(fromISODate: "2025-12-25", timeZone: TimeZone(identifier: "UTC")!)
        XCTAssertEqual(CrmValidation.isoDateString(from: parsed, timeZone: TimeZone(identifier: "UTC")!), "2025-12-25")
    }
}
