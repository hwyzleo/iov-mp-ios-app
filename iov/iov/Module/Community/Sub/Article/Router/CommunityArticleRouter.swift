//
//  CommunityArticleRouter.swift
//  iov
//
//  Created by hwyz_leo on 2024/9/1.
//

import SwiftUI

struct CommunityArticleRouter: RouterProtocol {
    typealias RouterScreenType = ScreenType
    typealias RouterAlertType = AlertScreen

    let subjects: Subjects
    let intent: CommunityArticleIntentProtocol
}

// MARK: - Navigation Screens

extension CommunityArticleRouter {
    enum ScreenType: RouterScreenProtocol {
        case nativeOrderDetail(orderNo: String)
        /// 购车首页（推荐页 NATIVE 目标，CR-029）
        case nativeMarketingIndex

        var routeType: RouterScreenPresentationType {
            switch self {
            case .nativeOrderDetail, .nativeMarketingIndex:
                return .navigationLink
            }
        }
    }

    @ViewBuilder
    func makeScreen(type: RouterScreenType) -> some View {
        switch type {
        case let .nativeOrderDetail(orderNo):
            VehicleOrderDetailPage.build(orderNo: orderNo)
                .navigationBarHidden(true)
        case .nativeMarketingIndex:
            MarketingIndexPage.build()
                .navigationBarHidden(true)
        }
    }

    func onDismiss(screenType: RouterScreenType) {}
}

// MARK: - Alerts

extension CommunityArticleRouter {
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
