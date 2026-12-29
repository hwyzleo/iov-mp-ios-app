//
//  TestDriveModelIntentTests.swift
//  iovTests
//
//  Created by CR IOS-APP-DSN-CR-043 on 2026/12/24.
//

import XCTest
@testable import iov

/// TC-043-5/6/7：预约试驾 MVI（列表分页 / 表单级联与校验 / 详情取消与改期）。
final class TestDriveModelIntentTests: XCTestCase {

    override func setUp() {
        super.setUp()
        AppRouter.shared.popToRoot()
    }

    override func tearDown() {
        AppRouter.shared.popToRoot()
        super.tearDown()
    }

    // MARK: - 列表

    func testListLoadsFirstPageAndLoadsMoreWithDedupe() {
        let model = TestDriveListModel()
        let service = CrmStubService()
        service.listHandler = { page, _, completion in
            if page == 0 {
                completion(.success(CrmPageDTO(items: [makeCrmAppointment(appointmentNo: "cta_1"),
                                                       makeCrmAppointment(appointmentNo: "cta_2")],
                                                total: 3, page: 0, size: 2)))
            } else if page == 1 {
                completion(.success(CrmPageDTO(items: [makeCrmAppointment(appointmentNo: "cta_2"),
                                                       makeCrmAppointment(appointmentNo: "cta_3")],
                                               total: 3, page: 1, size: 2)))
            } else {
                completion(.success(CrmPageDTO(items: [], total: 3, page: 2, size: 2)))
            }
        }
        let intent = TestDriveListIntent(model: model, service: service)

        intent.viewOnAppear()
        XCTAssertEqual(model.contentState, .content)
        XCTAssertEqual(model.items.map(\.appointmentNo), ["cta_1", "cta_2"])
        XCTAssertTrue(model.hasMore)
        XCTAssertEqual(service.listCalls.first?.page, 0)

        intent.onLoadMore()
        XCTAssertEqual(model.items.map(\.appointmentNo), ["cta_1", "cta_2", "cta_3"], "按 appointmentNo 去重")
        XCTAssertFalse(model.hasMore)
        XCTAssertEqual(service.listCalls.map(\.page), [0, 1])

        intent.onLoadMore()
        XCTAssertEqual(service.listCalls.count, 2, "hasMore=false 不得再请求")
    }

    func testListEmptyState() {
        let model = TestDriveListModel()
        let service = CrmStubService()
        service.listResult = .success(CrmPageDTO(items: [], total: 0, page: 0, size: 10))
        let intent = TestDriveListIntent(model: model, service: service)

        intent.viewOnAppear()
        XCTAssertEqual(model.contentState, .content)
        XCTAssertTrue(model.items.isEmpty)
        XCTAssertFalse(model.hasMore)
    }

    func testListFirstPageErrorAndRetry() {
        let model = TestDriveListModel()
        let service = CrmStubService()
        service.listResult = .failure(.network)
        let intent = TestDriveListIntent(model: model, service: service)

        intent.viewOnAppear()
        XCTAssertEqual(model.contentState, .error(.network))

        service.listResult = .success(CrmPageDTO(items: [makeCrmAppointment()], total: 1, page: 0, size: 10))
        intent.onRetry()
        XCTAssertEqual(model.contentState, .content)
        XCTAssertEqual(model.items.count, 1)
    }

    func testListUnauthorizedTriggersSessionExpiry() {
        let model = TestDriveListModel()
        let service = CrmStubService()
        service.listResult = .failure(.unauthorized)
        var expiryCount = 0
        let intent = TestDriveListIntent(model: model, service: service, sessionExpiryHandler: { expiryCount += 1 })

        intent.viewOnAppear()
        XCTAssertEqual(expiryCount, 1)
        XCTAssertEqual(model.contentState, .error(.unauthorized))
    }

