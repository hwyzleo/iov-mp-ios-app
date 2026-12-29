//
//  CrmTestSupport.swift
//  iovTests
//
//  Created by CR IOS-APP-DSN-CR-043 on 2026/12/24.
//

import Foundation
import XCTest
import Combine
@testable import iov

// MARK: - 响应包络

func crmEnvelope(data: Any? = nil, code: String = "000000", message: String? = nil) -> Data {
    var payload: [String: Any] = [
        "code": code,
        "message": message ?? (code == "000000" ? "ok" : "error"),
        "ts": 1_700_000_000_000,
        "timestamp": 1_700_000_000_000
    ]
    if let data = data {
        payload["data"] = data
    }
    return try! JSONSerialization.data(withJSONObject: payload)
}

// MARK: - 夹具

func crmDealershipJSON(code: Any = "D_1", name: Any = "体验中心", address: Any? = "北京市朝阳区") -> [String: Any] {
    var payload: [String: Any] = ["code": code, "name": name]
    if let address = address { payload["address"] = address }
    return payload
}

func crmSeriesJSON(code: Any = "S_1", name: Any = "XREHC") -> [String: Any] {
    return ["code": code, "name": name]
}

func crmSlotJSON(id: Any = 1,
                 dealershipCode: Any = "D_1",
                 testDriveDate: Any = "2026-12-25",
                 slotCode: Any = "S1",
                 startTime: Any = "09:00",
                 endTime: Any = "10:00",
                 quota: Any = 3,
                 bookedCount: Any = 1,
                 remainingCount: Any? = 2) -> [String: Any] {
    var payload: [String: Any] = [
        "id": id,
        "dealershipCode": dealershipCode,
        "testDriveDate": testDriveDate,
        "slotCode": slotCode,
        "startTime": startTime,
        "endTime": endTime,
        "quota": quota,
        "bookedCount": bookedCount
    ]
    if let remainingCount = remainingCount { payload["remainingCount"] = remainingCount }
    return payload
}

func crmAppointmentJSON(appointmentNo: Any = "cta_1",
                        userId: Any = "u1",
                        userName: Any = "张三",
                        phone: Any = "13800000000",
                        seriesCode: Any = "S_1",
                        seriesName: Any? = "XREHC",
                        dealershipCode: Any = "D_1",
                        dealershipName: Any? = "体验中心",
                        testDriveDate: Any = "2026-12-25",
                        slotCode: Any = "S1",
                        slotTime: Any? = "09:00-10:00",
                        status: Any = "PENDING_CONFIRM",
                        salesStaffId: Any? = nil,
                        remark: Any? = "请提前联系",
                        hasLicense: Any? = true,
                        originAppointmentNo: Any? = nil,
                        cancelReason: Any? = nil,
                        reminderSent: Any? = false,
                        createdAt: Any? = "2026-12-24T10:00:00Z",
                        updatedAt: Any? = "2026-12-24T10:00:00Z") -> [String: Any] {
    var payload: [String: Any] = [
        "appointmentNo": appointmentNo,
        "userId": userId,
        "userName": userName,
        "phone": phone,
        "seriesCode": seriesCode,
        "dealershipCode": dealershipCode,
        "testDriveDate": testDriveDate,
        "slotCode": slotCode,
        "status": status
    ]
    if let seriesName = seriesName { payload["seriesName"] = seriesName }
    if let dealershipName = dealershipName { payload["dealershipName"] = dealershipName }
    if let slotTime = slotTime { payload["slotTime"] = slotTime }
    if let salesStaffId = salesStaffId { payload["salesStaffId"] = salesStaffId }
    if let remark = remark { payload["remark"] = remark }
    if let hasLicense = hasLicense { payload["hasLicense"] = hasLicense }
    if let originAppointmentNo = originAppointmentNo { payload["originAppointmentNo"] = originAppointmentNo }
    if let cancelReason = cancelReason { payload["cancelReason"] = cancelReason }
    if let reminderSent = reminderSent { payload["reminderSent"] = reminderSent }
    if let createdAt = createdAt { payload["createdAt"] = createdAt }
    if let updatedAt = updatedAt { payload["updatedAt"] = updatedAt }
    return payload
}

func crmPagePayload(items: [[String: Any]],
                    total: Any = 0,
                    page: Any = 0,
                    size: Any = 10) -> [String: Any] {
    return ["items": items, "total": total, "page": page, "size": size]
}

