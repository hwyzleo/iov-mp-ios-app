//
//  MyPointsRouter.swift
//  iov
//
//  Created by hwyz_leo on 2024/9/1.
//  Updated by CR IOS-APP-DSN-CR-024 on 2026/12/06.
//

import SwiftUI

struct MyPointsRouter: RouterProtocol {
    typealias RouterScreenType = ScreenType
    typealias RouterAlertType = AlertScreen

    let subjects: Subjects
    let intent: MyPointsIntentProtocol
}

// MARK: - Navigation Screens

extension MyPointsRouter {
    enum ScreenType: RouterScreenProtocol {
        case login
        /// 积分明细（IOS-APP-DSN-CR-024 §D-024-4）
        case ledger

        var routeType: RouterScreenPresentationType {
            switch self {
            case .login, .ledger:
                return .navigationLink
            }
        }
    }

    @ViewBuilder
    func makeScreen(type: RouterScreenType) -> some View {
        switch type {
        case .login:
            LoginPage.buildMobileLogin()
                .navigationBarHidden(true)
        case .ledger:
            MyPointsLedgerView.build()
                .navigationBarHidden(true)
        }
    }

    func onDismiss(screenType: RouterScreenType) {}
}

// MARK: - Alerts

extension MyPointsRouter {
    enum AlertScreen: RouterAlertScreenProtocol {
        case defaultAlert(title: String, message: String?)
    }

    func makeAlert(type: RouterAlertType) -> Alert {
        switch type {
        case let .defaultAlert(title, message):
            return Alert(title: Text(title),
                         message: message.map { Text($0) },
                         dismissButton: .cancel(Text("Cancel")))
        }
    }
}
