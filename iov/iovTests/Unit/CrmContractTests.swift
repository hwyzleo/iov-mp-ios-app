//
//  CrmContractTests.swift
//  iovTests
//
//  Created by CR IOS-APP-DSN-CR-043 on 2026/12/24.
//

import XCTest
import Alamofire
@testable import iov

/// TC-043-2：8 端点请求契约（路径 / 参数 / body）、分页钳制、本地拦截与错误面。
final class CrmContractTests: XCTestCase {

    private var service: RealCrmService!

    override func setUp() {
        super.setUp()
        AuthEnvironment.shared.sessionRepository.clearSession()
        StubURLProtocol.reset()
        service = RealCrmService(api: makeStubbedDependencies().crmAPI)
    }

    override func tearDown() {
        StubURLProtocol.reset()
        service = nil
        super.tearDown()
    }

    // MARK: - 常量与请求头

    func testBasePathAndPagingConstantsMatchServer() {
        XCTAssertEqual(CrmAPI.crmBasePath, "/api/mobile/crm/v1/test-drive")
        XCTAssertEqual(CrmAPI.crmDefaultPageSize, 10)
        XCTAssertEqual(CrmAPI.crmMaxPageSize, 50)
        XCTAssertEqual(CrmPaging.clampPage(-3), 0)
        XCTAssertEqual(CrmPaging.clampPageSize(0), 1)
        XCTAssertEqual(CrmPaging.clampPageSize(500), 50)
    }

    func testDealershipsRequestCarriesCommonHeadersAndOptionalQuery() {
        StubURLProtocol.handler = { _ in
            .json(crmEnvelope(data: [crmDealershipJSON()]))
        }

        let result = waitCrmResult { service.loadDealerships(serviceType: "S",
                                                             provinceCode: "110000",
                                                             cityCode: "110100",
                                                             completion: $0) }
        XCTAssertEqual(try? result.get().count, 1)

        let request = StubURLProtocol.requests.first
        XCTAssertEqual(request?.httpMethod, "GET")
        XCTAssertEqual(request?.url?.path, "/api/mobile/crm/v1/test-drive/meta/dealerships")
        XCTAssertEqual(request?.value(forHTTPHeaderField: "X-Client-Type"), "MOBILE")
        XCTAssertNil(request?.value(forHTTPHeaderField: "X-Account-Id"))
        let query = crmQueryItems(request?.url)
        XCTAssertEqual(query["serviceType"], "S")
        XCTAssertEqual(query["provinceCode"], "110000")
        XCTAssertEqual(query["cityCode"], "110100")
    }

    func testDealershipsOmitsEmptyOptionalQuery() {
        StubURLProtocol.handler = { _ in .json(crmEnvelope(data: [crmDealershipJSON()])) }
        _ = waitCrmResult { service.loadDealerships(serviceType: nil, provinceCode: nil, cityCode: nil, completion: $0) }
        XCTAssertTrue(crmQueryItems(StubURLProtocol.requests.first?.url).isEmpty)
    }

    func testSeriesRequestContract() {
        StubURLProtocol.handler = { _ in .json(crmEnvelope(data: [crmSeriesJSON()])) }
        let result = waitCrmResult { service.loadSeries(brandCode: "B_1", completion: $0) }
        XCTAssertEqual(try? result.get().first?.code, "S_1")

        let request = StubURLProtocol.requests.first
        XCTAssertEqual(request?.httpMethod, "GET")
        XCTAssertEqual(request?.url?.path, "/api/mobile/crm/v1/test-drive/meta/series")
        XCTAssertEqual(crmQueryItems(request?.url)["brandCode"], "B_1")
    }

