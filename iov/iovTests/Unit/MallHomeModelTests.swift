//
//  MallHomeModelTests.swift
//  iovTests
//
//  Created by CR IOS-APP-DSN-CR-018 on 2026/12/03.
//

import Combine
import XCTest
@testable import iov

/// TC-018-4：频道 / 推荐 / 分类组装、空态、错误态、分页去重与目标路由。
final class MallHomeModelTests: XCTestCase {

    private var model: MallModel!
    private var service: FakeMallService!
    private var intent: MallIntent!
    private var routes: [MallRouter.ScreenType] = []
    private var cancellable: AnyCancellable?

    override func setUp() {
        super.setUp()
        model = MallModel()
        service = FakeMallService()
        intent = MallIntent(model: model, service: service)
        routes = []
        cancellable = model.routerSubject.screen.sink { [weak self] screen in
            self?.routes.append(screen)
        }
    }

    override func tearDown() {
        cancellable?.cancel()
        cancellable = nil
        intent = nil
        service = nil
        model = nil
        super.tearDown()
    }

    // MARK: - 首屏

    func testInitialLoadBuildsRecommendChannel() {
        service.channelsResult = .success(channels([("RECOMMEND", "推荐"), ("CATEGORY", "分类")]))
        service.bannersResult = .success(banners([("b-1", "促销")]))
        service.topicsResult = .success(topics([("t-1", "专题")]))
        service.recommendResults = [.success(page(slots: [("s-1", "p-1"), ("s-2", "p-2")], total: 2))]

        intent.viewOnAppear()

        XCTAssertEqual(model.contentState, .content)
        XCTAssertEqual(model.channels.map(\.code), ["RECOMMEND", "CATEGORY"])
        XCTAssertEqual(model.selectedChannelCode, "RECOMMEND")
        XCTAssertEqual(model.channelBody, .recommend)
        XCTAssertEqual(model.banners.count, 1)
        XCTAssertEqual(model.topics.count, 1)
        XCTAssertEqual(model.recommendProducts.map(\.id), ["p-1", "p-2"])
        XCTAssertFalse(model.hasMoreRecommend)
    }

    func testInitialLoadOnlyOnce() {
        service.channelsResult = .success(channels([("RECOMMEND", "推荐")]))
        intent.viewOnAppear()
        intent.viewOnAppear()
        XCTAssertEqual(service.channelsCallCount, 1)
    }

    func testEmptyChannelsShowsEmptyState() {
        service.channelsResult = .success([])
        intent.viewOnAppear()
        XCTAssertEqual(model.contentState, .empty)
    }

    func testChannelFailureShowsBlockingError() {
        service.channelsResult = .failure(.temporarilyUnavailable)
        intent.viewOnAppear()
        XCTAssertEqual(model.contentState, .error(.temporarilyUnavailable))
    }

    func testRecommendFailureIsNonBlocking() {        service.channelsResult = .success(channels([("RECOMMEND", "推荐")]))
        service.recommendResults = [.failure(.network)]
        intent.viewOnAppear()

        XCTAssertEqual(model.contentState, .content)
        XCTAssertEqual(model.presentationError, .network)
        XCTAssertTrue(model.recommendProducts.isEmpty)
        XCTAssertFalse(model.isRecommendLoading)
    }

    /// 云端没有配置推荐位时（items 为空），必须落到「已加载且为空」而不是永久的加载中
    func testEmptyRecommendIsLoadedNotLoading() {
        service.channelsResult = .success(channels([("RECOMMEND", "推荐")]))
        service.recommendResults = [.success(page(slots: [], total: 0))]

        intent.viewOnAppear()

        XCTAssertEqual(model.contentState, .content)
        XCTAssertTrue(model.recommendProducts.isEmpty)
        XCTAssertFalse(model.isRecommendLoading)
        XCTAssertNil(model.presentationError)
    }

    // MARK: - 频道与类目