    func testListTapOldRescheduledOpensNewAppointment() {
        let model = TestDriveListModel()
        let service = CrmStubService()
        let old = makeCrmAppointment(appointmentNo: "cta_old", statusRaw: "CANCELLED", cancelReason: "用户改期")
        let new = makeCrmAppointment(appointmentNo: "cta_new", statusRaw: "PENDING_CONFIRM", originAppointmentNo: "cta_old")
        service.listResult = .success(CrmPageDTO(items: [new, old], total: 2, page: 0, size: 10))
        let intent = TestDriveListIntent(model: model, service: service)

        intent.viewOnAppear()
        intent.onTapAppointment("cta_old")
        XCTAssertEqual(AppRouter.shared.routeStack.last, .my(.testDriveAppointmentDetail(appointmentNo: "cta_new")))

        intent.onTapAppointment("cta_new")
        XCTAssertEqual(AppRouter.shared.routeStack.last, .my(.testDriveAppointmentDetail(appointmentNo: "cta_new")))
        XCTAssertEqual(AppRouter.shared.routeStack.count, 2)
    }

    func testListTapCreateRoutesToForm() {
        let model = TestDriveListModel()
        let service = CrmStubService()
        let intent = TestDriveListIntent(model: model, service: service)
        intent.onTapCreate()
        XCTAssertEqual(AppRouter.shared.routeStack.last, .my(.testDriveAppointmentCreate))
    }

    func testListDiscardsLateLoadMoreResponseAfterRefresh() {
        let model = TestDriveListModel()
        let service = CrmStubService()
        var pendingLoadMore: ((Result<CrmPageDTO<CrmTestDriveAppointmentDTO>, CrmFailure>) -> Void)?
        service.listHandler = { page, _, completion in
            if page == 0 {
                completion(.success(CrmPageDTO(items: [makeCrmAppointment(appointmentNo: "cta_1")],
                                               total: 5, page: 0, size: 1)))
            } else if page == 1 {
                pendingLoadMore = completion
            }
        }
        let intent = TestDriveListIntent(model: model, service: service)
        intent.viewOnAppear()
        XCTAssertTrue(model.hasMore)

        intent.onLoadMore()
        XCTAssertTrue(model.isLoadingMore)

        // 刷新后新首屏先返回
        intent.onRefresh()
        XCTAssertEqual(model.items.map(\.appointmentNo), ["cta_1"])

        // 迟到的旧分页响应必须被丢弃
        pendingLoadMore?(.success(CrmPageDTO(items: [makeCrmAppointment(appointmentNo: "cta_old_page")],
                                             total: 5, page: 1, size: 1)))
        XCTAssertEqual(model.items.map(\.appointmentNo), ["cta_1"])
    }

    // MARK: - 表单（创建）

    private func makeCreateIntent(service: CrmStubService,
                                  model: TestDriveFormModel = TestDriveFormModel(mode: .create),
                                  gate: TestDriveFakeLoginGate = TestDriveFakeLoginGate(isLoggedIn: true),
                                  expiry: @escaping () -> Void = {}) -> (TestDriveFormModel, TestDriveFormIntent) {
        service.dealershipsResult = .success([CrmDealershipDTO(code: "D_1", name: "体验中心")])
        service.seriesResult = .success([CrmVehicleSeriesDTO(code: "S_1", name: "XREHC")])
        let intent = TestDriveFormIntent(model: model,
                                         mode: .create,
                                         service: service,
                                         loginGate: gate,
                                         sessionExpiryHandler: expiry)
        intent.viewOnAppear()
        return (model, intent)
    }

