//
//  TestDriveReportModelProtocol.swift
//  iov
//
//  Created by hwyz_leo on 2024/9/1.
//

import Foundation

// MARK: - View State

protocol TestDriveReportModelStateProtocol {
    var contentState: TestDriveReportTypes.Model.ContentState { get }
}

// MARK: - Intent Action

protocol TestDriveReportModelActionProtocol: MviModelActionProtocol {
}

// MARK: - Route

protocol TestDriveReportModelRouterProtocol: MviModelRouterProtocol {
    /// 进入预约试驾表单（CR-043）
    func routeToBookTestDrive()
    /// 进入我的预约列表（CR-043）
    func routeToMyTestDriveAppointments()
}
