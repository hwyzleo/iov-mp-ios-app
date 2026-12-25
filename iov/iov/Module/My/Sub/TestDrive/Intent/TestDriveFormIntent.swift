//
//  TestDriveFormIntent.swift
//  iov
//
//  Created by CR IOS-APP-DSN-CR-043 on 2026/12/24.
//

import Foundation

/// 预约试驾表单 Intent（IOS-APP-DSN-CR-043 §51.4）。
///
/// 创建 / 改期复用同一表单：
/// - 门店 / 车系 / 日期 / 时段级联（选门店 + 日期 → 拉时段，约满时段本地拦截）；
/// - 姓名 / 手机号（11 位大陆手机号）/ 是否有驾照（必填）/ 备注；
/// - 改期预填原单，可换门店 / 车系 / 日期 / 时段，原单姓名手机只读（不在改期请求体内）；
/// - 提交防重复；103004 提示并刷新时段；103008 提示已存在预约单号。
final class TestDriveFormIntent: MviIntentProtocol, TestDriveFormIntentProtocol {

    private weak var modelAction: TestDriveFormModelActionProtocol?
    private weak var modelRouter: TestDriveFormModelRouterProtocol?
    private let state: TestDriveFormModelStateProtocol

    private let service: CrmServiceProtocol
    private let mode: TestDriveTypes.Model.FormMode
    private let sessionExpiryHandler: () -> Void

    private var didLoad = false
    /// 首屏加载代次：重试会作废在途响应
    private var generation = 0
    /// 首屏未完成的任务计数（创建：门店+车系；改期：门店+车系+原单详情）
    private var initialRemaining = 0
    private var initialFailure: CrmFailure?
    /// 时段请求代次：门店/日期变化作废在途时段响应
    private var slotGeneration = 0

    init(model: TestDriveFormModel,
         mode: TestDriveTypes.Model.FormMode,
         service: CrmServiceProtocol = AppDependencies.shared.crmService,
         sessionExpiryHandler: @escaping () -> Void = { AuthEnvironment.shared.handleSessionExpired() }) {
        self.modelAction = model
        self.modelRouter = model
        self.state = model
        self.mode = mode
        self.service = service
        self.sessionExpiryHandler = sessionExpiryHandler
    }

    // MARK: - 生命周期

    func viewOnAppear() {
        guard !didLoad else { return }
        didLoad = true
        loadInitial()
    }

    func onRetry() {
        loadInitial()
    }

    func onRetryMeta() {
        loadInitial()
    }

    func onRetrySlots() {
        reloadSlots()
    }

    func close() {
        modelRouter?.closeScreen()
    }

    // MARK: - 级联选择

    func onSelectDealership(_ code: String) {
        let value = CrmValidation.trimmed(code)
        guard !value.isEmpty, value != state.selectedDealershipCode else { return }
        modelAction?.setSelectedDealership(value)
        modelAction?.setSelectedSlot(nil)
        modelAction?.setValidationError(nil)
        reloadSlots()
    }

    func onSelectSeries(_ code: String) {
        let value = CrmValidation.trimmed(code)
        guard !value.isEmpty, value != state.selectedSeriesCode else { return }
        modelAction?.setSelectedSeries(value)
        modelAction?.setValidationError(nil)
    }

    func onSelectDate(_ isoDate: String) {
        let value = CrmValidation.trimmed(isoDate)
        guard !value.isEmpty, value != state.selectedDateText else { return }
        modelAction?.setSelectedDateText(value)
        modelAction?.setSelectedSlot(nil)
        modelAction?.setValidationError(nil)
        reloadSlots()
    }

    func onSelectSlot(_ slotCode: String) {
        let value = CrmValidation.trimmed(slotCode)
        guard !value.isEmpty,
              let slot = state.slots.first(where: { $0.slotCode == value }),
              !slot.isFull else { return }
        modelAction?.setSelectedSlot(value)
        modelAction?.setValidationError(nil)
    }

    // MARK: - 字段输入

    func onUserNameChange(_ text: String) {
        modelAction?.setUserName(text)
        clearValidationIfNeeded(.userName)
    }

    func onPhoneChange(_ text: String) {
        modelAction?.setPhone(text)
        clearValidationIfNeeded(.phone)
    }

    func onRemarkChange(_ text: String) {
        modelAction?.setRemark(text)
    }

    func onSelectHasLicense(_ value: Bool) {
        modelAction?.setHasLicense(value)
        clearValidationIfNeeded(.hasLicense)
    }