    func testCreateCascadeLoadsSlotsAndSubmits() {
        let service = CrmStubService()
        service.slotsResult = .success([CrmTestDriveSlotDTO(slotCode: "S1",
                                                            startTime: "09:00",
                                                            endTime: "10:00",
                                                            remainingCount: 2)])
        service.createResult = .success(makeCrmAppointment(appointmentNo: "cta_new"))
        let (model, intent) = makeCreateIntent(service: service)
        XCTAssertEqual(model.contentState, .content)
        XCTAssertEqual(model.selectedDateText, CrmValidation.isoDateString(from: Date()))
        XCTAssertEqual(service.slotsCalls.count, 0, "未选门店不拉时段")

        intent.onSelectDealership("D_1")
        XCTAssertEqual(service.slotsCalls.count, 1)
        XCTAssertEqual(service.slotsCalls.last?.dealershipCode, "D_1")
        XCTAssertEqual(model.slots.count, 1)

        intent.onSelectSeries("S_1")
        let targetDate = CrmValidation.isoDateString(from: Date().addingTimeInterval(2 * 86_400))
        XCTAssertNotEqual(targetDate, model.selectedDateText)
        intent.onSelectDate(targetDate)
        XCTAssertEqual(service.slotsCalls.count, 2)
        XCTAssertEqual(service.slotsCalls.last?.testDriveDate, targetDate)
        intent.onSelectSlot("S1")
        intent.onUserNameChange(" 张三 ")
        intent.onPhoneChange("13800000000")
        intent.onSelectHasLicense(true)
        intent.onRemarkChange("请提前联系")
        intent.onSubmit()

        XCTAssertEqual(service.createCalls.count, 1)
        let sent = service.createCalls[0]
        XCTAssertEqual(sent.userName, "张三")
        XCTAssertEqual(sent.phone, "13800000000")
        XCTAssertEqual(sent.seriesCode, "S_1")
        XCTAssertEqual(sent.dealershipCode, "D_1")
        XCTAssertEqual(sent.testDriveDate, targetDate)
        XCTAssertEqual(sent.slotCode, "S1")
        XCTAssertEqual(sent.remark, "请提前联系")
        XCTAssertEqual(sent.hasLicense, true)
        XCTAssertFalse(model.isSubmitting)
        XCTAssertEqual(AppRouter.shared.routeStack.last, .my(.testDriveAppointmentDetail(appointmentNo: "cta_new")))
    }

    func testCreateValidationBlocksInvalidSubmitWithZeroRequest() {
        let service = CrmStubService()
        let (model, intent) = makeCreateIntent(service: service)

        intent.onSubmit()
        XCTAssertEqual(model.validationError?.field, .userName)
        XCTAssertEqual(model.validationError?.messageKey, "crm_form_error_user_name")

        intent.onUserNameChange("张三")
        intent.onPhoneChange("12345")
        intent.onSubmit()
        XCTAssertEqual(model.validationError?.field, .phone)

        intent.onPhoneChange("13800000000")
        intent.onSubmit()
        XCTAssertEqual(model.validationError?.field, .series)

        intent.onSelectSeries("S_1")
        intent.onSubmit()
        XCTAssertEqual(model.validationError?.field, .dealership)

        intent.onSelectDealership("D_1")
        intent.onSubmit()
        XCTAssertEqual(model.validationError?.field, .slot)

        service.slotsResult = .success([CrmTestDriveSlotDTO(slotCode: "S1", remainingCount: 1)])
        intent.onSelectDealership("D_1") // same value ignored; force reload via retry
        intent.onRetrySlots()
        intent.onSelectSlot("S1")
        intent.onSubmit()
        XCTAssertEqual(model.validationError?.field, .hasLicense)

        intent.onSelectHasLicense(false)
        service.createResult = .success(makeCrmAppointment(appointmentNo: "cta_new"))
        intent.onSubmit()
        XCTAssertEqual(service.createCalls.count, 1)
        XCTAssertEqual(service.createCalls[0].hasLicense, false)
    }

    func testFullSlotCannotBeSelectedAndBlocksSubmit() {
        let service = CrmStubService()
        service.slotsResult = .success([CrmTestDriveSlotDTO(slotCode: "S1", remainingCount: 0)])
        let (model, intent) = makeCreateIntent(service: service)
        intent.onSelectDealership("D_1")
        intent.onSelectSlot("S1")
        XCTAssertNil(model.selectedSlotCode, "约满时段不可选")

        intent.onSelectSeries("S_1")
        intent.onUserNameChange("张三")
        intent.onPhoneChange("13800000000")
        intent.onSelectHasLicense(true)
        intent.onSubmit()
        XCTAssertEqual(model.validationError?.field, .slot)
        XCTAssertTrue(service.createCalls.isEmpty)
    }