func makeCrmAppointment(appointmentNo: String = "cta_1",
                        statusRaw: String = "PENDING_CONFIRM",
                        originAppointmentNo: String? = nil,
                        cancelReason: String? = nil,
                        seriesCode: String = "S_1",
                        seriesName: String? = "XREHC",
                        dealershipCode: String = "D_1",
                        dealershipName: String? = "体验中心",
                        testDriveDate: String? = "2026-12-25",
                        slotCode: String = "S1",
                        slotTime: String? = "09:00-10:00") -> CrmTestDriveAppointmentDTO {
    return CrmTestDriveAppointmentDTO(appointmentNo: appointmentNo,
                                      userId: "u1",
                                      userName: "张三",
                                      phone: "13800000000",
                                      seriesCode: seriesCode,
                                      seriesName: seriesName,
                                      dealershipCode: dealershipCode,
                                      dealershipName: dealershipName,
                                      testDriveDate: testDriveDate,
                                      slotCode: slotCode,
                                      slotTime: slotTime,
                                      statusRaw: statusRaw,
                                      remark: "请提前联系",
                                      hasLicense: true,
                                      originAppointmentNo: originAppointmentNo,
                                      cancelReason: cancelReason,
                                      createdAtText: "2026-12-24T10:00:00Z")
}

// MARK: - 请求体 / 查询工具

func crmRequestBody(_ request: URLRequest?) -> [String: Any]? {
    guard let request = request else { return nil }
    if let body = request.httpBody {
        return try? JSONSerialization.jsonObject(with: body) as? [String: Any]
    }
    guard let stream = request.httpBodyStream else { return nil }
    stream.open()
    defer { stream.close() }
    var data = Data()
    let bufferSize = 1024
    let buffer = UnsafeMutablePointer<UInt8>.allocate(capacity: bufferSize)
    defer { buffer.deallocate() }
    while stream.hasBytesAvailable {
        let read = stream.read(buffer, maxLength: bufferSize)
        if read <= 0 { break }
        data.append(buffer, count: read)
    }
    return try? JSONSerialization.jsonObject(with: data) as? [String: Any]
}

func crmQueryItems(_ url: URL?) -> [String: String] {
    guard let url = url,
          let components = URLComponents(url: url, resolvingAgainstBaseURL: false) else { return [:] }
    var result: [String: String] = [:]
    for item in components.queryItems ?? [] {
        result[item.name] = item.value ?? ""
    }
    return result
}

// MARK: - 服务替身（仅 Intent / Model 单测；生产链路无 mock 实现）

final class CrmStubService: CrmServiceProtocol {

    var dealershipsHandler: ((@escaping (Result<[CrmDealershipDTO], CrmFailure>) -> Void) -> Void)?
    var seriesHandler: ((@escaping (Result<[CrmVehicleSeriesDTO], CrmFailure>) -> Void) -> Void)?
    var slotsHandler: ((String, String, @escaping (Result<[CrmTestDriveSlotDTO], CrmFailure>) -> Void) -> Void)?
    var createHandler: ((CrmTestDriveCreateRequest, @escaping (Result<CrmTestDriveAppointmentDTO, CrmFailure>) -> Void) -> Void)?
    var listHandler: ((Int, Int, @escaping (Result<CrmPageDTO<CrmTestDriveAppointmentDTO>, CrmFailure>) -> Void) -> Void)?
    var detailHandler: ((String, @escaping (Result<CrmTestDriveAppointmentDTO, CrmFailure>) -> Void) -> Void)?
    var cancelHandler: ((String, String?, @escaping (Result<CrmTestDriveAppointmentDTO, CrmFailure>) -> Void) -> Void)?
    var rescheduleHandler: ((String, CrmTestDriveRescheduleRequest, @escaping (Result<CrmTestDriveAppointmentDTO, CrmFailure>) -> Void) -> Void)?

    var dealershipsResult: Result<[CrmDealershipDTO], CrmFailure> = .success([])
    var seriesResult: Result<[CrmVehicleSeriesDTO], CrmFailure> = .success([])
    var slotsResult: Result<[CrmTestDriveSlotDTO], CrmFailure> = .success([])
    var createResult: Result<CrmTestDriveAppointmentDTO, CrmFailure> = .failure(.invalidResponse)
    var listResult: Result<CrmPageDTO<CrmTestDriveAppointmentDTO>, CrmFailure> = .success(CrmPageDTO())
    var detailResult: Result<CrmTestDriveAppointmentDTO, CrmFailure> = .failure(.invalidResponse)
    var cancelResult: Result<CrmTestDriveAppointmentDTO, CrmFailure> = .failure(.invalidResponse)
    var rescheduleResult: Result<CrmTestDriveAppointmentDTO, CrmFailure> = .failure(.invalidResponse)

