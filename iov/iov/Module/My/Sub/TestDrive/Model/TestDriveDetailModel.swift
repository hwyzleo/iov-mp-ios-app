//
//  TestDriveDetailModel.swift
//  iov
//
//  Created by CR IOS-APP-DSN-CR-043 on 2026/12/24.
//

import SwiftUI

final class TestDriveDetailModel: ObservableObject, TestDriveDetailModelStateProtocol {
    @Published private(set) var contentState: TestDriveTypes.Model.ContentState = .loading
    @Published private(set) var appointment: CrmTestDriveAppointmentDTO?
    @Published private(set) var isCancelling: Bool = false
    @Published private(set) var bannerError: CrmFailure?
}

// MARK: - Action Protocol

extension TestDriveDetailModel: TestDriveDetailModelActionProtocol {

    func displayLoading() {
        contentState = .loading
    }

    func displayError(text: String) {
        contentState = .error(.other(code: "", message: text))
    }

    func setContentState(_ state: TestDriveTypes.Model.ContentState) {
        contentState = state
    }

    func setAppointment(_ appointment: CrmTestDriveAppointmentDTO) {
        self.appointment = appointment
    }

    func setCancelling(_ cancelling: Bool) {
        isCancelling = cancelling
    }

    func setBannerError(_ error: CrmFailure?) {
        bannerError = error
    }

    func clearBannerError() {
        bannerError = nil
    }
}

// MARK: - Route

extension TestDriveDetailModel: TestDriveDetailModelRouterProtocol {
    func closeScreen() {
        AppRouter.shared.pop()
    }

    func routeToReschedule(appointmentNo: String) {
        AppRouter.shared.push(.my(.testDriveAppointmentReschedule(appointmentNo: appointmentNo)))
    }
}
