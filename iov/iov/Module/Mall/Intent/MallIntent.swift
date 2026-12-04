//
//  MallIntent.swift
//  iov
//
//  Created by hwyz_leo on 2024/9/1.
//

import Foundation

/// 商城首页意图：频道编排、主体内容加载、分页与目标解析。
///
/// 纪律：
/// - 一次用户动作只发必要请求；重复点击 / 正在加载时零请求（防重复）；
/// - 每次频道 / 类目 / 关键词 / 排序变化递增生产代次，迟到响应必须丢弃；
/// - 页面不构造 URL、不比较错误码字符串。
class MallIntent: MviIntentProtocol {

    private weak var modelAction: MallModelActionProtocol?
    private weak var modelRouter: MallModelRouterProtocol?

    private let service: MallServiceProtocol
    private let targetResolver: MallTargetResolver

    private var didLoad = false
    private var generation = 0
    private var selectedChannelCode: String?
    private var selectedCategoryCode: String?
    private var keyword = ""
    private var sort: MallProductSort = .default

    private var recommendPage = 0
    private var recommendTotal: Int64 = 0
    private var recommendLoaded = 0
    private var productsPage = 0
    private var productsTotal: Int64 = 0
    private var productsLoaded = 0

    private var recommendLoading = false
    private var productsLoading = false
    private var refreshing = false

    init(model: MallModelActionProtocol & MallModelRouterProtocol,
         service: MallServiceProtocol = RealMallService(),
         targetResolver: MallTargetResolver = MallTargetResolver()) {
        self.modelAction = model
        self.modelRouter = model
        self.service = service
        self.targetResolver = targetResolver
    }

    /// 页面出现（只加载一次，切 Tab 回来不重复请求）
    func viewOnAppear() {
        guard !didLoad else { return }
        didLoad = true
        loadChannels(initial: true)
    }

    // MARK: - 下拉刷新

    func onRefresh() {
        guard !refreshing else { return }
        refreshing = true
        loadChannels(initial: false)
    }
}

extension MallIntent: MallIntentProtocol {

    func onSelectChannel(code: String) {
        guard code != selectedChannelCode else { return }
        selectedChannelCode = code
        selectedCategoryCode = nil
        keyword = ""
        let gen = beginGeneration()
        let body = bodyMode(channel: code)
        modelAction?.updateQuery(keyword: keyword, sort: sort)
        // 选中态必须回写 model，否则频道标签高亮会停在旧频道（点「分类」高亮还在「推荐」）
        modelAction?.selectChannel(code: code)
        modelAction?.updateChannelBody(body)
        modelAction?.updateCategories([], selectedCode: nil)
        modelAction?.updateProducts(products: [], hasMore: false, append: false)
        loadBody(gen: gen, initialForBody: true)
    }

    func onSelectCategory(code: String) {
        guard code != selectedCategoryCode else { return }
        selectedCategoryCode = code
        modelAction?.selectCategory(code: code)
        let gen = beginGeneration()
        productsPage = 0
        productsTotal = 0
        productsLoaded = 0
        loadProducts(page: 0, append: false, gen: gen, refreshingAfter: false)
    }

    func onSubmitSearch(text: String) {
        let trimmed = text.trimmingCharacters(in: .whitespacesAndNewlines)
        guard trimmed != keyword else { return }
        keyword = trimmed
        modelAction?.updateQuery(keyword: keyword, sort: sort)
        let gen = beginGeneration()
        if trimmed.isEmpty {
            modelAction?.updateChannelBody(bodyMode(channel: selectedChannelCode))
            modelAction?.updateProducts(products: [], hasMore: false, append: false)
            loadBody(gen: gen, initialForBody: true)
        } else {
            modelAction?.updateChannelBody(.search)
            modelAction?.updateProducts(products: [], hasMore: false, append: false)
            productsPage = 0
            productsTotal = 0
            productsLoaded = 0
            loadProducts(page: 0, append: false, gen: gen, refreshingAfter: false)
        }
    }

    func onClearSearch() {
        onSubmitSearch(text: "")
    }

    func onSelectSort(_ sort: MallProductSort) {
        guard sort != self.sort else { return }
        self.sort = sort
        modelAction?.updateQuery(keyword: keyword, sort: sort)
        let gen = beginGeneration()
        productsPage = 0
        productsTotal = 0
        productsLoaded = 0
        loadProducts(page: 0, append: false, gen: gen, refreshingAfter: false)
    }