    func onDismissBanner() {
        modelAction?.clearBannerError()
    }

    // MARK: - 提交

    func onSubmit() {
        guard !state.isSubmitting else { return }
        modelAction?.clearBannerError()
        if let error = validate() {
            modelAction?.setValidationError(error)
            return
        }
        modelAction?.setValidationError(nil)
        modelAction?.setSubmitting(true)

        switch mode {
        case .create:
            let request = CrmTestDriveCreateRequest(
                userName: CrmValidation.trimmed(state.userName),
                phone: CrmValidation.trimmed(state.phone),
                seriesCode: state.selectedSeriesCode ?? "",
                dealershipCode: state.selectedDealershipCode ?? "",
                testDriveDate: CrmValidation.trimmed(state.selectedDateText),
                slotCode: state.selectedSlotCode ?? "",
                remark: normalizedRemark(),
                hasLicense: state.hasLicense ?? false
            )
            service.createAppointment(request) { [weak self] result in
                self?.handleSubmitResult(result)
            }
        case let .reschedule(appointmentNo):
            let request = CrmTestDriveRescheduleRequest(
                testDriveDate: CrmValidation.trimmed(state.selectedDateText),
                slotCode: state.selectedSlotCode ?? "",
                remark: normalizedRemark(),
                dealershipCode: state.selectedDealershipCode,
                seriesCode: state.selectedSeriesCode
            )
            service.rescheduleAppointment(appointmentNo: appointmentNo, request: request) { [weak self] result in
                self?.handleSubmitResult(result)
            }
        }
    }

    private func handleSubmitResult(_ result: Result<CrmTestDriveAppointmentDTO, CrmFailure>) {
        modelAction?.setSubmitting(false)
        switch result {
        case let .success(appointment):
            guard appointment.isValid else {
                modelAction?.setBannerError(.invalidResponse)
                return
            }
            modelRouter?.routeToDetailAfterSubmit(appointmentNo: appointment.appointmentNo)
        case let .failure(failure):
            if failure.requiresLogin {
                sessionExpiryHandler()
            }
            modelAction?.setBannerError(failure)
            if failure == .slotFull {
                // 约满：清除已选时段并刷新时段列表
                modelAction?.setSelectedSlot(nil)
                reloadSlots()
            }
        }
    }

    // MARK: - 校验

    private func validate() -> TestDriveTypes.Model.ValidationError? {
        if !mode.isReschedule {
            if !CrmValidation.isNonEmpty(state.userName) {
                return .init(field: .userName, messageKey: "crm_form_error_user_name")
            }
            if !CrmValidation.isValidPhone(state.phone) {
                return .init(field: .phone, messageKey: "crm_form_error_phone")
            }
        }
        if let series = state.selectedSeriesCode, !series.isEmpty {
            // ok
        } else {
            return .init(field: .series, messageKey: "crm_form_error_series")
        }
        if let dealership = state.selectedDealershipCode, !dealership.isEmpty {
            // ok
        } else {
            return .init(field: .dealership, messageKey: "crm_form_error_dealership")
        }
        if CrmValidation.trimmed(state.selectedDateText).isEmpty {
            return .init(field: .date, messageKey: "crm_form_error_date")
        }
        guard let slotCode = state.selectedSlotCode, !slotCode.isEmpty else {
            return .init(field: .slot, messageKey: "crm_form_error_slot")
        }
        if let slot = state.slots.first(where: { $0.slotCode == slotCode }), slot.isFull {
            return .init(field: .slot, messageKey: "crm_form_error_slot_full")
        }
        if !mode.isReschedule, state.hasLicense == nil {
            return .init(field: .hasLicense, messageKey: "crm_form_error_license")
        }
        return nil
    }

    private func clearValidationIfNeeded(_ field: TestDriveTypes.Model.FormField) {
        if state.validationError?.field == field {
            modelAction?.setValidationError(nil)
        }
    }

    private func normalizedRemark() -> String? {
        let value = CrmValidation.trimmed(state.remark)
        return value.isEmpty ? nil : value
    }

    // MARK: - 首屏加载

