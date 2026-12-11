//
//  CommunityComposeRouter.swift
//  iov
//
//  Created by CR IOS-APP-DSN-CR-032 on 2026/12/11.
//

import SwiftUI

/// 发帖 / 编辑 / 转发页路由：页面本身不跳转其它屏幕，只负责关闭自身。
struct CommunityComposeRouter: RouterProtocol {
    typealias RouterScreenType = ScreenType
    typealias RouterAlertType = AlertScreen

    let subjects: Subjects
    let intent: CommunityComposeIntentProtocol
}

// MARK: - Navigation Screens

extension CommunityComposeRouter {
    enum ScreenType: RouterScreenProtocol, Equatable {
        /// 占位：本页不产生跳转（保留类型以满足 `RouterProtocol`）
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

extension CommunityComposeRouter {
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
