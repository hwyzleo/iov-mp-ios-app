//
//  MyRoute.swift
//  iov
//
//  Created by iov on 2026/12/16.
//

import Foundation

/// 「我的」域路由枚举（统一路由，承接旧 `MyRouter.ScreenType`）。
/// 登录门禁统一走 `AppRoute.login`；跨模块跳转（他人主页 / 帖子详情）走 `AppRoute.community(...)`。
enum MyRoute: Hashable {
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
    case vehicleOrderList
    case myInvite
    case testDriveReport
    case testDriveAppointment
    case testDriveAppointmentCreate
    case testDriveAppointmentDetail(appointmentNo: String)
    case testDriveAppointmentReschedule(appointmentNo: String)
    case chargingPile
    case permissionManagement
    case aboutUs
    case languageSetting
    case feedback
    case feedbackList
    case feedbackDetail(feedbackNo: String)
}
