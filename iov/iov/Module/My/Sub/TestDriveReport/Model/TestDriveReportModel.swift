//
//  TestDriveReportModel.swift
//  iov
//
//  Created by hwyz_leo on 2024/9/1.
//

import SwiftUI

final class TestDriveReportModel: ObservableObject, TestDriveReportModelStateProtocol {
    @Published var contentState: TestDriveReportTypes.Model.ContentState = .content
}

// MARK: - Action Protocol

extension TestDriveReportModel: TestDriveReportModelActionProtocol {
    
    func displayLoading() {}
    func displayError(text: String) {
        
    }
}

// MARK: - Route

extension TestDriveReportModel: TestDriveReportModelRouterProtocol {
    func routeToLogin() {
        
    }

    func routeToBookTestDrive() {
        AppRouter.shared.push(.my(.testDriveAppointmentCreate))
    }

    func routeToMyTestDriveAppointments() {
        AppRouter.shared.push(.my(.testDriveAppointment))
    }
    
    func closeScreen() {
        
    }
    
}

extension TestDriveReportTypes.Model {
    enum ContentState {
        case loading
        case content
        case error(text: String)
    }
}
