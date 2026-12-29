//
//  TestDriveFormModel.swift
//  iov
//
//  Created by CR IOS-APP-DSN-CR-043 on 2026/12/24.
//

import SwiftUI

final class TestDriveFormModel: ObservableObject, TestDriveFormModelStateProtocol {
    let mode: TestDriveTypes.Model.FormMode
    @Published private(set) var contentState: TestDriveTypes.Model.ContentState = .loading
    @Published private(set) var dealerships: [CrmDealershipDTO] = []
    @Published private(set) var series: [CrmVehicleSeriesDTO] = []
    @Published private(set) var slots: [CrmTestDriveSlotDTO] = []
    @Published private(set) var slotState: TestDriveTypes.Model.SlotState = .idle
    @Published private(set) var selectedDealershipCode: String?
    @Published private(set) var selectedSeriesCode: String?
    @Published private(set) var selectedDateText: String = ""
    @Published private(set) var selectedSlotCode: String?
    @Published private(set) var userName: String = ""
    @Published private(set) var phone: String = ""
    @Published private(set) var remark: String = ""
    @Published private(set) var hasLicense: Bool?
    @Published private(set) var originalAppointment: CrmTestDriveAppointmentDTO?
    @Published private(set) var isSubmitting: Bool = false
    @Published private(set) var bannerError: CrmFailure?
    @Published private(set) var validationError: TestDriveTypes.Model.ValidationError?

    init(mode: TestDriveTypes.Model.FormMode) {
        self.mode = mode
    }
}

// MARK: - Action Protocol

extension TestDriveFormModel: TestDriveFormModelActionProtocol {

    func displayLoading() {
        contentState = .loading
    }

    func displayError(text: String) {
        contentState = .error(.other(code: "", message: text))
    }

    func setContentState(_ state: TestDriveTypes.Model.ContentState) {
        contentState = state
    }

    func setDealerships(_ items: [CrmDealershipDTO]) {
        dealerships = items
    }

    func setSeries(_ items: [CrmVehicleSeriesDTO]) {
        series = items
    }

    func setSlots(_ items: [CrmTestDriveSlotDTO]) {
        slots = items
    }

    func setSlotState(_ state: TestDriveTypes.Model.SlotState) {
        slotState = state
    }

    func setSelectedDealership(_ code: String?) {
        selectedDealershipCode = code
    }

    func setSelectedSeries(_ code: String?) {
        selectedSeriesCode = code
    }

    func setSelectedDateText(_ text: String) {
        selectedDateText = text
    }

    func setSelectedSlot(_ code: String?) {
        selectedSlotCode = code
    }

    func setUserName(_ text: String) {
        userName = text
    }

    func setPhone(_ text: String) {
        phone = text
    }

    func setRemark(_ text: String) {
        remark = text
    }

    func setHasLicense(_ value: Bool?) {
        hasLicense = value
    }

    func setOriginalAppointment(_ appointment: CrmTestDriveAppointmentDTO?) {
        originalAppointment = appointment
    }

    func setSubmitting(_ submitting: Bool) {
        isSubmitting = submitting
    }

    func setBannerError(_ error: CrmFailure?) {
        bannerError = error
    }

    func clearBannerError() {
        bannerError = nil
    }

    func setValidationError(_ error: TestDriveTypes.Model.ValidationError?) {
        validationError = error
    }
}

// MARK: - Route

extension TestDriveFormModel: TestDriveFormModelRouterProtocol {
    func closeScreen() {
        AppRouter.shared.pop()
    }

    /// 提交成功后：关闭表单页并把新预约单详情压栈（返回时回到列表 / 入口页）
    func routeToDetailAfterSubmit(appointmentNo: String) {
        AppRouter.shared.pop()
        AppRouter.shared.push(.my(.testDriveAppointmentDetail(appointmentNo: appointmentNo)))
    }

    /// 目标页登录门禁：复用既有登录路由（ContentView 映射到 `LoginPage.buildMobileLogin()`）。
    /// 登录页压栈在表单之上，登录成功仅弹出登录路由，表单实例与已填内容得以保留。
    func routeToLogin() {
        AppRouter.shared.push(.login)
    }
}