    func testSlotsRequestContractAndLocalGuard() {
        StubURLProtocol.handler = { _ in .json(crmEnvelope(data: [crmSlotJSON()])) }
        let result = waitCrmResult { service.loadSlots(dealershipCode: " D_1 ", testDriveDate: " 2026-12-25 ", completion: $0) }
        XCTAssertEqual(try? result.get().first?.slotCode, "S1")

        let request = StubURLProtocol.requests.first
        XCTAssertEqual(request?.httpMethod, "GET")
        XCTAssertEqual(request?.url?.path, "/api/mobile/crm/v1/test-drive/meta/slots")
        let query = crmQueryItems(request?.url)
        XCTAssertEqual(query["dealershipCode"], "D_1")
        XCTAssertEqual(query["testDriveDate"], "2026-12-25")

        StubURLProtocol.reset()
        let blankDealership = waitCrmResult { service.loadSlots(dealershipCode: "  ", testDriveDate: "2026-12-25", completion: $0) }
        let blankDate = waitCrmResult { service.loadSlots(dealershipCode: "D_1", testDriveDate: " ", completion: $0) }
        XCTAssertEqual(blankDealership.failureValue, .invalidArgument(nil))
        XCTAssertEqual(blankDate.failureValue, .invalidArgument(nil))
        XCTAssertTrue(StubURLProtocol.requests.isEmpty, "空 dealershipCode/testDriveDate 本地拦截零请求")
    }

    func testCreateAppointmentContract() {
        StubURLProtocol.handler = { _ in .json(crmEnvelope(data: crmAppointmentJSON(appointmentNo: "cta_new"))) }
        let request = CrmTestDriveCreateRequest(userName: " 张三 ",
                                                phone: "13800000000",
                                                seriesCode: "S_1",
                                                dealershipCode: "D_1",
                                                testDriveDate: "2026-12-25",
                                                slotCode: "S1",
                                                remark: "请提前联系",
                                                hasLicense: true)
        let result = waitCrmResult { service.createAppointment(request, completion: $0) }
        XCTAssertEqual(try? result.get().appointmentNo, "cta_new")

        let urlRequest = StubURLProtocol.requests.first
        XCTAssertEqual(urlRequest?.httpMethod, "POST")
        XCTAssertEqual(urlRequest?.url?.path, "/api/mobile/crm/v1/test-drive/appointments")
        let body = crmRequestBody(urlRequest)
        XCTAssertEqual(body?["userName"] as? String, "张三", "入参需去首尾空白")
        XCTAssertEqual(body?["phone"] as? String, "13800000000")
        XCTAssertEqual(body?["seriesCode"] as? String, "S_1")
        XCTAssertEqual(body?["dealershipCode"] as? String, "D_1")
        XCTAssertEqual(body?["testDriveDate"] as? String, "2026-12-25")
        XCTAssertEqual(body?["slotCode"] as? String, "S1")
        XCTAssertEqual(body?["remark"] as? String, "请提前联系")
        XCTAssertEqual(body?["hasLicense"] as? Bool, true)
    }

    func testCreateLocalGuardSkipsRequest() {
        let request = CrmTestDriveCreateRequest(userName: "张三",
                                                phone: "13800000000",
                                                seriesCode: "S_1",
                                                dealershipCode: "D_1",
                                                testDriveDate: "2026-12-25",
                                                slotCode: " ",
                                                remark: nil,
                                                hasLicense: true)
        let result = waitCrmResult { service.createAppointment(request, completion: $0) }
        XCTAssertEqual(result.failureValue, .invalidArgument(nil))
        XCTAssertTrue(StubURLProtocol.requests.isEmpty)
    }

    func testListAppointmentContractAndPagingClamp() {
        StubURLProtocol.handler = { _ in
            .json(crmEnvelope(data: crmPagePayload(items: [crmAppointmentJSON(appointmentNo: "cta_1")],
                                                     total: 3, page: 1, size: 10)))
        }
        let result = waitCrmResult { service.loadAppointments(page: -3, size: 500, completion: $0) }
        XCTAssertEqual(try? result.get().items.map(\.appointmentNo), ["cta_1"])

        let request = StubURLProtocol.requests.first
        XCTAssertEqual(request?.httpMethod, "GET")
        XCTAssertEqual(request?.url?.path, "/api/mobile/crm/v1/test-drive/appointments")
        let query = crmQueryItems(request?.url)
        XCTAssertEqual(query["page"], "0")
        XCTAssertEqual(query["size"], "50")

        StubURLProtocol.reset()
        StubURLProtocol.handler = { _ in
            .json(crmEnvelope(data: crmPagePayload(items: [], total: 0, page: 0, size: 10)))
        }
        _ = waitCrmResult { service.loadAppointments(page: 0, size: 0, completion: $0) }
        XCTAssertEqual(crmQueryItems(StubURLProtocol.requests.first?.url)["size"], "1")
    }

