//
//  TestDriveReportIntentProtocol.swift
//  iov
//
//  Created by hwyz_leo on 2024/9/1.
//

protocol TestDriveReportIntentProtocol : MviIntentProtocol {
    /// 点击「预约试驾」→ 预约表单（CR-043）
    func onTapBookTestDrive()
    /// 点击「我的预约」→ 我的预约列表（CR-043）
    func onTapMyAppointments()
}
