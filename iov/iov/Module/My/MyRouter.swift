//
//  MyRouter.swift
//  iov
//
//  Created by hwyz_leo on 2024/9/1.
//

import SwiftUI

/// 我的模块路由
struct MyRouter: RouterProtocol {
    typealias RouterScreenType = ScreenType
    typealias RouterAlertType = AlertScreen

    let subjects: Subjects
}

// MARK: - Navigation Screens

extension MyRouter {
    enum ScreenType: RouterScreenProtocol {
        case login
        case my
        case message
        case setting
        case myQrCode
        case profile
        case myArticle
        case myFollowing
        case myFollowers
        case myPosts
        case myPoints
        case myPointsLedger
        case myRights
        case myOrder
        case myInvite
        case testDriveReport
        case chargingPile
        case permissionManagement
        case aboutUs
        case languageSetting

        var routeType: RouterScreenPresentationType {
            switch self {
            case .login:
                return .navigationLink
            case .my:
                return .fullScreenCover
            case .message:
                return .navigationLink
            case .setting:
                return .navigationLink
            case .myQrCode:
                return .navigationLink
            case .profile:
                return .navigationLink
            case .myArticle:
                return .navigationLink
            case .myFollowing:
                return .navigationLink
            case .myFollowers:
                return .navigationLink
            case .myPosts:
                return .navigationLink
            case .myPoints:
                return .navigationLink
            case .myPointsLedger:
                return .navigationLink
            case .myRights:
                return .navigationLink
            case .myOrder:
                return .navigationLink
            case .myInvite:
                return .navigationLink
            case .testDriveReport:
                return .navigationLink
            case .chargingPile:
                return .navigationLink
            case .permissionManagement:
                return .navigationLink
            case .aboutUs:
                return .navigationLink
            case .languageSetting:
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
        case .my:
            MyPage.build()
        case .message:
            MyMessageView.build()
                .navigationBarHidden(true)
        case .setting:
            SettingPage.build()
                .navigationBarHidden(true)
        case .myQrCode:
            MyAccountQrcodeView.build()
                .navigationBarHidden(true)
        case .profile:
            MySettingProfileView.build()
                .navigationBarHidden(true)
        case .myArticle:
            MyArticleView.build()
                .navigationBarHidden(true)
        case .myFollowing:
            MyFollowingView.build()
                .navigationBarHidden(true)
        case .myFollowers:
            MyFollowersView.build()
                .navigationBarHidden(true)
        case .myPosts:
            MyPostsView.build()
                .navigationBarHidden(true)
        case .myPoints:
            MyPointsView.build()
                .navigationBarHidden(true)
        case .myPointsLedger:
            MyPointsLedgerView.build()
                .navigationBarHidden(true)
        case .myRights:
            MyRightsView.build()
                .navigationBarHidden(true)
        case .myOrder:
            MyOrderView.build()
                .navigationBarHidden(true)
        case .myInvite:
            MyInviteView.build()
                .navigationBarHidden(true)
        case .testDriveReport:
            TestDriveReportView.build()
                .navigationBarHidden(true)
        case .chargingPile:
            ChargingPileView.build()
                .navigationBarHidden(true)
        case .permissionManagement:
            PermissionManagementView.build()
                .navigationBarHidden(true)
        case .aboutUs:
            AboutUsView.build()
                .navigationBarHidden(true)
        case .languageSetting:
            LanguageSettingView.build()
                .navigationBarHidden(true)
        }
    }

    func onDismiss(screenType: RouterScreenType) {}
}

// MARK: - Alerts

extension MyRouter {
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
