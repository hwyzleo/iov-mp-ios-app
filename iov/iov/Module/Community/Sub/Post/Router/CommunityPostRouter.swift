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
        /// 作者 / 评论作者的他人主页（CR-034）
        case userProfile(userId: String)
        /// 编辑帖子（CR-032）
        case edit(postId: String)
        /// 转发帖子（CR-032）
        case repost(postId: String)

        var routeType: RouterScreenPresentationType {
            switch self {
            case .communityGroup, .userProfile, .edit, .repost:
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
        case let .userProfile(userId):
            CommunityUserProfileView.build(userId: userId)
                .navigationBarHidden(true)
        case let .edit(postId):
            CommunityComposeView.build(mode: .edit(postId: postId))
                .navigationBarHidden(true)
        case let .repost(postId):
            CommunityComposeView.build(mode: .repost(postId: postId))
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