    func testSelectCategoryChannelLoadsCategoriesAndUnfilteredProducts() {
        service.channelsResult = .success(channels([("RECOMMEND", "推荐"), ("CATEGORY", "分类")]))
        service.categoriesResult = .success(categories([
            ("c-1", "服饰", [("c-1-1", "卫衣")]),
            ("c-2", "家居", [])
        ]))
        service.productsResults = [.success(page(products: [("p-1", "商品")], total: 1))]

        intent.viewOnAppear()
        intent.onSelectChannel(code: "CATEGORY")

        XCTAssertEqual(model.channelBody, .category)
        XCTAssertEqual(model.categories.map(\.code), ["c-1", "c-2"])
        XCTAssertEqual(service.productCalls.count, 1)
        XCTAssertNil(service.productCalls[0].categoryCode)
        XCTAssertEqual(model.products.map(\.id), ["p-1"])
    }

    /// 切换频道后，频道标签高亮（selectedChannelCode）必须跟着变，不能停在旧频道
    func testSelectChannelUpdatesSelectedChannelState() {
        service.channelsResult = .success(channels([("RECOMMEND", "推荐"), ("CATEGORY", "分类")]))
        service.categoriesResult = .success(categories([("c-1", "服饰", [])]))
        service.productsResults = [.success(page(products: [], total: 0))]

        intent.viewOnAppear()
        XCTAssertEqual(model.selectedChannelCode, "RECOMMEND")

        intent.onSelectChannel(code: "CATEGORY")

        XCTAssertEqual(model.selectedChannelCode, "CATEGORY")
        XCTAssertEqual(model.channelBody, .category)
    }

    func testSelectCategoryPassesCategoryCodeAndIgnoresDuplicate() {
        service.channelsResult = .success(channels([("CATEGORY", "分类")]))
        service.categoriesResult = .success(categories([("c-1", "服饰", [])]))
        service.productsResults = [.success(page(products: [], total: 0)),
                                   .success(page(products: [("p-9", "卫衣")], total: 1))]

        intent.viewOnAppear()
        intent.onSelectCategory(code: "c-1")
        intent.onSelectCategory(code: "c-1")

        XCTAssertEqual(service.productCalls.count, 2)
        XCTAssertEqual(service.productCalls[1].categoryCode, "c-1")
        XCTAssertEqual(model.selectedCategoryCode, "c-1")
    }

    // MARK: - 搜索与排序

    func testSearchUsesKeywordAndClearsCategory() {
        service.channelsResult = .success(channels([("CATEGORY", "分类")]))
        service.categoriesResult = .success(categories([("c-1", "服饰", [])]))
        service.productsResults = [.success(page(products: [], total: 0)),
                                   .success(page(products: [("p-1", "帐篷")], total: 1))]

        intent.viewOnAppear()
        intent.onSelectCategory(code: "c-1")
        intent.onSubmitSearch(text: "  帐篷 ")

        XCTAssertEqual(model.channelBody, .search)
        XCTAssertEqual(model.keyword, "帐篷")
        XCTAssertEqual(service.productCalls.last?.keyword, "帐篷")
        XCTAssertNil(service.productCalls.last?.categoryCode)
    }

    func testSortChangeRefetchesFirstPage() {
        service.channelsResult = .success(channels([("RECOMMEND", "推荐")]))
        service.productsResults = [.success(page(products: [], total: 0)),
                                   .success(page(products: [], total: 0))]

        intent.viewOnAppear()
        intent.onSelectSort(.priceDesc)

        XCTAssertEqual(model.sort, .priceDesc)
        XCTAssertEqual(service.productCalls.last?.sort, .priceDesc)
        XCTAssertEqual(service.productCalls.last?.page, 0)
    }

    // MARK: - 分页

