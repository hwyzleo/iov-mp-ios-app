//
//  CommunitySearchRouter.swift
//  iov
//
//  Created by CR IOS-APP-DSN-CR-031 on 2026/12/11.
//

import SwiftUI

struct CommunitySearchRouter: RouterProtocol {
    typealias RouterScreenType = ScreenType
    typealias RouterAlertType = AlertScreen

    let subjects: Subjects
    let intent: CommunitySearchIntentProtocol
}

// MARK: - Navigation Screens

extension CommunitySearchRouter {
    enum ScreenType: RouterScreenProtocol, Equatable {
        case communityPost(postId: String)
        case communityGroup(groupId: String)
        case activity(activityId: String)
        /// 用户主页（CR-034）
        case userProfile(userId: String)

        var routeType: RouterScreenPresentationType {
            switch self {
            case .communityPost, .communityGroup, .activity, .userProfile:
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
        case let .communityGroup(groupId):
            CommunityGroupView.build(groupId: groupId)
                .navigationBarHidden(true)
        case let .activity(activityId):
            CommunityActivityView.build(activityId: activityId)
                .navigationBarHidden(true)
        case let .userProfile(userId):
            CommunityUserProfileView.build(userId: userId)
                .navigationBarHidden(true)
        }
    }

    func onDismiss(screenType: RouterScreenType) {}
}

// MARK: - Alerts

extension CommunitySearchRouter {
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