    func testSubmitPreventsDuplicateWhileInFlight() {
        let service = CrmStubService()
        var pendingCreate: ((Result<CrmTestDriveAppointmentDTO, CrmFailure>) -> Void)?
        service.createHandler = { _, completion in pendingCreate = completion }
        let (model, intent) = makeCreateIntent(service: service)
        service.slotsResult = .success([CrmTestDriveSlotDTO(slotCode: "S1", remainingCount: 1)])
        intent.onSelectDealership("D_1")
        intent.onSelectSeries("S_1")
        intent.onSelectSlot("S1")
        intent.onUserNameChange("张三")
        intent.onPhoneChange("13800000000")
        intent.onSelectHasLicense(true)

        intent.onSubmit()
        XCTAssertTrue(model.isSubmitting)
        intent.onSubmit()
        XCTAssertEqual(service.createCalls.count, 1, "提交中重复点击不得重复请求")

        pendingCreate?(.success(makeCrmAppointment(appointmentNo: "cta_new")))
        XCTAssertFalse(model.isSubmitting)
        XCTAssertEqual(AppRouter.shared.routeStack.last, .my(.testDriveAppointmentDetail(appointmentNo: "cta_new")))
    }

    func testSlotFullFailureRefreshesSlotsAndShowsBanner() {
        let service = CrmStubService()
        service.slotsResult = .success([CrmTestDriveSlotDTO(slotCode: "S1", remainingCount: 2)])
        service.createResult = .failure(.slotFull)
        let (model, intent) = makeCreateIntent(service: service)
        intent.onSelectDealership("D_1")
        intent.onSelectSeries("S_1")
        intent.onSelectSlot("S1")
        intent.onUserNameChange("张三")
        intent.onPhoneChange("13800000000")
        intent.onSelectHasLicense(true)
        let slotCallsBefore = service.slotsCalls.count

        intent.onSubmit()
        XCTAssertEqual(model.bannerError, .slotFull)
        XCTAssertNil(model.selectedSlotCode)
        XCTAssertEqual(service.slotsCalls.count, slotCallsBefore + 1, "103004 需刷新时段")
    }

    func testDuplicateFailureShowsExistingAppointmentNo() {
        let service = CrmStubService()
        service.slotsResult = .success([CrmTestDriveSlotDTO(slotCode: "S1", remainingCount: 2)])
        service.createResult = .failure(.duplicateAppointment(existingNo: "cta_9"))
        let (model, intent) = makeCreateIntent(service: service)
        intent.onSelectDealership("D_1")
        intent.onSelectSeries("S_1")
        intent.onSelectSlot("S1")
        intent.onUserNameChange("张三")
        intent.onPhoneChange("13800000000")
        intent.onSelectHasLicense(true)
        intent.onSubmit()
        XCTAssertEqual(model.bannerError, .duplicateAppointment(existingNo: "cta_9"))
        XCTAssertTrue(model.bannerError?.messageText.contains("cta_9") ?? false)
    }

    func testMetaFailureShowsRetryableErrorAndRetryReloads() {
        let service = CrmStubService()
        service.dealershipsResult = .failure(.temporarilyUnavailable)
        service.seriesResult = .success([CrmVehicleSeriesDTO(code: "S_1", name: "XREHC")])
        let model = TestDriveFormModel(mode: .create)
        let intent = TestDriveFormIntent(model: model,
                                         mode: .create,
                                         service: service,
                                         loginGate: TestDriveFakeLoginGate(isLoggedIn: true))

        intent.viewOnAppear()
        XCTAssertEqual(model.contentState, .error(.temporarilyUnavailable))

        service.dealershipsResult = .success([CrmDealershipDTO(code: "D_1", name: "体验中心")])
        intent.onRetry()
        XCTAssertEqual(model.contentState, .content)
        XCTAssertEqual(model.dealerships.count, 1)
        XCTAssertEqual(service.dealershipsCallCount, 2)
    }

    // MARK: - 表单（改期）