    func testLoadMoreAppendsWithoutDuplicates() {
        service.channelsResult = .success(channels([("RECOMMEND", "推荐")]))
        service.recommendResults = [
            .success(page(slots: [("s-1", "p-1"), ("s-2", "p-2")], total: 3)),
            .success(page(slots: [("s-2", "p-2"), ("s-3", "p-3")], total: 3))
        ]

        intent.viewOnAppear()
        XCTAssertTrue(model.hasMoreRecommend)
        intent.onLoadMore()

        XCTAssertEqual(service.recommendCalls.map(\.page), [0, 1])
        XCTAssertEqual(model.recommendProducts.map(\.id), ["p-1", "p-2", "p-3"])
        XCTAssertEqual(Set(model.recommendProducts.map(\.id)).count, 3)
    }

    func testLoadMoreIsIgnoredWithoutMorePages() {
        service.channelsResult = .success(channels([("RECOMMEND", "推荐")]))
        service.recommendResults = [.success(page(slots: [("s-1", "p-1")], total: 1))]

        intent.viewOnAppear()
        intent.onLoadMore()

        XCTAssertEqual(service.recommendCalls.count, 1)
    }

    // MARK: - 目标路由

    func testBannerTapRoutesProduct() {
        intent.onTapBanner(target: .product("p-1"))
        guard case let .product(productId) = routes.last else {
            return XCTFail("expected product route")
        }
        XCTAssertEqual(productId, "p-1")
    }

    func testInvalidBannerShowsContentUnavailable() {
        intent.onTapBanner(target: .invalid)
        XCTAssertEqual(model.presentationError, .contentUnavailable)
        XCTAssertTrue(routes.isEmpty)
    }

    func testCartAndOrdersRouting() {
        intent.onTapCart()
        intent.onTapOrders()

        XCTAssertEqual(routes.count, 2)
        if case .cart = routes[0] {} else { XCTFail("expected cart route") }
        if case .orders = routes[1] {} else { XCTFail("expected orders route") }
    }

    // MARK: - 夹具构造

    private func channels(_ items: [(String, String)]) -> [MallChannel] {
        items.map { decodeMall(MallChannel.self, from: mallChannelJSON($0.0, $0.1)) }
    }

    private func banners(_ items: [(String, String)]) -> [MallBanner] {
        items.map { decodeMall(MallBanner.self, from: mallBannerJSON($0.0, title: $0.1)) }
    }

    private func topics(_ items: [(String, String)]) -> [MallTopic] {
        items.map { decodeMall(MallTopic.self, from: ["topicId": $0.0, "name": $0.1]) }
    }

    private func categories(_ items: [(String, String, [(String, String)])]) -> [MallCategory] {
        items.map { item in
            decodeMall(MallCategory.self, from: mallCategoryJSON(item.0, item.1, children: item.2.map {
                mallCategoryJSON($0.0, $0.1)
            }))
        }
    }

    private func products(_ items: [(String, String)]) -> [MallProductSummary] {
        items.map { decodeMall(MallProductSummary.self, from: mallProductSummaryJSON($0.0, $0.1)) }
    }

    private func slots(_ items: [(String, String)]) -> [MallRecommendSlot] {
        items.map { slot in
            decodeMall(MallRecommendSlot.self, from: [
                "slotId": slot.0,
                "productId": slot.1,
                "product": mallProductSummaryJSON(slot.1, "商品")
            ])
        }
    }

    private func page(products items: [(String, String)], total: Int) -> MallPageResult<MallProductSummary> {
        decodeMall(MallPageResult<MallProductSummary>.self,
                   from: mallPageJSON(items: products(items).map { productJSON($0) }, total: total))
    }

    private func page(slots items: [(String, String)], total: Int) -> MallPageResult<MallRecommendSlot> {
        decodeMall(MallPageResult<MallRecommendSlot>.self,
                   from: mallPageJSON(items: slots(items).map {
                       ["slotId": $0.slotId ?? "", "productId": $0.productId ?? "", "product": mallProductSummaryJSON($0.productId ?? "p", "商品")]
                   }, total: total))
    }

    private func productJSON(_ product: MallProductSummary) -> [String: Any] {
        var payload: [String: Any] = ["productId": product.productId ?? "", "title": product.title ?? ""]
        if let price = product.price { payload["price"] = price }
        return payload
    }
}
