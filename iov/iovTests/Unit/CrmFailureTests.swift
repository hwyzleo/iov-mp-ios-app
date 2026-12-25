//
//  CrmFailureTests.swift
//  iovTests
//
//  Created by CR IOS-APP-DSN-CR-043 on 2026/12/24.
//

import XCTest
import Alamofire
@testable import iov

/// TC-043-8：CRM 错误分类（103xxx 集中映射、HTTP / 网关 / 网络 / 解码分层）。
final class CrmFailureTests: XCTestCase {

    func testErrorCodeMapping() {
        XCTAssertEqual(CrmFailure.from(statusCode: 200, code: "103000", message: "参数校验失败"),
                       .invalidArgument("参数校验失败"))
        XCTAssertEqual(CrmFailure.from(statusCode: 404, code: "103001", message: nil), .notFound)
        XCTAssertEqual(CrmFailure.from(statusCode: 200, code: "103002", message: nil), .forbidden)
        XCTAssertEqual(CrmFailure.from(statusCode: 200, code: "103003", message: nil), .unauthorized)
        XCTAssertEqual(CrmFailure.from(statusCode: 200, code: "103004", message: nil), .slotFull)
        XCTAssertEqual(CrmFailure.from(statusCode: 200, code: "103005", message: nil), .seriesNotFound)
        XCTAssertEqual(CrmFailure.from(statusCode: 200, code: "103006", message: nil), .dealershipNotFound)
        XCTAssertEqual(CrmFailure.from(statusCode: 200, code: "103007", message: nil), .vehicleUnavailable)
        XCTAssertEqual(CrmFailure.from(statusCode: 200, code: "103008", message: "已有预约单"),
                       .duplicateAppointment(existingNo: nil))
        XCTAssertEqual(CrmFailure.from(statusCode: 200, code: "103009", message: nil), .stateConflict)
        XCTAssertEqual(CrmFailure.from(statusCode: 200, code: "103010", message: nil), .tooLateToCancel)
        XCTAssertEqual(CrmFailure.from(statusCode: 200, code: "103011", message: nil), .terminalState)
        XCTAssertEqual(CrmFailure.from(statusCode: 200, code: "103012", message: nil), .slotNotFound)
        XCTAssertEqual(CrmFailure.from(statusCode: 200, code: "103013", message: nil), .temporarilyUnavailable)
    }

    func testDuplicateAppointmentNoExtraction() {
        XCTAssertEqual(CrmFailure.extractExistingAppointmentNo(from: "该时段已有预约，预约单号: cta_123"), "cta_123")
        XCTAssertEqual(CrmFailure.extractExistingAppointmentNo(from: "该时段已有预约，预约单号：cta-9_x"), "cta-9_x")
        XCTAssertNil(CrmFailure.extractExistingAppointmentNo(from: "该时段已有预约"))
        XCTAssertNil(CrmFailure.extractExistingAppointmentNo(from: nil))
    }

    func testHTTPStatusAndGatewayCodeMapping() {
        XCTAssertEqual(CrmFailure.from(statusCode: 401, code: "103003"), .unauthorized)
        XCTAssertEqual(CrmFailure.from(statusCode: 403, code: "103002"), .forbidden)
        XCTAssertEqual(CrmFailure.from(statusCode: 429, code: ""), .rateLimited)
        XCTAssertEqual(CrmFailure.from(statusCode: 503, code: ""), .temporarilyUnavailable)
        XCTAssertEqual(CrmFailure.from(statusCode: 200, code: "701304"), .unauthorized)
        XCTAssertEqual(CrmFailure.from(statusCode: 200, code: "701403"), .unauthorized)
        XCTAssertEqual(CrmFailure.from(statusCode: 200, code: "SGW-401001"), .unauthorized)
        XCTAssertEqual(CrmFailure.from(statusCode: 200, code: "SGW-403001"), .forbidden)
        XCTAssertEqual(CrmFailure.from(statusCode: 200, code: "SGW-404001"), .invalidResponse)
        XCTAssertEqual(CrmFailure.from(statusCode: 200, code: "701003"), .rateLimited)
    }

    func testEmptyCodeAndErrorLayers() {
        XCTAssertEqual(CrmFailure.from(statusCode: 200, code: "", message: nil), .invalidResponse)
        XCTAssertEqual(CrmFailure.from(statusCode: 200, code: "000000", message: nil), .invalidResponse)

        let decodeError = NSError(domain: "NetworkAPIError", code: 0)
        XCTAssertEqual(CrmFailure.from(error: decodeError), .invalidResponse)

        let networkError = NSError(domain: NSURLErrorDomain, code: NSURLErrorTimedOut)
        XCTAssertEqual(CrmFailure.from(error: networkError), .network)

        XCTAssertEqual(CrmFailure.from(error: AuthError.sessionExpired), .unauthorized)
    }

    func testMessageKeysAndFlags() {
        XCTAssertTrue(CrmFailure.unauthorized.requiresLogin)
        XCTAssertFalse(CrmFailure.slotFull.requiresLogin)
        XCTAssertTrue(CrmFailure.network.isRetryable)
        XCTAssertTrue(CrmFailure.temporarilyUnavailable.isRetryable)
        XCTAssertFalse(CrmFailure.tooLateToCancel.isRetryable)
        XCTAssertFalse(CrmFailure.terminalState.isRetryable)

        XCTAssertEqual(CrmFailure.duplicateAppointment(existingNo: "cta_1").messageKey,
                       "crm_error_duplicate_appointment_with_no")
        XCTAssertEqual(CrmFailure.duplicateAppointment(existingNo: nil).messageKey,
                       "crm_error_duplicate_appointment")
        XCTAssertTrue(CrmFailure.duplicateAppointment(existingNo: "cta_1").messageText.contains("cta_1"))
    }
}