    func testReschedulePrefillsOriginalAndSubmits() {
        let service = CrmStubService()
        service.detailResult = .success(makeCrmAppointment(appointmentNo: "cta_old",
                                                           statusRaw: "CONFIRMED",
                                                           testDriveDate: "2026-12-25",
                                                           slotCode: "S1"))
        service.slotsResult = .success([CrmTestDriveSlotDTO(slotCode: "S2", startTime: "10:00", endTime: "11:00", remainingCount: 1)])
        service.rescheduleResult = .success(makeCrmAppointment(appointmentNo: "cta_new",
                                                               statusRaw: "PENDING_CONFIRM",
                                                               originAppointmentNo: "cta_old"))
        service.dealershipsResult = .success([CrmDealershipDTO(code: "D_1", name: "体验中心")])
        service.seriesResult = .success([CrmVehicleSeriesDTO(code: "S_1", name: "XREHC")])
        let model = TestDriveFormModel(mode: .reschedule(appointmentNo: "cta_old"))
        let intent = TestDriveFormIntent(model: model,
                                         mode: .reschedule(appointmentNo: "cta_old"),
                                         service: service,
                                         loginGate: TestDriveFakeLoginGate(isLoggedIn: true))

        intent.viewOnAppear()
        XCTAssertEqual(model.contentState, .content)
        XCTAssertEqual(model.originalAppointment?.appointmentNo, "cta_old")
        XCTAssertEqual(model.userName, "张三")
        XCTAssertEqual(model.phone, "13800000000")
        XCTAssertEqual(model.selectedDealershipCode, "D_1")
        XCTAssertEqual(model.selectedSeriesCode, "S_1")
        XCTAssertEqual(model.selectedDateText, "2026-12-25")
        XCTAssertEqual(model.selectedSlotCode, "S1")
        XCTAssertEqual(service.slotsCalls.count, 1, "改期预填后拉取原门店日期时段")

        intent.onSelectDealership("D_2")
        XCTAssertEqual(service.slotsCalls.last?.dealershipCode, "D_2")
        intent.onSelectDate("2026-12-26")
        intent.onSelectSlot("S2")
        intent.onSubmit()

        XCTAssertEqual(service.rescheduleCalls.count, 1)
        let call = service.rescheduleCalls[0]
        XCTAssertEqual(call.appointmentNo, "cta_old")
        XCTAssertEqual(call.request.testDriveDate, "2026-12-26")
        XCTAssertEqual(call.request.slotCode, "S2")
        XCTAssertEqual(call.request.dealershipCode, "D_2")
        XCTAssertEqual(call.request.seriesCode, "S_1")
        XCTAssertEqual(AppRouter.shared.routeStack.last, .my(.testDriveAppointmentDetail(appointmentNo: "cta_new")))
    }

    func testRescheduleDetailFailureShowsError() {
        let service = CrmStubService()
        service.detailResult = .failure(.notFound)
        let model = TestDriveFormModel(mode: .reschedule(appointmentNo: "cta_x"))
        let intent = TestDriveFormIntent(model: model,
                                         mode: .reschedule(appointmentNo: "cta_x"),
                                         service: service,
                                         loginGate: TestDriveFakeLoginGate(isLoggedIn: true))
        intent.viewOnAppear()
        XCTAssertEqual(model.contentState, .error(.notFound))
    }

    // MARK: - 表单登录门禁（CR-047 §55.3）

