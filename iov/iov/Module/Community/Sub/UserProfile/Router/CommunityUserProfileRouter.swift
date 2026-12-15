//
//  CommunityUserProfileRouter.swift
//  iov
//
//  Created by CR IOS-APP-DSN-CR-034 on 2026/12/12.
//

import SwiftUI

struct CommunityUserProfileRouter: RouterProtocol {
    typealias RouterScreenType = ScreenType
    typealias RouterAlertType = AlertScreen

    let subjects: Subjects
    let intent: CommunityUserProfileIntentProtocol
}

// MARK: - Navigation Screens

extension CommunityUserProfileRouter {
    enum ScreenType: RouterScreenProtocol, Equatable {
        /// 帖子详情（复用社区帖子详情页）
        case communityPost(postId: String)

        var routeType: RouterScreenPresentationType {
            switch self {
            case .communityPost:
                return .navigationLink
            }
        }
    }

    @ViewBuilder
    func makeScreen(type: RouterScreenType) -> some View {
        switch type {
        case let .communityPost(postId):
            CommunityPostView.build(postId: postId)
                .navigationBarHidden(true)
        }
    }

    func onDismiss(screenType: RouterScreenType) {}
}

// MARK: - Alerts

extension CommunityUserProfileRouter {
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
