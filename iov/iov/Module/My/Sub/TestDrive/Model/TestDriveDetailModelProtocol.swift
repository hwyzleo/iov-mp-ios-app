//
//  TestDriveDetailModelProtocol.swift
//  iov
//
//  Created by CR IOS-APP-DSN-CR-043 on 2026/12/24.
//

import Foundation

// MARK: - View State

protocol TestDriveDetailModelStateProtocol {
    var contentState: TestDriveTypes.Model.ContentState { get }
    var appointment: CrmTestDriveAppointmentDTO? { get }
    var isCancelling: Bool { get }
    var bannerError: CrmFailure? { get }
}

// MARK: - Intent Action

protocol TestDriveDetailModelActionProtocol: MviModelActionProtocol {
    func setContentState(_ state: TestDriveTypes.Model.ContentState)
    func setAppointment(_ appointment: CrmTestDriveAppointmentDTO)
    func setCancelling(_ cancelling: Bool)
    func setBannerError(_ error: CrmFailure?)
    func clearBannerError()
}

// MARK: - Route

protocol TestDriveDetailModelRouterProtocol: MviModelRouterProtocol {
    func routeToReschedule(appointmentNo: String)
}
