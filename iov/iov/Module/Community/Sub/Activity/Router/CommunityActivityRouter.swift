//
//  CommunityActivityRouter.swift
//  iov
//
//  Created by CR IOS-APP-DSN-CR-027 on 2026/12/09.
//

import SwiftUI

/// 活动详情页当前无外跳路由（评论 / 点赞就地处理），保留空路由结构以与既有 MVI 一致。
struct CommunityActivityRouter: RouterProtocol {
    typealias RouterScreenType = ScreenType
    typealias RouterAlertType = AlertScreen

    let subjects: Subjects
    let intent: CommunityActivityIntentProtocol
}

// MARK: - Navigation Screens

extension CommunityActivityRouter {
    enum ScreenType: RouterScreenProtocol {
        case none

        var routeType: RouterScreenPresentationType {
            switch self {
            case .none:
                return .navigationLink
            }
        }
    }

    @ViewBuilder
    func makeScreen(type: RouterScreenType) -> some View {
        switch type {
        case .none:
            EmptyView()
        }
    }

    func onDismiss(screenType: RouterScreenType) {}
}

// MARK: - Alerts

extension CommunityActivityRouter {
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