    func testListFiltersInvalidAppointmentNo() {
        StubURLProtocol.handler = { _ in
            .json(crmEnvelope(data: crmPagePayload(items: [
                crmAppointmentJSON(appointmentNo: "cta_1"),
                crmAppointmentJSON(appointmentNo: " "),
                crmAppointmentJSON(appointmentNo: "cta_2")
            ], total: 3, page: 0, size: 10)))
        }
        let result = waitCrmResult { service.loadAppointments(page: 0, size: 10, completion: $0) }
        XCTAssertEqual(try? result.get().items.map(\.appointmentNo), ["cta_1", "cta_2"])
    }

    func testDetailContractEncodesPathSegmentAndLocalGuard() {
        StubURLProtocol.handler = { _ in .json(crmEnvelope(data: crmAppointmentJSON(appointmentNo: "cta/1 2"))) }
        let result = waitCrmResult { service.loadAppointmentDetail(appointmentNo: " cta/1 2 ", completion: $0) }
        XCTAssertEqual(try? result.get().appointmentNo, "cta/1 2")

        let request = StubURLProtocol.requests.first
        XCTAssertEqual(request?.httpMethod, "GET")
        let absolute = request?.url?.absoluteString ?? ""
        XCTAssertTrue(absolute.contains("/api/mobile/crm/v1/test-drive/appointments/cta%2F1%202"),
                      "预约单号必须严格百分号编码：\(absolute)")

        StubURLProtocol.reset()
        let blank = waitCrmResult { service.loadAppointmentDetail(appointmentNo: "  ", completion: $0) }
        XCTAssertEqual(blank.failureValue, .invalidArgument(nil))
        XCTAssertTrue(StubURLProtocol.requests.isEmpty)
    }

    func testCancelContract() {
        StubURLProtocol.handler = { _ in
            .json(crmEnvelope(data: crmAppointmentJSON(appointmentNo: "cta_1", status: "CANCELLED")))
        }
        let result = waitCrmResult { service.cancelAppointment(appointmentNo: " ct_1 ", cancelReason: "行程冲突", completion: $0) }
        XCTAssertEqual(try? result.get().status, .cancelled)

        let request = StubURLProtocol.requests.first
        XCTAssertEqual(request?.httpMethod, "POST")
        XCTAssertEqual(request?.url?.path, "/api/mobile/crm/v1/test-drive/appointments/ct_1/action/cancel")
        XCTAssertEqual(crmRequestBody(request)?["cancelReason"] as? String, "行程冲突")

        StubURLProtocol.reset()
        StubURLProtocol.handler = { _ in
            .json(crmEnvelope(data: crmAppointmentJSON(appointmentNo: "ct_1", status: "CANCELLED")))
        }
        _ = waitCrmResult { service.cancelAppointment(appointmentNo: "ct_1", cancelReason: nil, completion: $0) }
        let body = crmRequestBody(StubURLProtocol.requests.first)
        XCTAssertNil(body?["cancelReason"], "无取消原因不携带字段")

        StubURLProtocol.reset()
        let blank = waitCrmResult { service.cancelAppointment(appointmentNo: " ", cancelReason: nil, completion: $0) }
        XCTAssertEqual(blank.failureValue, .invalidArgument(nil))
        XCTAssertTrue(StubURLProtocol.requests.isEmpty)
    }

