//
//  CommunityCardModel.swift
//  iov
//
//  Created by CR IOS-APP-DSN-CR-013 on 2026/12/7.
//

import SwiftUI

final class CommunityCardModel: ObservableObject, CommunityCardModelStateProtocol {
    @Published private(set) var contentState: CommunityCardTypes.Model.ContentState = .loading
    @Published private(set) var card: ExploreCardDetailViewState?
    @Published private(set) var isLoadingMore = false
    @Published private(set) var presentationError: ExploreFailure?
}

// MARK: - Action Protocol

extension CommunityCardModel: CommunityCardModelActionProtocol {
    func displayLoading() {
        if card == nil {
            contentState = .loading
        }
    }

    func displayError(text: String) {
        contentState = .error(.unknown)
    }

    func updateCard(_ card: ExploreCardDetailViewState) {
        self.card = card
        contentState = .content
        isLoadingMore = false
        presentationError = nil
    }

    func appendCardPage(_ page: ExploreCardDetailViewState) {
        isLoadingMore = false
        guard let current = card,
              current.cardId == page.cardId,
              current.revisionId == page.revisionId else {
            return
        }
        var seen = Set(current.items.map(\.id))
        var merged = current.items
        for item in page.items where !seen.contains(item.id) {
            seen.insert(item.id)
            merged.append(item)
        }
        card = ExploreCardDetailViewState(
            cardId: current.cardId,
            revisionId: current.revisionId,
            name: current.name,
            summary: current.summary,
            cover: current.cover,
            images: current.images,
            imageCount: current.imageCount,
            imageLayout: current.imageLayout,
            target: current.target,
            items: merged,
            hasMore: page.hasMore,
            nextCursor: page.nextCursor
        )
        contentState = .content
        presentationError = nil
    }

    func displayCardError(_ failure: ExploreFailure) {
        if card != nil {
            presentationError = failure
            isLoadingMore = false
        } else {
            contentState = .error(failure)
        }
    }

    func beginLoadMore() {
        isLoadingMore = true
        presentationError = nil
    }

    func setPresentationError(_ failure: ExploreFailure?) {
        presentationError = failure
    }
}

// MARK: - Route

extension CommunityCardModel: CommunityCardModelRouterProtocol {
    func closeScreen() {}

    func routeToArticle(ref: ArticleRevisionRef) {
        AppRouter.shared.push(.community(.article(articleId: ref.articleId, revisionId: ref.revisionId)))
    }

    func routeToCard(ref: CardRevisionRef) {
        AppRouter.shared.push(.community(.card(cardId: ref.cardId, revisionId: ref.revisionId)))
    }

    func routeToWeb(url: URL) {
        AppRouter.shared.push(.community(.web(url)))
    }

    func routeToNative(_ destination: ExploreNativeDestination) {
        switch destination {
        case let .orderDetail(orderNo):
            AppRouter.shared.push(.marketing(.orderDetail(orderNo: orderNo)))
        case .marketingIndex:
            AppRouter.shared.push(.marketing(.index))
        case .testDriveAppointmentCreate:
            AppRouter.shared.push(.my(.testDriveAppointmentCreate))
        }
    }

    func routeToActivity(activityId: String) {
        AppRouter.shared.push(.community(.activity(activityId: activityId)))
    }
}
