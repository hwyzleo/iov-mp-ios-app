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
    private var loginGate: TestDriveFakeLoginGate!

    override func setUp() {
        super.setUp()
        AuthEnvironment.shared.sessionRepository.clearSession()
        StubURLProtocol.reset()
        dependencies = makeStubbedDependencies()
        service = RealCrmService(api: dependencies.crmAPI)
        loginGate = TestDriveFakeLoginGate(isLoggedIn: true)
        AppRouter.shared.popToRoot()
    }

    override func tearDown() {
        AppRouter.shared.popToRoot()
        StubURLProtocol.reset()
        loginGate = nil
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
        let intent = TestDriveFormIntent(model: model, mode: .create, service: service, loginGate: loginGate)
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
        let intent = TestDriveFormIntent(model: model,
                                         mode: .reschedule(appointmentNo: "cta_old"),
                                         service: service,
                                         loginGate: loginGate)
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

    // MARK: - 登录门禁（CR-047 §55.3）

    func testInitialUnauthorizedThenReloginReloadsForm() {
        var shouldUnauthorized = true
        StubURLProtocol.handler = { request in
            if shouldUnauthorized {
                return .json(crmEnvelope(code: "103003", message: "未登录"), status: 401)
            }
            return self.appendQueryResponse(request)
        }
        let model = TestDriveFormModel(mode: .create)
        let intent = TestDriveFormIntent(model: model,
                                         mode: .create,
                                         service: service,
                                         loginGate: loginGate,
                                         sessionExpiryHandler: { self.loginGate.logout() })
        AppRouter.shared.push(.my(.testDriveAppointmentCreate))

        intent.viewOnAppear()
        XCTAssertTrue(waitUntil { AppRouter.shared.routeStack.last == .login }, "初始加载 401 应触发登录")
        XCTAssertEqual(model.contentState, .loading)

        shouldUnauthorized = false
        loginGate.completeLogin()
        XCTAssertTrue(waitUntil { model.contentState == .content }, "重登后应重新加载初始数据")
        XCTAssertEqual(model.dealerships.count, 1)
        XCTAssertEqual(model.series.count, 1)
    }

    func testSubmitUnauthorizedKeepsFilledFormThenRetrySucceeds() {
        var submitAttempts = 0
        StubURLProtocol.handler = { request in
            if request.url?.path == "/api/mobile/crm/v1/test-drive/appointments" && request.httpMethod == "POST" {
                submitAttempts += 1
                if submitAttempts == 1 {
                    return .json(crmEnvelope(code: "103003", message: "未登录"), status: 401)
                }
                return .json(crmEnvelope(data: crmAppointmentJSON(appointmentNo: "cta_new")))
            }
            return self.appendQueryResponse(request)
        }

        AppRouter.shared.push(.my(.testDriveAppointmentCreate))
        let model = TestDriveFormModel(mode: .create)
        let intent = TestDriveFormIntent(model: model,
                                         mode: .create,
                                         service: service,
                                         loginGate: loginGate,
                                         sessionExpiryHandler: { self.loginGate.logout() })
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
        intent.onRemarkChange("请提前联系")
        let dealershipRequestsBefore = StubURLProtocol.requests.filter {
            $0.url?.path == "/api/mobile/crm/v1/test-drive/meta/dealerships"
        }.count

        intent.onSubmit()
        XCTAssertTrue(waitUntil { submitAttempts == 1 && AppRouter.shared.routeStack.last == .login },
                      "提交 401 应触发登录")
        XCTAssertFalse(model.isSubmitting)
        XCTAssertEqual(model.bannerError, .unauthorized)
        XCTAssertEqual(model.userName, "张三")
        XCTAssertEqual(model.phone, "13800000000")
        XCTAssertEqual(model.selectedDealershipCode, "D_1")
        XCTAssertEqual(model.selectedSlotCode, "S1")

        loginGate.completeLogin()
        XCTAssertEqual(model.userName, "张三", "提交 401 重登不得清空表单")
        XCTAssertEqual(model.phone, "13800000000")
        XCTAssertEqual(model.contentState, .content)
        let dealershipRequestsAfterLogin = StubURLProtocol.requests.filter {
            $0.url?.path == "/api/mobile/crm/v1/test-drive/meta/dealerships"
        }.count
        XCTAssertEqual(dealershipRequestsAfterLogin, dealershipRequestsBefore, "重登不得调用 loadInitial")

        // 登录路由由 LoginIntent 在成功时弹出，回到表单后重试提交
        AppRouter.shared.pop()
        intent.onSubmit()
        XCTAssertTrue(waitUntil { AppRouter.shared.routeStack.last == .my(.testDriveAppointmentDetail(appointmentNo: "cta_new")) },
                      "重试提交成功后按既有成功流程跳详情")
        XCTAssertEqual(submitAttempts, 2)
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