    private(set) var dealershipsCallCount = 0
    private(set) var seriesCallCount = 0
    private(set) var slotsCalls: [(dealershipCode: String, testDriveDate: String)] = []
    private(set) var createCalls: [CrmTestDriveCreateRequest] = []
    private(set) var listCalls: [(page: Int, size: Int)] = []
    private(set) var detailCalls: [String] = []
    private(set) var cancelCalls: [(appointmentNo: String, reason: String?)] = []
    private(set) var rescheduleCalls: [(appointmentNo: String, request: CrmTestDriveRescheduleRequest)] = []

    func loadDealerships(serviceType: String?,
                         provinceCode: String?,
                         cityCode: String?,
                         completion: @escaping (Result<[CrmDealershipDTO], CrmFailure>) -> Void) {
        dealershipsCallCount += 1
        if let handler = dealershipsHandler {
            handler(completion)
        } else {
            completion(dealershipsResult)
        }
    }

    func loadSeries(brandCode: String?,
                    completion: @escaping (Result<[CrmVehicleSeriesDTO], CrmFailure>) -> Void) {
        seriesCallCount += 1
        if let handler = seriesHandler {
            handler(completion)
        } else {
            completion(seriesResult)
        }
    }

    func loadSlots(dealershipCode: String,
                   testDriveDate: String,
                   completion: @escaping (Result<[CrmTestDriveSlotDTO], CrmFailure>) -> Void) {
        slotsCalls.append((dealershipCode, testDriveDate))
        if let handler = slotsHandler {
            handler(dealershipCode, testDriveDate, completion)
        } else {
            completion(slotsResult)
        }
    }

    func createAppointment(_ request: CrmTestDriveCreateRequest,
                           completion: @escaping (Result<CrmTestDriveAppointmentDTO, CrmFailure>) -> Void) {
        createCalls.append(request)
        if let handler = createHandler {
            handler(request, completion)
        } else {
            completion(createResult)
        }
    }

    func loadAppointments(page: Int,
                          size: Int,
                          completion: @escaping (Result<CrmPageDTO<CrmTestDriveAppointmentDTO>, CrmFailure>) -> Void) {
        listCalls.append((page, size))
        if let handler = listHandler {
            handler(page, size, completion)
        } else {
            completion(listResult)
        }
    }

    func loadAppointmentDetail(appointmentNo: String,
                               completion: @escaping (Result<CrmTestDriveAppointmentDTO, CrmFailure>) -> Void) {
        detailCalls.append(appointmentNo)
        if let handler = detailHandler {
            handler(appointmentNo, completion)
        } else {
            completion(detailResult)
        }
    }

    func cancelAppointment(appointmentNo: String,
                           cancelReason: String?,
                           completion: @escaping (Result<CrmTestDriveAppointmentDTO, CrmFailure>) -> Void) {
        cancelCalls.append((appointmentNo, cancelReason))
        if let handler = cancelHandler {
            handler(appointmentNo, cancelReason, completion)
        } else {
            completion(cancelResult)
        }
    }

    func rescheduleAppointment(appointmentNo: String,
                               request: CrmTestDriveRescheduleRequest,
                               completion: @escaping (Result<CrmTestDriveAppointmentDTO, CrmFailure>) -> Void) {
        rescheduleCalls.append((appointmentNo, request))
        if let handler = rescheduleHandler {
            handler(appointmentNo, request, completion)
        } else {
            completion(rescheduleResult)
        }
    }
}

// MARK: - 通用等待

/// 预约试驾登录门禁替身（可控登录态与登录完成事件）
final class TestDriveFakeLoginGate: LoginGateProviding {
    var isLoggedIn: Bool
    private let subject = CurrentValueSubject<Bool, Never>(false)

    init(isLoggedIn: Bool) {
        self.isLoggedIn = isLoggedIn
        subject.send(isLoggedIn)
    }

    var loginState: AnyPublisher<Bool, Never> {
        subject.eraseToAnyPublisher()
    }

    func completeLogin() {
        isLoggedIn = true
        subject.send(true)
    }

    func logout() {
        isLoggedIn = false
        subject.send(false)
    }
}

func waitCrmResult<T>(_ action: (@escaping (Result<T, CrmFailure>) -> Void) -> Void) -> Result<T, CrmFailure> {
    let exp = XCTestExpectation(description: "crm")
    var output: Result<T, CrmFailure>?
    let lock = NSLock()
    action { result in
        lock.lock()
        output = result
        lock.unlock()
        exp.fulfill()
    }
    XCTWaiter().wait(for: [exp], timeout: 3)
    return output ?? .failure(.invalidResponse)
}
