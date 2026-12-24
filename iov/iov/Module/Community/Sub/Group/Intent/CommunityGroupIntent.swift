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

    func onTapUser(_ userId: String) {
        let trimmed = userId.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        modelRouter?.routeToUserProfile(userId: trimmed)
    }

    /// 群帖子卡话题 chip（CR-041）：进入该话题帖子列表
    func onTapTopic(topicId: String, name: String?) {
        let trimmed = topicId.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        modelRouter?.routeToCommunityTopic(topicId: trimmed, name: name)
    }

    /// 关注 / 取关：状态以服务端返回为准，只回写该卡片的 `followed`
    func onTapFollow(userId: String) {
        let trimmed = userId.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        guard modelState?.followingUserIds.contains(trimmed) != true else { return }
        let isFollowed = modelState?.posts?.items.first { $0.userId == trimmed }?.followed ?? false
        modelAction?.beginFollow(userId: trimmed)
        let finish: (Result<CommunityFollowResultViewState, CommunityFailure>) -> Void = { [weak self] result in
            guard let self = self else { return }
            self.modelAction?.endFollow(userId: trimmed)
            switch result {
            case let .success(view):
                self.modelAction?.applyFollowResult(userId: trimmed, followed: view.followed)
                self.modelAction?.setPresentationError(nil)
            case let .failure(failure):
                if failure == .unauthorized {
                    AuthEnvironment.shared.handleSessionExpired()
                }
                self.modelAction?.setPresentationError(failure)
            }
        }
        if isFollowed {
            service.unfollow(targetUserId: trimmed, completion: finish)
        } else {
            service.follow(targetUserId: trimmed, completion: finish)
        }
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