    func onLoadMore() {
        let gen = generation
        if bodyMode(channel: selectedChannelCode) == .recommend && keyword.isEmpty {
            guard recommendLoading == false, hasMoreRecommend else { return }
            loadRecommend(page: recommendPage + 1, append: true, gen: gen, refreshingAfter: false)
        } else {
            guard productsLoading == false, hasMoreProducts else { return }
            loadProducts(page: productsPage + 1, append: true, gen: gen, refreshingAfter: false)
        }
    }

    func onTapProduct(id: String) {
        guard !id.isEmpty else { return }
        modelRouter?.routeToProduct(productId: id)
    }

    func onTapTopic(id: String) {
        guard !id.isEmpty else { return }
        modelRouter?.routeToTopic(topicId: id)
    }

    func onTapBanner(target: MallTargetViewState) {
        switch targetResolver.resolve(target) {
        case let .success(command):
            switch command {
            case let .product(productId):
                modelRouter?.routeToProduct(productId: productId)
            case let .topic(topicId):
                modelRouter?.routeToTopic(topicId: topicId)
            case let .web(url):
                modelRouter?.routeToWeb(url)
            case .native:
                // 生产注册表为空：未登记的原生路由一律不可用
                modelAction?.displayError(.contentUnavailable)
            }
        case .failure:
            modelAction?.displayError(.contentUnavailable)
        }
    }

    func onTapCart() {
        modelRouter?.routeToCart()
    }

    func onTapOrders() {
        modelRouter?.routeToOrders()
    }

    func onDismissError() {
        modelAction?.clearError()
    }
}

// MARK: - 加载编排

private extension MallIntent {

    var hasMoreRecommend: Bool { Int64(recommendLoaded) < recommendTotal }
    var hasMoreProducts: Bool { Int64(productsLoaded) < productsTotal }

    func beginGeneration() -> Int {
        generation += 1
        return generation
    }

    func isCurrent(_ gen: Int) -> Bool { gen == generation }

    /// 频道主体模式：关键词优先；`RECOMMEND` / `CATEGORY` 为预置频道，其它频道走商品列表
    func bodyMode(channel: String?) -> MallTypes.Model.ChannelBody {
        if !keyword.isEmpty { return .search }
        switch (channel ?? "").uppercased() {
        case "RECOMMEND": return .recommend
        case "CATEGORY": return .category
        default: return .products
        }
    }

    func loadChannels(initial: Bool) {
        let gen = beginGeneration()
        if initial {
            modelAction?.displayLoading()
        } else {
            modelAction?.setRefreshing(true)
        }
        service.channels { [weak self] result in
            guard let self = self, self.isCurrent(gen) else { return }
            switch result {
            case let .failure(failure):
                self.refreshing = false
                self.modelAction?.setRefreshing(false)
                if initial {
                    self.modelAction?.displayBlockingError(failure)
                } else {
                    self.modelAction?.displayError(failure)
                }
            case let .success(dtos):
                let channels = MallViewStateMapper.channels(dtos)
                guard !channels.isEmpty else {
                    self.refreshing = false
                    self.modelAction?.setRefreshing(false)
                    self.modelAction?.displayEmpty()
                    return
                }
                let selected = self.selectedChannelCode.flatMap { code in
                    channels.contains(where: { $0.code == code }) ? code : nil
                } ?? channels[0].code
                self.selectedChannelCode = selected
                self.selectedCategoryCode = nil
                self.modelAction?.updateChannels(channels,
                                                 selectedCode: selected,
                                                 body: self.bodyMode(channel: selected))
                self.loadBody(gen: gen, initialForBody: !initial)
            }
        }
    }

    func loadBody(gen: Int, initialForBody: Bool) {
        switch bodyMode(channel: selectedChannelCode) {
        case .recommend:
            loadBanners(gen: gen)
            loadTopics(gen: gen)
            recommendPage = 0
            recommendTotal = 0
            recommendLoaded = 0
            loadRecommend(page: 0, append: false, gen: gen, refreshingAfter: true)
        case .category:
            loadCategories(gen: gen)
        case .products, .search:
            productsPage = 0
            productsTotal = 0
            productsLoaded = 0
            loadProducts(page: 0, append: false, gen: gen, refreshingAfter: true)
        }
    }

