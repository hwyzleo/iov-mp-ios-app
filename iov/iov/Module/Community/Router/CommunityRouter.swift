//
//  CommunityRouter.swift
//  iov
//
//  Created by hwyz_leo on 2024/9/1.
//

import SwiftUI

struct CommunityRouter: RouterProtocol {
    typealias RouterScreenType = ScreenType
    typealias RouterAlertType = AlertScreen

    let subjects: Subjects
    let intent: CommunityIntentProtocol
}

// MARK: - Navigation Screens

extension CommunityRouter {
    enum ScreenType: RouterScreenProtocol {
        case article(articleId: String, revisionId: String)
        case card(cardId: String, revisionId: String)
        case communityPost(postId: String)
        case communityGroup(groupId: String)
        /// 活动详情（CR-027）
        case activity(activityId: String)
        /// 聚合搜索页（CR-031）
        case search
        /// 发帖页（CR-032）
        case compose
        /// 他人主页（CR-034）
        case userProfile(userId: String)
        case web(URL)
        case nativeOrderDetail(orderNo: String)
        /// 购车首页（推荐页 NATIVE 目标，CR-029）
        case nativeMarketingIndex

        var routeType: RouterScreenPresentationType {
            switch self {
            case .article, .card, .communityPost, .communityGroup, .activity, .search, .compose, .userProfile, .web, .nativeOrderDetail, .nativeMarketingIndex:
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
        case let .communityPost(postId):
            CommunityPostView.build(postId: postId)
                .navigationBarHidden(true)
        case let .communityGroup(groupId):
            CommunityGroupView.build(groupId: groupId)
                .navigationBarHidden(true)
        case let .activity(activityId):
            CommunityActivityView.build(activityId: activityId)
                .navigationBarHidden(true)
        case .search:
            CommunitySearchView.build()
                .navigationBarHidden(true)
        case .compose:
            CommunityComposeView.build(mode: .create)
                .navigationBarHidden(true)
        case let .userProfile(userId):
            CommunityUserProfileView.build(userId: userId)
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

extension CommunityRouter {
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