    func testLoggedOutEntryRoutesLoginWithoutLoadingOrUnauthorizedError() {
        let service = CrmStubService()
        service.dealershipsResult = .success([CrmDealershipDTO(code: "D_1", name: "体验中心")])
        service.seriesResult = .success([CrmVehicleSeriesDTO(code: "S_1", name: "XREHC")])
        let gate = TestDriveFakeLoginGate(isLoggedIn: false)
        let model = TestDriveFormModel(mode: .create)
        let intent = TestDriveFormIntent(model: model, mode: .create, service: service, loginGate: gate)
        AppRouter.shared.push(.my(.testDriveAppointmentCreate))

        intent.viewOnAppear()

        XCTAssertEqual(service.dealershipsCallCount, 0, "登录成功前不得加载初始数据")
        XCTAssertEqual(service.seriesCallCount, 0)
        XCTAssertEqual(model.contentState, .loading, "未登录不得出现未授权错误态")
        XCTAssertNil(model.bannerError)
        XCTAssertEqual(AppRouter.shared.routeStack, [.my(.testDriveAppointmentCreate), .login])

        gate.completeLogin()
        XCTAssertEqual(service.dealershipsCallCount, 1, "登录成功后自动加载一次初始数据")
        XCTAssertEqual(service.seriesCallCount, 1)
        XCTAssertEqual(model.contentState, .content)
        XCTAssertEqual(AppRouter.shared.routeStack.filter { $0 == .login }.count, 1)

        // 登录成功返回表单页：不重复弹登录、不重复加载
        AppRouter.shared.pop()
        intent.viewOnAppear()
        gate.completeLogin()
        XCTAssertEqual(AppRouter.shared.routeStack, [.my(.testDriveAppointmentCreate)])
        XCTAssertEqual(service.dealershipsCallCount, 1)
        XCTAssertEqual(service.seriesCallCount, 1)
    }

    func testLoggedInEntryLoadsNormallyWithoutLogin() {
        let service = CrmStubService()
        let gate = TestDriveFakeLoginGate(isLoggedIn: true)
        let model = TestDriveFormModel(mode: .create)
        let intent = TestDriveFormIntent(model: model, mode: .create, service: service, loginGate: gate)
        AppRouter.shared.push(.my(.testDriveAppointmentCreate))

        intent.viewOnAppear()

        XCTAssertEqual(service.dealershipsCallCount, 1)
        XCTAssertEqual(service.seriesCallCount, 1)
        XCTAssertEqual(model.contentState, .content)
        XCTAssertEqual(AppRouter.shared.routeStack, [.my(.testDriveAppointmentCreate)], "已登录不弹登录")
    }

    func testCancelLoginWithoutSessionClosesFormBackToPreviousPage() {
        let service = CrmStubService()
        let gate = TestDriveFakeLoginGate(isLoggedIn: false)
        let model = TestDriveFormModel(mode: .create)
        let intent = TestDriveFormIntent(model: model, mode: .create, service: service, loginGate: gate)
        AppRouter.shared.push(.my(.testDriveAppointmentCreate))

        intent.viewOnAppear()
        XCTAssertEqual(AppRouter.shared.routeStack.last, .login)

        // 用户在登录页返回（取消）：仅弹出登录路由，表单重新出现
        AppRouter.shared.pop()
        XCTAssertEqual(AppRouter.shared.routeStack, [.my(.testDriveAppointmentCreate)])
        intent.viewOnAppear()

        XCTAssertTrue(AppRouter.shared.routeStack.isEmpty, "取消登录且无会话必须关闭表单返回上一页")
        XCTAssertEqual(service.dealershipsCallCount, 0)
        XCTAssertEqual(service.seriesCallCount, 0)
        XCTAssertEqual(model.contentState, .loading, "不得展示未授权空白错误态")
    }

    func testInitialLoadUnauthorizedReauthenticatesThenReloadsOnce() {
        let service = CrmStubService()
        service.dealershipsResult = .failure(.unauthorized)
        service.seriesResult = .failure(.unauthorized)
        let gate = TestDriveFakeLoginGate(isLoggedIn: true)
        var expiryCount = 0
        let model = TestDriveFormModel(mode: .create)
        let intent = TestDriveFormIntent(model: model,
                                         mode: .create,
                                         service: service,
                                         loginGate: gate,
                                         sessionExpiryHandler: {
            expiryCount += 1
            gate.logout()
        })
        AppRouter.shared.push(.my(.testDriveAppointmentCreate))

        intent.viewOnAppear()

        XCTAssertEqual(expiryCount, 1)
        XCTAssertEqual(model.contentState, .loading)
        XCTAssertEqual(AppRouter.shared.routeStack, [.my(.testDriveAppointmentCreate), .login])
        XCTAssertEqual(AppRouter.shared.routeStack.filter { $0 == .login }.count, 1, "并发 401 只弹一次登录")

        service.dealershipsResult = .success([CrmDealershipDTO(code: "D_1", name: "体验中心")])
        service.seriesResult = .success([CrmVehicleSeriesDTO(code: "S_1", name: "XREHC")])
        gate.completeLogin()

        XCTAssertEqual(service.dealershipsCallCount, 2, "初始加载未完成：重登后重新 loadInitial")
        XCTAssertEqual(service.seriesCallCount, 2)
        XCTAssertEqual(model.contentState, .content)
        XCTAssertEqual(model.dealerships.count, 1)
        gate.completeLogin()
        XCTAssertEqual(service.dealershipsCallCount, 2, "重登只重载一次")
    }