    private func loadInitial() {
        didLoad = true
        generation += 1
        let gen = generation
        initialRemaining = mode.isReschedule ? 3 : 2
        initialFailure = nil
        modelAction?.setContentState(.loading)
        modelAction?.clearBannerError()
        modelAction?.setValidationError(nil)
        // 创建模式默认今天；改期模式由原单详情预填
        if !mode.isReschedule, state.selectedDateText.isEmpty {
            modelAction?.setSelectedDateText(CrmValidation.isoDateString(from: Date()))
        }

        service.loadDealerships(serviceType: nil, provinceCode: nil, cityCode: nil) { [weak self] result in
            guard let self = self, gen == self.generation else { return }
            switch result {
            case let .success(items):
                self.modelAction?.setDealerships(items)
                self.finishInitialPart(gen: gen, failure: nil)
            case let .failure(failure):
                if failure.requiresLogin { self.sessionExpiryHandler() }
                self.finishInitialPart(gen: gen, failure: failure)
            }
        }
        service.loadSeries(brandCode: nil) { [weak self] result in
            guard let self = self, gen == self.generation else { return }
            switch result {
            case let .success(items):
                self.modelAction?.setSeries(items)
                self.finishInitialPart(gen: gen, failure: nil)
            case let .failure(failure):
                if failure.requiresLogin { self.sessionExpiryHandler() }
                self.finishInitialPart(gen: gen, failure: failure)
            }
        }
        if let appointmentNo = mode.appointmentNo {
            service.loadAppointmentDetail(appointmentNo: appointmentNo) { [weak self] result in
                guard let self = self, gen == self.generation else { return }
                switch result {
                case let .success(appointment):
                    self.applyOriginalAppointment(appointment)
                    self.finishInitialPart(gen: gen, failure: nil)
                case let .failure(failure):
                    if failure.requiresLogin { self.sessionExpiryHandler() }
                    self.finishInitialPart(gen: gen, failure: failure)
                }
            }
        }
    }

    private func applyOriginalAppointment(_ appointment: CrmTestDriveAppointmentDTO) {
        modelAction?.setOriginalAppointment(appointment)
        modelAction?.setUserName(appointment.userName)
        modelAction?.setPhone(appointment.phone)
        modelAction?.setHasLicense(appointment.hasLicense)
        modelAction?.setRemark(appointment.remark ?? "")
        modelAction?.setSelectedDealership(appointment.dealershipCode.isEmpty ? nil : appointment.dealershipCode)
        modelAction?.setSelectedSeries(appointment.seriesCode.isEmpty ? nil : appointment.seriesCode)
        modelAction?.setSelectedDateText(CrmPresenter.dateDisplayText(appointment.testDriveDate))
        modelAction?.setSelectedSlot(appointment.slotCode.isEmpty ? nil : appointment.slotCode)
    }

    private func finishInitialPart(gen: Int, failure: CrmFailure?) {
        guard gen == generation else { return }
        if let failure = failure, initialFailure == nil {
            initialFailure = failure
        }
        initialRemaining -= 1
        guard initialRemaining <= 0 else { return }
        if let failure = initialFailure {
            modelAction?.setContentState(.error(failure))
            return
        }
        modelAction?.setContentState(.content)
        if mode.isReschedule,
           let dealership = state.selectedDealershipCode,
           !CrmValidation.trimmed(state.selectedDateText).isEmpty {
            reloadSlots(keepSelection: true)
        }
    }

    // MARK: - 时段加载

    private func reloadSlots(keepSelection: Bool = false) {
        let dealership = CrmValidation.trimmed(state.selectedDealershipCode ?? "")
        let date = CrmValidation.trimmed(state.selectedDateText)
        guard !dealership.isEmpty, !date.isEmpty else {
            slotGeneration += 1
            modelAction?.setSlots([])
            modelAction?.setSlotState(.idle)
            return
        }
        if !keepSelection {
            modelAction?.setSelectedSlot(nil)
        }
        slotGeneration += 1
        let gen = slotGeneration
        modelAction?.setSlotState(.loading)
        service.loadSlots(dealershipCode: dealership, testDriveDate: date) { [weak self] result in
            guard let self = self, gen == self.slotGeneration else { return }
            switch result {
            case let .success(slots):
                self.modelAction?.setSlots(slots)
                self.modelAction?.setSlotState(.content)
                if !keepSelection {
                    // 刷新后旧选择若已约满 / 不存在则清空（服务端权威）
                    if let selected = self.state.selectedSlotCode,
                       let slot = slots.first(where: { $0.slotCode == selected }), slot.isFull {
                        self.modelAction?.setSelectedSlot(nil)
                    }
                }
            case let .failure(failure):
                if failure.requiresLogin { self.sessionExpiryHandler() }
                self.modelAction?.setSlots([])
                self.modelAction?.setSlotState(.error(failure))
            }
        }
    }
}
