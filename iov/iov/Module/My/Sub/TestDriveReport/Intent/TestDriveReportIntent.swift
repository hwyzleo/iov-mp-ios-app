//
//  TestDriveReportIntent.swift
//  iov
//
//  Created by hwyz_leo on 2024/9/1.
//

import SwiftUI

class TestDriveReportIntent: MviIntentProtocol {
    private weak var modelAction: TestDriveReportModelActionProtocol?
    private weak var modelRouter: TestDriveReportModelRouterProtocol?
    
    init(model: TestDriveReportModelActionProtocol & TestDriveReportModelRouterProtocol) {
        self.modelAction = model
        self.modelRouter = model
    }
    
    func viewOnAppear() {}
}

extension TestDriveReportIntent: TestDriveReportIntentProtocol {
    func onTapBookTestDrive() {
        modelRouter?.routeToBookTestDrive()
    }

    func onTapMyAppointments() {
        modelRouter?.routeToMyTestDriveAppointments()
    }
}