    func testSubmitUnauthorizedKeepsFormThenRetrySucceeds() {
        let service = CrmStubService()
        service.slotsResult = .success([CrmTestDriveSlotDTO(slotCode: "S1", remainingCount: 2)])
        service.createResult = .failure(.unauthorized)
        let gate = TestDriveFakeLoginGate(isLoggedIn: true)
        let model = TestDriveFormModel(mode: .create)
        AppRouter.shared.push(.my(.testDriveAppointmentCreate))
        let intent = TestDriveFormIntent(model: model,
                                         mode: .create,
                                         service: service,
                                         loginGate: gate,
                                         sessionExpiryHandler: { gate.logout() })
        service.dealershipsResult = .success([CrmDealershipDTO(code: "D_1", name: "体验中心")])
        service.seriesResult = .success([CrmVehicleSeriesDTO(code: "S_1", name: "XREHC")])
        intent.viewOnAppear()
        intent.onSelectDealership("D_1")
        intent.onSelectSeries("S_1")
        intent.onSelectSlot("S1")
        intent.onUserNameChange("张三")
        intent.onPhoneChange("13800000000")
        intent.onSelectHasLicense(true)
        intent.onRemarkChange("请提前联系")
        let dealershipCallsBeforeSubmit = service.dealershipsCallCount
        let seriesCallsBeforeSubmit = service.seriesCallCount

        intent.onSubmit()

        XCTAssertEqual(service.createCalls.count, 1)
        XCTAssertFalse(model.isSubmitting)
        XCTAssertEqual(model.bannerError, .unauthorized)
        XCTAssertEqual(AppRouter.shared.routeStack.last, .login)

        gate.completeLogin()

        XCTAssertEqual(service.dealershipsCallCount, dealershipCallsBeforeSubmit, "提交 401 重登不得调用 loadInitial")
        XCTAssertEqual(service.seriesCallCount, seriesCallsBeforeSubmit)
        XCTAssertEqual(model.contentState, .content)
        XCTAssertEqual(model.userName, "张三")
        XCTAssertEqual(model.phone, "13800000000")
        XCTAssertEqual(model.selectedDealershipCode, "D_1")
        XCTAssertEqual(model.selectedSeriesCode, "S_1")
        XCTAssertEqual(model.selectedSlotCode, "S1")
        XCTAssertEqual(model.hasLicense, true)
        XCTAssertEqual(model.remark, "请提前联系")

        // 登录成功弹出登录路由，表单留在栈中；重试提交成功走既有成功流程
        AppRouter.shared.pop()
        service.createResult = .success(makeCrmAppointment(appointmentNo: "cta_new"))
        intent.onSubmit()

        XCTAssertEqual(service.createCalls.count, 2)
        XCTAssertEqual(AppRouter.shared.routeStack, [.my(.testDriveAppointmentDetail(appointmentNo: "cta_new"))])
    }

    // MARK: - 详情

