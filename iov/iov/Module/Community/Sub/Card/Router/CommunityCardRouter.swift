//
//  CommunityCardRouter.swift
//  iov
//
//  Created by CR IOS-APP-DSN-CR-013 on 2026/12/7.
//

import SwiftUI

struct CommunityCardRouter: RouterProtocol {
    typealias RouterScreenType = ScreenType
    typealias RouterAlertType = AlertScreen

    let subjects: Subjects
    let intent: CommunityCardIntentProtocol
}

// MARK: - Navigation Screens

extension CommunityCardRouter {
    enum ScreenType: RouterScreenProtocol {
        case article(articleId: String, revisionId: String)
        case card(cardId: String, revisionId: String)
        /// 活动详情（CR-027）
        case activity(activityId: String)
        case web(URL)
        case nativeOrderDetail(orderNo: String)
        /// 购车首页（推荐页 NATIVE 目标，CR-029）
        case nativeMarketingIndex

        var routeType: RouterScreenPresentationType {
            switch self {
            case .article, .card, .activity, .web, .nativeOrderDetail, .nativeMarketingIndex:
                return .navigationLink
            }
        }
    }

    @ViewBuilder
    func makeScreen(type: RouterScreenType) -> some View {
        switch type {
        case let .article(articleId, revisionId):
            CommunityArticleView.build(articleId: articleId, revisionId: revisionId)
                .navigationBarHidden(true)
        case let .card(cardId, revisionId):
            CommunityCardView.build(cardId: cardId, revisionId: revisionId)
                .navigationBarHidden(true)
        case let .activity(activityId):
            CommunityActivityView.build(activityId: activityId)
                .navigationBarHidden(true)
        case let .web(url):
            ExploreManagedWebView(url: url)
                .navigationBarHidden(true)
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

extension CommunityCardRouter {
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
