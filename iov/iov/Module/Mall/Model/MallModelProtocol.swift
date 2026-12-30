//
//  MallModelProtocol.swift
//  iov
//
//  Created by hwyz_leo on 2024/9/1.
//

import SwiftUI

// MARK: - View State

protocol MallModelStateProtocol {
    var contentState: MallTypes.Model.ContentState { get }
    var channels: [MallChannelViewState] { get }
    var selectedChannelCode: String? { get }
    var channelBody: MallTypes.Model.ChannelBody { get }
    var banners: [MallBannerViewState] { get }
    var recommendProducts: [MallProductViewState] { get }
    var topics: [MallTopicViewState] { get }
    var categories: [MallCategoryViewState] { get }
    var selectedCategoryCode: String? { get }
    var products: [MallProductViewState] { get }
    var keyword: String { get }
    var sort: MallProductSort { get }
    var hasMoreRecommend: Bool { get }
    /// 首屏推荐位是否正在首次加载（用于区分「加载中」与「已加载但为空」）
    var isRecommendLoading: Bool { get }
    var hasMoreProducts: Bool { get }
    var isLoadingMore: Bool { get }
    var isRefreshing: Bool { get }
    var presentationError: MallFailure? { get }
}

// MARK: - Intent Action

protocol MallModelActionProtocol: MviModelActionProtocol {
    func displayLoading()
    func displayEmpty()
    func displayBlockingError(_ failure: MallFailure)
    func displayError(_ failure: MallFailure)
    func clearError()
    func updateChannels(_ channels: [MallChannelViewState], selectedCode: String, body: MallTypes.Model.ChannelBody)
    func updateChannelBody(_ body: MallTypes.Model.ChannelBody)
    /// 仅切换频道选中态（不重建频道列表）
    func selectChannel(code: String)
    func updateBanners(_ banners: [MallBannerViewState])
    func updateTopics(_ topics: [MallTopicViewState])
    func updateRecommend(products: [MallProductViewState], hasMore: Bool, append: Bool)
    func updateCategories(_ categories: [MallCategoryViewState], selectedCode: String?)
    /// 仅切换类目选中态（不重建类目树）
    func selectCategory(code: String?)
    func updateProducts(products: [MallProductViewState], hasMore: Bool, append: Bool)
    func updateQuery(keyword: String, sort: MallProductSort)
    func setLoadingMore(_ loading: Bool)
    func setRecommendLoading(_ loading: Bool)
    func setRefreshing(_ refreshing: Bool)
}

// MARK: - Route

protocol MallModelRouterProtocol: MviModelRouterProtocol {
    func routeToProduct(productId: String)
    func routeToTopic(topicId: String)
    func routeToCart()
    func routeToOrders()
    func routeToWeb(_ url: URL)
    func routeToNative(_ destination: AppNativeDestination)
}
