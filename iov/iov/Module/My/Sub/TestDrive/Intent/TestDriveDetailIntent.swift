//
//  TestDriveDetailIntent.swift
//  iov
//
//  Created by CR IOS-APP-DSN-CR-043 on 2026/12/24.
//

import Foundation

/// 预约详情 Intent（IOS-APP-DSN-CR-043 §51.4）。
///
/// 纪律：
/// - 详情以服务端为准，不本地改状态；
/// - 取消需二次确认（视图层弹确认），成功后用服务端返回的预约单视图刷新；
/// - 103010 不足 2 小时 / 103011 终态按分类文案提示；
/// - 终态不展示取消 / 改期入口。
final class TestDriveDetailIntent: MviIntentProtocol, TestDriveDetailIntentProtocol {

    private weak var modelAction: TestDriveDetailModelActionProtocol?
    private weak var modelRouter: TestDriveDetailModelRouterProtocol?
    private let state: TestDriveDetailModelStateProtocol

    private let appointmentNo: String
    private let service: CrmServiceProtocol
    private let sessionExpiryHandler: () -> Void

    private var didLoad = false
    private var generation = 0
    private var isLoading = false

    init(model: TestDriveDetailModel,
         appointmentNo: String,
         service: CrmServiceProtocol = AppDependencies.shared.crmService,
         sessionExpiryHandler: @escaping () -> Void = { AuthEnvironment.shared.handleSessionExpired() }) {
        self.modelAction = model
        self.modelRouter = model
        self.state = model
        self.appointmentNo = appointmentNo
        self.service = service
        self.sessionExpiryHandler = sessionExpiryHandler
    }

    // MARK: - 生命周期

    func viewOnAppear() {
        guard !didLoad else { return }
        didLoad = true
        loadDetail(showLoading: true)
    }

    func onRetry() {
        loadDetail(showLoading: true)
    }

    func onRefresh() {
        loadDetail(showLoading: false)
    }

    func onDismissBanner() {
        modelAction?.clearBannerError()
    }

    // MARK: - 取消 / 改期

    func onConfirmCancel() {
        guard !state.isCancelling, !appointmentNo.isEmpty else { return }
        modelAction?.clearBannerError()
        modelAction?.setCancelling(true)
        service.cancelAppointment(appointmentNo: appointmentNo, cancelReason: nil) { [weak self] result in
            guard let self = self else { return }
            self.modelAction?.setCancelling(false)
            switch result {
            case let .success(appointment):
                guard appointment.isValid else {
                    self.modelAction?.setBannerError(.invalidResponse)
                    return
                }
                self.modelAction?.setAppointment(appointment)
                self.modelAction?.setContentState(.content)
            case let .failure(failure):
                if failure.requiresLogin {
                    self.sessionExpiryHandler()
                }
                self.modelAction?.setBannerError(failure)
            }
        }
    }

    func onTapReschedule() {
        guard let appointment = state.appointment,
              appointment.status.allowsSelfService,
              !appointmentNo.isEmpty else { return }
        modelRouter?.routeToReschedule(appointmentNo: appointmentNo)
    }

    // MARK: - 私有流程

    private func loadDetail(showLoading: Bool) {
        guard !isLoading else { return }
        isLoading = true
        generation += 1
        let requestGeneration = generation
        if showLoading || state.appointment == nil {
            modelAction?.displayLoading()
        } else {
            modelAction?.clearBannerError()
        }
        service.loadAppointmentDetail(appointmentNo: appointmentNo) { [weak self] result in
            guard let self = self, requestGeneration == self.generation else { return }
            self.isLoading = false
            switch result {
            case let .success(appointment):
                guard appointment.isValid else {
                    self.modelAction?.setContentState(.error(.invalidResponse))
                    return
                }
                self.modelAction?.setAppointment(appointment)
                self.modelAction?.clearBannerError()
                self.modelAction?.setContentState(.content)
            case let .failure(failure):
                if failure.requiresLogin {
                    self.sessionExpiryHandler()
                }
                if showLoading || self.state.appointment == nil {
                    self.modelAction?.setContentState(.error(failure))
                } else {
                    self.modelAction?.setBannerError(failure)
                }
            }
        }
    }
}
