//
//  TestDriveFlowIntegrationTests.swift
//  iovTests
//
//  Created by CR IOS-APP-DSN-CR-043 on 2026/12/24.
//

import XCTest
import Alamofire
@testable import iov

/// TC-043-10：预约试驾端到端（真实 RealCrmService + 真实 Intent/Model + StubURLProtocol）。
final class TestDriveFlowIntegrationTests: XCTestCase {

    private var dependencies: AppDependencies!
    private var service: RealCrmService!

    override func setUp() {
        super.setUp()
        AuthEnvironment.shared.sessionRepository.clearSession()
        StubURLProtocol.reset()
        dependencies = makeStubbedDependencies()
        service = RealCrmService(api: dependencies.crmAPI)
        AppRouter.shared.popToRoot()
    }

    override func tearDown() {
        AppRouter.shared.popToRoot()
        StubURLProtocol.reset()
        service = nil
        dependencies = nil
        super.tearDown()
    }

    private func appendQueryResponse(_ request: URLRequest) -> StubURLProtocol.StubResponse {
        switch request.url?.path ?? "" {
        case "/api/mobile/crm/v1/test-drive/meta/dealerships":
            return .json(crmEnvelope(data: [crmDealershipJSON()]))
        case "/api/mobile/crm/v1/test-drive/meta/series":
            return .json(crmEnvelope(data: [crmSeriesJSON()]))
        case "/api/mobile/crm/v1/test-drive/meta/slots":
            return .json(crmEnvelope(data: [crmSlotJSON(slotCode: "S1", remainingCount: 2)]))
        default:
            return .json(crmEnvelope(data: nil, code: "103099", message: "unexpected"))
        }
    }

    func testCreateFlowThroughStubNetwork() {
        StubURLProtocol.handler = { request in
            if request.url?.path == "/api/mobile/crm/v1/test-drive/appointments" && request.httpMethod == "POST" {
                return .json(crmEnvelope(data: crmAppointmentJSON(appointmentNo: "cta_new")))
            }
            return self.appendQueryResponse(request)
        }

        let model = TestDriveFormModel(mode: .create)
        let intent = TestDriveFormIntent(model: model, mode: .create, service: service)
        intent.viewOnAppear()

        XCTAssertTrue(waitUntil { model.contentState == .content }, "门店/车系加载")
        intent.onSelectDealership("D_1")
        intent.onSelectSeries("S_1")
        intent.onSelectDate("2026-12-26")

        XCTAssertTrue(waitUntil { model.slots.count == 1 && model.slotState == .content }, "时段加载")
        intent.onSelectSlot("S1")
        intent.onUserNameChange("张三")
        intent.onPhoneChange("13800000000")
        intent.onSelectHasLicense(true)
        intent.onSubmit()

        XCTAssertTrue(waitUntil { !AppRouter.shared.routeStack.isEmpty }, "创建成功跳详情")
        XCTAssertEqual(AppRouter.shared.routeStack.last, .my(.testDriveAppointmentDetail(appointmentNo: "cta_new")))

        let paths = StubURLProtocol.requests.compactMap { $0.url?.path }
        XCTAssertTrue(paths.contains("/api/mobile/crm/v1/test-drive/meta/dealerships"))
        XCTAssertTrue(paths.contains("/api/mobile/crm/v1/test-drive/meta/series"))
        XCTAssertTrue(paths.contains("/api/mobile/crm/v1/test-drive/meta/slots"))
        XCTAssertTrue(paths.contains("/api/mobile/crm/v1/test-drive/appointments"))
    }

