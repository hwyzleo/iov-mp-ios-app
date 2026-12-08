//
//  CommunityPostRouter.swift
//  iov
//
//  Created by CR IOS-APP-DSN-CR-026 on 2026/12/08.
//

import SwiftUI

struct CommunityPostRouter: RouterProtocol {
    typealias RouterScreenType = ScreenType
    typealias RouterAlertType = AlertScreen

    let subjects: Subjects
    let intent: CommunityPostIntentProtocol
}

// MARK: - Navigation Screens

extension CommunityPostRouter {
    enum ScreenType: RouterScreenProtocol, Equatable {
        /// 帖子详情内的群标签跳转到社群详情
        case communityGroup(groupId: String)

        var routeType: RouterScreenPresentationType {
            switch self {
            case .communityGroup:
                return .navigationLink
            }
        }
    }

    @ViewBuilder
    func makeScreen(type: RouterScreenType) -> some View {
        switch type {
        case let .communityGroup(groupId):
            CommunityGroupView.build(groupId: groupId)
                .navigationBarHidden(true)
        }
    }

    func onDismiss(screenType: RouterScreenType) {}
}

// MARK: - Alerts

extension CommunityPostRouter {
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
