//
//  CommunityGroupRouter.swift
//  iov
//
//  Created by CR IOS-APP-DSN-CR-026 on 2026/12/08.
//

import SwiftUI

struct CommunityGroupRouter: RouterProtocol {
    typealias RouterScreenType = ScreenType
    typealias RouterAlertType = AlertScreen

    let subjects: Subjects
    let intent: CommunityGroupIntentProtocol
}

// MARK: - Navigation Screens

extension CommunityGroupRouter {
    enum ScreenType: RouterScreenProtocol, Equatable {
        case communityPost(postId: String)
        /// 群帖子卡作者主页（CR-034）
        case userProfile(userId: String)

        var routeType: RouterScreenPresentationType {
            switch self {
            case .communityPost, .userProfile:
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
        case let .userProfile(userId):
            CommunityUserProfileView.build(userId: userId)
                .navigationBarHidden(true)
        }
    }

    func onDismiss(screenType: RouterScreenType) {}
}

// MARK: - Alerts

extension CommunityGroupRouter {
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