    func testRescheduleContractAndLocalGuard() {
        StubURLProtocol.handler = { _ in
            .json(crmEnvelope(data: crmAppointmentJSON(appointmentNo: "cta_2",
                                                        status: "PENDING_CONFIRM",
                                                        originAppointmentNo: "cta_1")))
        }
        let request = CrmTestDriveRescheduleRequest(testDriveDate: "2026-12-26",
                                                    slotCode: "S2",
                                                    remark: "需要改期",
                                                    dealershipCode: "D_2",
                                                    seriesCode: "S_2")
        let result = waitCrmResult { service.rescheduleAppointment(appointmentNo: "cta_1", request: request, completion: $0) }
        XCTAssertEqual(try? result.get().originNo, "cta_1")

        let urlRequest = StubURLProtocol.requests.first
        XCTAssertEqual(urlRequest?.httpMethod, "POST")
        XCTAssertEqual(urlRequest?.url?.path, "/api/mobile/crm/v1/test-drive/appointments/cta_1/action/reschedule")
        let body = crmRequestBody(urlRequest)
        XCTAssertEqual(body?["testDriveDate"] as? String, "2026-12-26")
        XCTAssertEqual(body?["slotCode"] as? String, "S2")
        XCTAssertEqual(body?["remark"] as? String, "需要改期")
        XCTAssertEqual(body?["dealershipCode"] as? String, "D_2")
        XCTAssertEqual(body?["seriesCode"] as? String, "S_2")

        StubURLProtocol.reset()
        let invalid = CrmTestDriveRescheduleRequest(testDriveDate: "2026-12-26", slotCode: "  ")
        let blank = waitCrmResult { service.rescheduleAppointment(appointmentNo: "cta_1", request: invalid, completion: $0) }
        XCTAssertEqual(blank.failureValue, .invalidArgument(nil))
        XCTAssertTrue(StubURLProtocol.requests.isEmpty)

        let noNo = waitCrmResult { service.rescheduleAppointment(appointmentNo: " ", request: request, completion: $0) }
        XCTAssertEqual(noNo.failureValue, .invalidArgument(nil))
        XCTAssertTrue(StubURLProtocol.requests.isEmpty)
    }

    // MARK: - 错误面

    func testUnauthorizedMapsToUnauthorized() {
        StubURLProtocol.handler = { _ in
            .json(crmEnvelope(data: nil, code: "103003"), status: 401)
        }
        let result = waitCrmResult { service.loadAppointments(page: 0, size: 10, completion: $0) }
        XCTAssertEqual(result.failureValue, .unauthorized)
        XCTAssertTrue(result.failureValue?.requiresLogin ?? false)
    }

    func testSlotFullAndDuplicateMapping() {
        StubURLProtocol.handler = { _ in
            .json(crmEnvelope(data: nil, code: "103004", message: "时段已约满"), status: 200)
        }
        let full = waitCrmResult { service.loadAppointments(page: 0, size: 10, completion: $0) }
        XCTAssertEqual(full.failureValue, .slotFull)

        StubURLProtocol.reset()
        StubURLProtocol.handler = { _ in
            .json(crmEnvelope(data: nil, code: "103008", message: "该时段已有预约，预约单号: cta_9"), status: 200)
        }
        let duplicate = waitCrmResult { service.loadAppointments(page: 0, size: 10, completion: $0) }
        XCTAssertEqual(duplicate.failureValue, .duplicateAppointment(existingNo: "cta_9"))
        XCTAssertEqual(duplicate.failureValue?.duplicateAppointmentNo, "cta_9")
    }

    func testSuccessCodeWithoutDataIsInvalidResponse() {
        StubURLProtocol.handler = { _ in .json(crmEnvelope(data: nil)) }
        let result = waitCrmResult { service.loadAppointmentDetail(appointmentNo: "cta_1", completion: $0) }
        XCTAssertEqual(result.failureValue, .invalidResponse)
    }

    func testDetailMissingAppointmentNoInDataIsInvalidResponse() {
        StubURLProtocol.handler = { _ in .json(crmEnvelope(data: ["status": "CONFIRMED"])) }
        let result = waitCrmResult { service.loadAppointmentDetail(appointmentNo: "cta_1", completion: $0) }
        XCTAssertEqual(result.failureValue, .invalidResponse)
    }

    func testUnregisteredCodeFallsBackToOther() {
        StubURLProtocol.handler = { _ in
            .json(crmEnvelope(data: nil, code: "103099", message: "未知错误"), status: 200)
        }
        let result = waitCrmResult { service.loadAppointments(page: 0, size: 10, completion: $0) }
        XCTAssertEqual(result.failureValue, .other(code: "103099", message: "未知错误"))
    }
}