    func testDetailLoadsAndCancelUpdatesFromServerResponse() {
        let service = CrmStubService()
        service.detailResult = .success(makeCrmAppointment(appointmentNo: "cta_1", statusRaw: "CONFIRMED"))
        service.cancelResult = .success(makeCrmAppointment(appointmentNo: "cta_1",
                                                           statusRaw: "CANCELLED",
                                                           cancelReason: "用户取消"))
        let model = TestDriveDetailModel()
        let intent = TestDriveDetailIntent(model: model, appointmentNo: "cta_1", service: service)

        intent.viewOnAppear()
        XCTAssertEqual(model.contentState, .content)
        XCTAssertEqual(model.appointment?.status, .confirmed)

        intent.onConfirmCancel()
        XCTAssertEqual(service.cancelCalls.count, 1)
        XCTAssertEqual(service.cancelCalls[0].appointmentNo, "cta_1")
        XCTAssertEqual(model.appointment?.status, .cancelled)
        XCTAssertEqual(model.appointment?.cancelReason, "用户取消")
        XCTAssertFalse(model.isCancelling)
    }

    func testDetailCancelTooLateShowsBannerAndKeepsAppointment() {
        let service = CrmStubService()
        service.detailResult = .success(makeCrmAppointment(appointmentNo: "cta_1", statusRaw: "CONFIRMED"))
        service.cancelResult = .failure(.tooLateToCancel)
        let model = TestDriveDetailModel()
        let intent = TestDriveDetailIntent(model: model, appointmentNo: "cta_1", service: service)
        intent.viewOnAppear()

        intent.onConfirmCancel()
        XCTAssertEqual(model.bannerError, .tooLateToCancel)
        XCTAssertEqual(model.appointment?.status, .confirmed)
        XCTAssertFalse(model.isCancelling)
    }

    func testDetailCancelPreventsDuplicateWhileInFlight() {
        let service = CrmStubService()
        service.detailResult = .success(makeCrmAppointment(appointmentNo: "cta_1", statusRaw: "CONFIRMED"))
        var pendingCancel: ((Result<CrmTestDriveAppointmentDTO, CrmFailure>) -> Void)?
        service.cancelHandler = { _, _, completion in pendingCancel = completion }
        let model = TestDriveDetailModel()
        let intent = TestDriveDetailIntent(model: model, appointmentNo: "cta_1", service: service)
        intent.viewOnAppear()

        intent.onConfirmCancel()
        XCTAssertTrue(model.isCancelling)
        intent.onConfirmCancel()
        XCTAssertEqual(service.cancelCalls.count, 1)
        pendingCancel?(.success(makeCrmAppointment(appointmentNo: "cta_1", statusRaw: "CANCELLED")))
        XCTAssertFalse(model.isCancelling)
    }

    func testDetailTerminalStatusHidesRescheduleEntry() {
        let service = CrmStubService()
        service.detailResult = .success(makeCrmAppointment(appointmentNo: "cta_1", statusRaw: "COMPLETED"))
        let model = TestDriveDetailModel()
        let intent = TestDriveDetailIntent(model: model, appointmentNo: "cta_1", service: service)
        intent.viewOnAppear()

        intent.onTapReschedule()
        XCTAssertTrue(AppRouter.shared.routeStack.isEmpty, "终态不得进入改期")
    }

    func testDetailRescheduleRoutesToForm() {
        let service = CrmStubService()
        service.detailResult = .success(makeCrmAppointment(appointmentNo: "cta_1", statusRaw: "PENDING_CONFIRM"))
        let model = TestDriveDetailModel()
        let intent = TestDriveDetailIntent(model: model, appointmentNo: "cta_1", service: service)
        intent.viewOnAppear()

        intent.onTapReschedule()
        XCTAssertEqual(AppRouter.shared.routeStack.last, .my(.testDriveAppointmentReschedule(appointmentNo: "cta_1")))
    }

    func testDetailUnauthorizedTriggersSessionExpiry() {
        let service = CrmStubService()
        service.detailResult = .failure(.unauthorized)
        var expiryCount = 0
        let model = TestDriveDetailModel()
        let intent = TestDriveDetailIntent(model: model,
                                           appointmentNo: "cta_1",
                                           service: service,
                                           sessionExpiryHandler: { expiryCount += 1 })
        intent.viewOnAppear()
        XCTAssertEqual(expiryCount, 1)
        XCTAssertEqual(model.contentState, .error(.unauthorized))
    }
}
