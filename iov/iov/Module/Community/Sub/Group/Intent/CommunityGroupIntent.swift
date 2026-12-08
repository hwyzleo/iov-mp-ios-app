//
//  CommunityGroupIntent.swift
//  iov
//
//  Created by CR IOS-APP-DSN-CR-026 on 2026/12/08.
//

import Foundation

final class CommunityGroupIntent: MviIntentProtocol {
    private weak var modelAction: CommunityGroupModelActionProtocol?
    private weak var modelRouter: CommunityGroupModelRouterProtocol?
    private weak var modelState: CommunityGroupModelStateProtocol?

    private let groupId: String
    private let service: CommunityServiceProtocol

    private var generation = 0
    private var isLoading = false
    private var isLoadingMore = false

    init(model: CommunityGroupModelActionProtocol & CommunityGroupModelRouterProtocol & CommunityGroupModelStateProtocol,
         groupId: String,
         service: CommunityServiceProtocol = RealCommunityService()) {
        self.modelAction = model
        self.modelRouter = model
        self.modelState = model
        self.groupId = groupId.trimmingCharacters(in: .whitespacesAndNewlines)
        self.service = service
    }

    func viewOnAppear() {
        guard modelState?.group == nil, !isLoading else { return }
        loadFirstScreen()
    }
}

extension CommunityGroupIntent: CommunityGroupIntentProtocol {

    func retry() {
        guard !isLoading else { return }
        loadFirstScreen()
    }

    func loadMorePosts() {
        guard let posts = modelState?.posts, posts.hasMore, !isLoadingMore, !isLoading else { return }
        isLoadingMore = true
        let currentGeneration = generation
        let nextPage = posts.page + 1
        modelAction?.beginLoadMore()

        service.loadGroupPosts(groupId: groupId,
                               page: nextPage,
                               size: CommunityPaging.pageSize) { [weak self] result in
            guard let self = self else { return }
            self.onMain {
                guard currentGeneration == self.generation else {
                    self.isLoadingMore = false
                    return
                }
                self.isLoadingMore = false
                guard self.modelState?.posts?.groupId == self.groupId else { return }
                switch result {
                case let .success(page):
                    self.modelAction?.appendPosts(page)
                case let .failure(failure):
                    self.modelAction?.displayPostsError(failure)
                }
            }
        }
    }

    func onTapPost(postId: String) {
        let trimmed = postId.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        modelRouter?.routeToCommunityPost(postId: trimmed)
    }

    func dismissPresentationError() {
        modelAction?.setPresentationError(nil)
    }
}

// MARK: - Private

private extension CommunityGroupIntent {

    func loadFirstScreen() {
        guard !groupId.isEmpty else {
            modelAction?.displayGroupError(.invalidArgument)
            return
        }
        isLoading = true
        generation += 1
        let currentGeneration = generation
        modelAction?.displayLoading()

        service.loadGroup(groupId: groupId) { [weak self] result in
            guard let self = self else { return }
            self.onMain {
                guard currentGeneration == self.generation else { return }
                self.isLoading = false
                switch result {
                case let .success(group):
                    self.modelAction?.applyGroup(group)
                case let .failure(failure):
                    self.modelAction?.displayGroupError(failure)
                }
            }
        }

        service.loadGroupPosts(groupId: groupId,
                               page: 0,
                               size: CommunityPaging.pageSize) { [weak self] result in
            guard let self = self else { return }
            self.onMain {
                guard currentGeneration == self.generation else { return }
                switch result {
                case let .success(page):
                    self.modelAction?.applyPosts(page)
                case let .failure(failure):
                    self.modelAction?.displayPostsError(failure)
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
