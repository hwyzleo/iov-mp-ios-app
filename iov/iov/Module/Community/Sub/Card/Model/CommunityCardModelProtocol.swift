//
//  CommunityCardModelProtocol.swift
//  iov
//
//  Created by CR IOS-APP-DSN-CR-013 on 2026/12/7.
//

import SwiftUI

// MARK: - View State

protocol CommunityCardModelStateProtocol: AnyObject {
    var contentState: CommunityCardTypes.Model.ContentState { get }
    var card: ExploreCardDetailViewState? { get }
    var isLoadingMore: Bool { get }
    var presentationError: ExploreFailure? { get }
    var routerSubject: CommunityCardRouter.Subjects { get }
}

// MARK: - Intent Action

protocol CommunityCardModelActionProtocol: MviModelActionProtocol {
    func updateCard(_ card: ExploreCardDetailViewState)
    func appendCardPage(_ page: ExploreCardDetailViewState)
    func displayCardError(_ failure: ExploreFailure)
    func beginLoadMore()
    func setPresentationError(_ failure: ExploreFailure?)
}

// MARK: - Route

protocol CommunityCardModelRouterProtocol: MviModelRouterProtocol {
    func routeToArticle(ref: ArticleRevisionRef)
    func routeToCard(ref: CardRevisionRef)
    func routeToWeb(url: URL)
    func routeToNative(_ destination: ExploreNativeDestination)
    /// 活动详情（CR-027）
    func routeToActivity(activityId: String)
}
