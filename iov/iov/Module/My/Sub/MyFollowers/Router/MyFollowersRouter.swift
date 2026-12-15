//
//  MyFollowersRouter.swift
//  iov
//
//  Created by CR IOS-APP-DSN-CR-034 on 2026/12/12.
//

import SwiftUI

struct MyFollowersRouter: RouterProtocol {
    typealias RouterScreenType = ScreenType
    typealias RouterAlertType = AlertScreen

    let subjects: Subjects
    let intent: MyFollowersIntentProtocol
}

// MARK: - Navigation Screens

extension MyFollowersRouter {
    enum ScreenType: RouterScreenProtocol, Equatable {
        /// 他人主页
        case userProfile(userId: String)

        var routeType: RouterScreenPresentationType {
            switch self {
            case .userProfile:
                return .navigationLink
            }
        }
    }

    @ViewBuilder
    func makeScreen(type: RouterScreenType) -> some View {
        switch type {
        case let .userProfile(userId):
            CommunityUserProfileView.build(userId: userId)
                .navigationBarHidden(true)
        }
    }

    func onDismiss(screenType: RouterScreenType) {}
}

// MARK: - Alerts

extension MyFollowersRouter {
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
