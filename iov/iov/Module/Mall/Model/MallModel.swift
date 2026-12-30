//
//  MallModel.swift
//  iov
//
//  Created by hwyz_leo on 2024/9/1.
//

import Combine
import SwiftUI

final class MallModel: ObservableObject, MallModelStateProtocol {

    @Published private(set) var contentState: MallTypes.Model.ContentState = .loading
    @Published private(set) var channels: [MallChannelViewState] = []
    @Published private(set) var selectedChannelCode: String?
    @Published private(set) var channelBody: MallTypes.Model.ChannelBody = .recommend
    @Published private(set) var banners: [MallBannerViewState] = []
    @Published private(set) var recommendProducts: [MallProductViewState] = []
    @Published private(set) var topics: [MallTopicViewState] = []
    @Published private(set) var categories: [MallCategoryViewState] = []
    @Published private(set) var selectedCategoryCode: String?
    @Published private(set) var products: [MallProductViewState] = []
    @Published private(set) var keyword: String = ""
    @Published private(set) var sort: MallProductSort = .default
    @Published private(set) var hasMoreRecommend = false
    @Published private(set) var isRecommendLoading = false
    @Published private(set) var hasMoreProducts = false
    @Published private(set) var isLoadingMore = false
    @Published private(set) var isRefreshing = false
    @Published private(set) var presentationError: MallFailure?


    private var loadedRecommendIds: Set<String> = []
    private var loadedProductIds: Set<String> = []
}

// MARK: - Action Protocol

extension MallModel: MallModelActionProtocol {

    func displayLoading() {
        contentState = .loading
        presentationError = nil
    }

    func displayEmpty() {
        contentState = .empty
    }

    func displayBlockingError(_ failure: MallFailure) {
        contentState = .error(failure)
    }

    func displayError(_ failure: MallFailure) {
        presentationError = failure
    }

    func displayError(text: String) {
        presentationError = .other(code: "", message: text)
    }

    func clearError() {
        presentationError = nil
    }

    func updateChannels(_ channels: [MallChannelViewState], selectedCode: String, body: MallTypes.Model.ChannelBody) {
        self.channels = channels
        self.selectedChannelCode = selectedCode
        self.channelBody = body
        contentState = .content
    }

    func updateChannelBody(_ body: MallTypes.Model.ChannelBody) {
        channelBody = body
    }

    func updateBanners(_ banners: [MallBannerViewState]) {
        self.banners = banners
    }

    func updateTopics(_ topics: [MallTopicViewState]) {
        self.topics = topics
    }

    func updateRecommend(products: [MallProductViewState], hasMore: Bool, append: Bool) {
        if append {
            let fresh = products.filter { loadedRecommendIds.insert($0.id).inserted }
            recommendProducts.append(contentsOf: fresh)
        } else {
            loadedRecommendIds = Set(products.map(\.id))
            recommendProducts = products
        }
        hasMoreRecommend = hasMore
    }

    func updateCategories(_ categories: [MallCategoryViewState], selectedCode: String?) {
        self.categories = categories
        selectedCategoryCode = selectedCode
    }

    func updateProducts(products: [MallProductViewState], hasMore: Bool, append: Bool) {
        if append {
            let fresh = products.filter { loadedProductIds.insert($0.id).inserted }
            self.products.append(contentsOf: fresh)
        } else {
            loadedProductIds = Set(products.map(\.id))
            self.products = products
        }
        hasMoreProducts = hasMore
    }

    func selectCategory(code: String?) {
        selectedCategoryCode = code
    }

    func selectChannel(code: String) {
        selectedChannelCode = code
    }

    func updateQuery(keyword: String, sort: MallProductSort) {
        self.keyword = keyword
        self.sort = sort
    }

    func setLoadingMore(_ loading: Bool) {
        isLoadingMore = loading
    }

    func setRecommendLoading(_ loading: Bool) {
        isRecommendLoading = loading
    }

    func setRefreshing(_ refreshing: Bool) {
        isRefreshing = refreshing
    }
}

// MARK: - Route

extension MallModel: MallModelRouterProtocol {
    func closeScreen() {}

    func routeToProduct(productId: String) {
        AppRouter.shared.push(.mall(.product(productId: productId)))
    }

    func routeToTopic(topicId: String) {
        AppRouter.shared.push(.mall(.topic(topicId: topicId)))
    }

    func routeToCart() {
        AppRouter.shared.push(.mall(.cart))
    }

    func routeToOrders() {
        AppRouter.shared.push(.mall(.orders))
    }

    func routeToWeb(_ url: URL) {
        AppRouter.shared.present(.mall(.web(url: url)))
    }

    func routeToNative(_ destination: AppNativeDestination) {
        guard let route = AppNativeRouteRegistry.production.appRoute(for: destination) else { return }
        AppRouter.shared.push(route)
    }
}
