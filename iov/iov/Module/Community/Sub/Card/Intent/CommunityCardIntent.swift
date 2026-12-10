//
//  CommunityCardIntent.swift
//  iov
//
//  Created by CR IOS-APP-DSN-CR-013 on 2026/12/7.
//

import Foundation

class CommunityCardIntent: MviIntentProtocol {
    private weak var modelAction: CommunityCardModelActionProtocol?
    private weak var modelRouter: CommunityCardModelRouterProtocol?

    private let cardId: String
    private let revisionId: String
    private let service: ExploreServiceProtocol
    private let resolver: ExploreTargetResolver
    private weak var modelState: CommunityCardModelStateProtocol?

    private var generation = 0
    private var isLoading = false
    private var isLoadingMore = false

    init(model: CommunityCardModelActionProtocol & CommunityCardModelRouterProtocol & CommunityCardModelStateProtocol,
         cardId: String,
         revisionId: String,
         service: ExploreServiceProtocol = RealExploreService(),
         resolver: ExploreTargetResolver = ExploreTargetResolver()) {
        self.modelAction = model
        self.modelRouter = model
        self.cardId = cardId
        self.revisionId = revisionId
        self.service = service
        self.resolver = resolver
        self.modelState = model
    }

    func viewOnAppear() {
        guard !isLoading else { return }
        guard modelState?.card == nil else { return }
        loadFirstPage()
    }
}

extension CommunityCardIntent: CommunityCardIntentProtocol {
    func loadMore() {
        guard let card = currentCard,
              card.hasMore,
              let cursor = card.nextCursor,
              !isLoadingMore else {
            return
        }
        guard card.cardId == cardId, card.revisionId == revisionId else { return }

        let currentGeneration = generation
        isLoadingMore = true
        modelAction?.beginLoadMore()

        service.loadCardDetail(cardId: cardId,
                               revisionId: revisionId,
                               cursor: cursor,
                               pageSize: RealExploreService.defaultPageSize) { [weak self] result in
            guard let self = self else { return }
            self.onMain {
                guard currentGeneration == self.generation else { return }
                self.isLoadingMore = false
                guard let current = self.currentCard,
                      current.cardId == self.cardId,
                      current.revisionId == self.revisionId else {
                    return
                }
                switch result {
                case let .success(page):
                    self.modelAction?.appendCardPage(page)
                case let .failure(failure):
                    self.modelAction?.displayCardError(failure)
                }
            }
        }
    }

    func retry() {
        loadFirstPage()
    }

    func dismissPresentationError() {
        modelAction?.setPresentationError(nil)
    }

    func onTapItem(target: ExploreTargetViewState) {
        switch resolver.resolve(target) {
        case let .success(.article(ref)):
            modelRouter?.routeToArticle(ref: ref)
        case let .success(.card(ref)):
            modelRouter?.routeToCard(ref: ref)
        case let .success(.web(url)):
            modelRouter?.routeToWeb(url: url)
        case let .success(.native(destination)):
            modelRouter?.routeToNative(destination)
        case .success(.communityPost), .success(.communityGroup):
            // 卡片详情内部只列 ARTICLE 条目，POST / GROUP 目标不会在此出现；若出现按不可用处理
            modelAction?.setPresentationError(.invalidTarget)
        case let .success(.activity(activityId)):
            // 卡片条目理论上不带 ACTIVITY，但目标链路仍需可解析（CR-027 §35.3）
            modelRouter?.routeToActivity(activityId: activityId)
        case .failure:
            modelAction?.setPresentationError(.invalidTarget)
        }
    }
}

private extension CommunityCardIntent {
    var currentCard: ExploreCardDetailViewState? {
        return modelState?.card
    }

    func loadFirstPage() {
        guard !cardId.isEmpty, !revisionId.isEmpty else {
            modelAction?.displayCardError(.contentUnavailable)
            return
        }
        isLoading = true
        isLoadingMore = false
        generation += 1
        let currentGeneration = generation
        modelAction?.displayLoading()

        service.loadCardDetail(cardId: cardId,
                               revisionId: revisionId,
                               cursor: nil,
                               pageSize: RealExploreService.defaultPageSize) { [weak self] result in
            guard let self = self else { return }
            self.onMain {
                guard currentGeneration == self.generation else { return }
                self.isLoading = false
                switch result {
                case let .success(card):
                    self.modelAction?.updateCard(card)
                case let .failure(failure):
                    self.modelAction?.displayCardError(failure)
                }
            }
        }
    }

    func onMain(_ action: @escaping () -> Void) {
        if Thread.isMainThread {
            action()
        } else {
            DispatchQueue.main.async(execute: action)
        }
    }
}