    func loadBanners(gen: Int) {
        service.banners { [weak self] result in
            guard let self = self, self.isCurrent(gen) else { return }
            switch result {
            case let .failure(failure):
                self.modelAction?.displayError(failure)
            case let .success(dtos):
                self.modelAction?.updateBanners(MallViewStateMapper.banners(dtos))
            }
        }
    }

    func loadTopics(gen: Int) {
        service.topics { [weak self] result in
            guard let self = self, self.isCurrent(gen) else { return }
            switch result {
            case let .failure(failure):
                self.modelAction?.displayError(failure)
            case let .success(dtos):
                self.modelAction?.updateTopics(MallViewStateMapper.topics(dtos))
            }
        }
    }

    func loadRecommend(page: Int, append: Bool, gen: Int, refreshingAfter: Bool) {
        guard !recommendLoading else { return }
        recommendLoading = true
        modelAction?.setLoadingMore(true)
        if !append { modelAction?.setRecommendLoading(true) }
        service.recommendProducts(page: page, size: MallPaging.pageSize) { [weak self] result in
            guard let self = self else { return }
            self.recommendLoading = false
            self.modelAction?.setLoadingMore(false)
            self.modelAction?.setRecommendLoading(false)
            guard self.isCurrent(gen) else { return }
            switch result {
            case let .failure(failure):
                self.modelAction?.displayError(failure)
                if refreshingAfter { self.finishRefresh() }
            case let .success(dto):
                let products = MallViewStateMapper.recommendProducts(dto.items ?? [])
                self.recommendPage = page
                self.recommendTotal = dto.total ?? Int64((append ? self.recommendLoaded : 0) + products.count)
                self.recommendLoaded = (append ? self.recommendLoaded : 0) + products.count
                self.modelAction?.updateRecommend(products: products,
                                                  hasMore: self.hasMoreRecommend,
                                                  append: append)
                if refreshingAfter { self.finishRefresh() }
            }
        }
    }

    func loadCategories(gen: Int) {
        service.categories { [weak self] result in
            guard let self = self, self.isCurrent(gen) else { return }
            switch result {
            case let .failure(failure):
                self.modelAction?.displayError(failure)
                self.productsPage = 0
                self.productsTotal = 0
                self.productsLoaded = 0
                self.loadProducts(page: 0, append: false, gen: gen, refreshingAfter: true)
            case let .success(dtos):
                let categories = MallViewStateMapper.categories(dtos)
                self.modelAction?.updateCategories(categories, selectedCode: nil)
                self.productsPage = 0
                self.productsTotal = 0
                self.productsLoaded = 0
                self.loadProducts(page: 0, append: false, gen: gen, refreshingAfter: true)
            }
        }
    }

    func loadProducts(page: Int, append: Bool, gen: Int, refreshingAfter: Bool) {
        guard !productsLoading else { return }
        productsLoading = true
        modelAction?.setLoadingMore(true)
        let mode = bodyMode(channel: selectedChannelCode)
        let categoryCode: String? = mode == .category ? selectedCategoryCode : nil
        let keywordFilter: String? = mode == .search ? keyword : nil
        service.products(categoryCode: categoryCode,
                         keyword: keywordFilter,
                         sort: sort,
                         page: page,
                         size: MallPaging.pageSize) { [weak self] result in
            guard let self = self else { return }
            self.productsLoading = false
            self.modelAction?.setLoadingMore(false)
            guard self.isCurrent(gen) else { return }
            switch result {
            case let .failure(failure):
                self.modelAction?.displayError(failure)
                if refreshingAfter { self.finishRefresh() }
            case let .success(dto):
                let products = MallViewStateMapper.products(dto.items ?? [])
                self.productsPage = page
                self.productsTotal = dto.total ?? Int64((append ? self.productsLoaded : 0) + products.count)
                self.productsLoaded = (append ? self.productsLoaded : 0) + products.count
                self.modelAction?.updateProducts(products: products,
                                                 hasMore: self.hasMoreProducts,
                                                 append: append)
                if refreshingAfter { self.finishRefresh() }
            }
        }
    }

    func finishRefresh() {
        refreshing = false
        modelAction?.setRefreshing(false)
    }
}