    func testListPaginationAndDetailCancelFlow() {
        StubURLProtocol.handler = { request in
            let path = request.url?.path ?? ""
            if path == "/api/mobile/crm/v1/test-drive/appointments" {
                let page = Int(crmQueryItems(request.url)["page"] ?? "0") ?? 0
                if page == 0 {
                    return .json(crmEnvelope(data: crmPagePayload(
                        items: [crmAppointmentJSON(appointmentNo: "cta_1"),
                                crmAppointmentJSON(appointmentNo: "cta_2")],
                        total: 3, page: 0, size: 2)))
                }
                return .json(crmEnvelope(data: crmPagePayload(
                    items: [crmAppointmentJSON(appointmentNo: "cta_3")],
                    total: 3, page: 1, size: 2)))
            }
            if path == "/api/mobile/crm/v1/test-drive/appointments/cta_1" {
                return .json(crmEnvelope(data: crmAppointmentJSON(appointmentNo: "cta_1", status: "CONFIRMED")))
            }
            if path == "/api/mobile/crm/v1/test-drive/appointments/cta_1/action/cancel" {
                return .json(crmEnvelope(data: crmAppointmentJSON(appointmentNo: "cta_1", status: "CANCELLED")))
            }
            return self.appendQueryResponse(request)
        }

        let listModel = TestDriveListModel()
        let listIntent = TestDriveListIntent(model: listModel, service: service)
        listIntent.viewOnAppear()
        XCTAssertTrue(waitUntil { listModel.items.count == 2 }, "首屏列表")
        XCTAssertTrue(listModel.hasMore)

        listIntent.onLoadMore()
        XCTAssertTrue(waitUntil { listModel.items.count == 3 }, "分页追加")
        XCTAssertEqual(listModel.items.map(\.appointmentNo), ["cta_1", "cta_2", "cta_3"])
        XCTAssertFalse(listModel.hasMore)

        let detailModel = TestDriveDetailModel()
        let detailIntent = TestDriveDetailIntent(model: detailModel, appointmentNo: "cta_1", service: service)
        detailIntent.viewOnAppear()
        XCTAssertTrue(waitUntil { detailModel.appointment != nil }, "详情加载")
        XCTAssertEqual(detailModel.appointment?.status, .confirmed)

        detailIntent.onConfirmCancel()
        XCTAssertTrue(waitUntil { detailModel.appointment?.status == .cancelled }, "取消成功刷新")
        XCTAssertTrue(StubURLProtocol.requests.contains { $0.url?.path.hasSuffix("/action/cancel") == true })
    }

    func testRescheduleFlowEndToEnd() {
        StubURLProtocol.handler = { request in
            let path = request.url?.path ?? ""
            switch path {
            case "/api/mobile/crm/v1/test-drive/appointments/cta_old":
                return .json(crmEnvelope(data: crmAppointmentJSON(appointmentNo: "cta_old",
                                                                  testDriveDate: "2026-12-25",
                                                                  status: "CONFIRMED")))
            case "/api/mobile/crm/v1/test-drive/appointments/cta_old/action/reschedule":
                return .json(crmEnvelope(data: crmAppointmentJSON(appointmentNo: "cta_new",
                                                                  status: "PENDING_CONFIRM",
                                                                  originAppointmentNo: "cta_old")))
            default:
                return self.appendQueryResponse(request)
            }
        }

        let model = TestDriveFormModel(mode: .reschedule(appointmentNo: "cta_old"))
        let intent = TestDriveFormIntent(model: model, mode: .reschedule(appointmentNo: "cta_old"), service: service)
        intent.viewOnAppear()

        XCTAssertTrue(waitUntil { model.contentState == .content && model.slotState == .content }, "改期预填与时段")
        XCTAssertEqual(model.selectedDealershipCode, "D_1")
        XCTAssertEqual(model.selectedSlotCode, "S1")

        intent.onSelectDate("2026-12-26")
        XCTAssertTrue(waitUntil { model.slotState == .content }, "改期时段刷新")
        intent.onSelectSlot("S1")
        intent.onSubmit()

        XCTAssertTrue(waitUntil { !AppRouter.shared.routeStack.isEmpty }, "改期成功跳新单详情")
        XCTAssertEqual(AppRouter.shared.routeStack.last, .my(.testDriveAppointmentDetail(appointmentNo: "cta_new")))
        XCTAssertTrue(StubURLProtocol.requests.contains { $0.url?.path.hasSuffix("/action/reschedule") == true })
    }

    // MARK: - 等待工具

    private func waitUntil(timeout: TimeInterval = 3, _ condition: @escaping () -> Bool) -> Bool {
        let deadline = Date().addingTimeInterval(timeout)
        while Date() < deadline {
            if condition() { return true }
            RunLoop.current.run(until: Date().addingTimeInterval(0.01))
        }
        return condition()
    }
}
