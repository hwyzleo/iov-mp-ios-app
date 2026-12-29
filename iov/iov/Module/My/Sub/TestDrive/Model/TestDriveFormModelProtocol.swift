//
//  TestDriveFormModelProtocol.swift
//  iov
//
//  Created by CR IOS-APP-DSN-CR-043 on 2026/12/24.
//

import Foundation

// MARK: - View State

protocol TestDriveFormModelStateProtocol {
    var mode: TestDriveTypes.Model.FormMode { get }
    var contentState: TestDriveTypes.Model.ContentState { get }
    var dealerships: [CrmDealershipDTO] { get }
    var series: [CrmVehicleSeriesDTO] { get }
    var slots: [CrmTestDriveSlotDTO] { get }
    var slotState: TestDriveTypes.Model.SlotState { get }
    var selectedDealershipCode: String? { get }
    var selectedSeriesCode: String? { get }
    /// ISO LocalDate（`yyyy-MM-dd`）
    var selectedDateText: String { get }
    var selectedSlotCode: String? { get }
    var userName: String { get }
    var phone: String { get }
    var remark: String { get }
    var hasLicense: Bool? { get }
    /// 改期模式预填的原预约单
    var originalAppointment: CrmTestDriveAppointmentDTO? { get }
    var isSubmitting: Bool { get }
    var bannerError: CrmFailure? { get }
    var validationError: TestDriveTypes.Model.ValidationError? { get }
}

// MARK: - Intent Action

protocol TestDriveFormModelActionProtocol: MviModelActionProtocol {
    func setContentState(_ state: TestDriveTypes.Model.ContentState)
    func setDealerships(_ items: [CrmDealershipDTO])
    func setSeries(_ items: [CrmVehicleSeriesDTO])
    func setSlots(_ items: [CrmTestDriveSlotDTO])
    func setSlotState(_ state: TestDriveTypes.Model.SlotState)
    func setSelectedDealership(_ code: String?)
    func setSelectedSeries(_ code: String?)
    func setSelectedDateText(_ text: String)
    func setSelectedSlot(_ code: String?)
    func setUserName(_ text: String)
    func setPhone(_ text: String)
    func setRemark(_ text: String)
    func setHasLicense(_ value: Bool?)
    func setOriginalAppointment(_ appointment: CrmTestDriveAppointmentDTO?)
    func setSubmitting(_ submitting: Bool)
    func setBannerError(_ error: CrmFailure?)
    func clearBannerError()
    func setValidationError(_ error: TestDriveTypes.Model.ValidationError?)
}

// MARK: - Route

protocol TestDriveFormModelRouterProtocol: MviModelRouterProtocol {
    func routeToDetailAfterSubmit(appointmentNo: String)
    /// 未登录 / 会话失效：走既有登录流程（AppRoute.login）
    func routeToLogin()
}
