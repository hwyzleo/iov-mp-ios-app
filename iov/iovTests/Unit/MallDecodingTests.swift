//
//  MallDecodingTests.swift
//  iovTests
//
//  Created by CR IOS-APP-DSN-CR-018 on 2026/12/03.
//

import XCTest
@testable import iov

/// TC-018-1 / TC-018-3 / TC-018-5：DTO 解码、金额分→元、可选字段缺失、媒体降级。
final class MallDecodingTests: XCTestCase {

    // MARK: - TC-018-1 DTO 解码

    func testDecodesChannelsBannersCategories() {
        let channels = decodeMall([MallChannel].self, from: [mallChannelJSON("RECOMMEND", "推荐")])
        XCTAssertEqual(channels.first?.channelCode, "RECOMMEND")
        XCTAssertEqual(MallViewStateMapper.channels(channels).map(\.name), ["推荐"])

        let banners = decodeMall([MallBanner].self, from: [mallBannerJSON("b-1")])
        let bannerStates = MallViewStateMapper.banners(banners)
        XCTAssertEqual(bannerStates.first?.target, .product("p-1"))
        XCTAssertEqual(bannerStates.first?.imageURL?.absoluteString, "https://cdn.example/banner.webp")

        let children = [mallCategoryJSON("c-2", "服饰")]
        let categories = decodeMall([MallCategory].self, from: [mallCategoryJSON("c-1", "一级", children: children)])
        let categoryStates = MallViewStateMapper.categories(categories)
        XCTAssertEqual(categoryStates.first?.code, "c-1")
        XCTAssertEqual(categoryStates.first?.children.first?.code, "c-2")
    }

    func testDecodesProductsRecommendTopicsAndDetail() {
        let pagePayload = mallPageJSON(items: [mallProductSummaryJSON("p-1", "商品")], total: 1)
        let page = decodeMall(MallPageResult<MallProductSummary>.self, from: pagePayload)
        XCTAssertEqual(page.total, 1)
        XCTAssertEqual(MallViewStateMapper.products(page.items ?? []).first?.id, "p-1")

        let slotPayload: [String: Any] = ["slotId": "s-1", "productId": "p-1", "product": mallProductSummaryJSON("p-1", "商品")]
        let slots = decodeMall([MallRecommendSlot].self, from: [slotPayload])
        XCTAssertEqual(MallViewStateMapper.recommendProducts(slots).first?.id, "p-1")

        let topics = decodeMall([MallTopic].self, from: [["topicId": "t-1", "name": "专题", "image": mallImageJSON("https://cdn.example/t.webp")]])
        XCTAssertEqual(MallViewStateMapper.topics(topics).first?.id, "t-1")

        let detailPayload: [String: Any] = [
            "topicId": "t-1", "name": "专题", "summary": "简介",
            "products": [mallProductSummaryJSON("p-2", "商品二")]
        ]
        let topicDetail = decodeMall(MallTopicDetail.self, from: detailPayload)
        XCTAssertEqual(MallViewStateMapper.topicDetail(topicDetail)?.products.first?.id, "p-2")

        let detail = decodeMall(MallProductDetail.self, from: mallProductDetailJSON("p-1"))
        let state = MallViewStateMapper.productDetail(detail)
        XCTAssertEqual(state?.imageURLs.count, 2)
        XCTAssertEqual(state?.bodyHTML, "<p>详情</p>")
        XCTAssertTrue(state?.hasBody == true)
    }

    func testDecodesCartAddressOrderAndDefaults() {
        let cartPayload = mallCartJSON(items: [mallCartItemJSON("i-1")], totalQuantity: 2, totalAmount: 20_000)
        let cart = MallViewStateMapper.cart(decodeMall(MallCart.self, from: cartPayload))
        XCTAssertEqual(cart.items.first?.quantity, 2)
        XCTAssertEqual(cart.totalAmountFen, 20_000)
        XCTAssertEqual(cart.totalAmountText, "¥200.00")

        let addresses = decodeMall([MallAddress].self, from: [mallAddressJSON("a-1", isDefault: true)])
        let address = MallViewStateMapper.addresses(addresses).first
        XCTAssertTrue(address?.isDefault == true)
        XCTAssertEqual(address?.fullAddress, "北京市 北京市 朝阳区 某路 1 号")

        let order = MallViewStateMapper.order(decodeMall(MallOrder.self, from: mallOrderJSON("o-1")))
        XCTAssertEqual(order?.status, .pendingPayment)
        XCTAssertEqual(order?.items.first?.quantity, 2)
        XCTAssertTrue(order?.hasAddressSnapshot == true)

        // 可选字段缺失不抛错
        let minimal = decodeMall(MallOrder.self, from: ["orderId": "o-2", "status": "PAID"])
        XCTAssertEqual(MallViewStateMapper.order(minimal)?.status, .paid)
        XCTAssertEqual(MallViewStateMapper.order(minimal)?.items.count, 0)
        XCTAssertFalse(MallViewStateMapper.order(minimal)?.hasAddressSnapshot == true)
    }

    func testUnknownOrderStatusDoesNotBecomePaid() {
        let order = MallViewStateMapper.order(decodeMall(MallOrder.self, from: mallOrderJSON("o-1", status: "WHATEVER")))
        guard case .unknown = order?.status else {
            return XCTFail("unknown status must stay unknown")
        }
        XCTAssertFalse(order?.status.canPay == true)
        XCTAssertFalse(order?.status.canCancel == true)
    }

    // MARK: - TC-018-3 金额与时间

    func testMoneyConversionIsExactAndLocaleFree() {
        XCTAssertEqual(MallMoney.yuan(fromFen: 12_345), Decimal(string: "123.45"))
        XCTAssertEqual(MallMoney.amountString(fen: 0), "0.00")
        XCTAssertEqual(MallMoney.amountString(fen: 5), "0.05")
        XCTAssertEqual(MallMoney.amountString(fen: 100), "1.00")
        XCTAssertEqual(MallMoney.amountString(fen: 123_456_789), "1,234,567.89")
        XCTAssertEqual(MallMoney.amountString(fen: -100), "-1.00")
        XCTAssertEqual(MallMoney.display(fen: 20_000), "¥200.00")
        XCTAssertNil(MallMoney.display(fen: nil))
    }

    func testOriginalPriceOnlyShownWhenGreaterThanPrice() {
        let discounted = MallProductViewState(id: "p", title: "t", summary: nil,
                                              priceFen: 100, originalPriceFen: 200, coverURL: nil)
        XCTAssertTrue(discounted.showsOriginalPrice)
        let equal = MallProductViewState(id: "p", title: "t", summary: nil,
                                         priceFen: 200, originalPriceFen: 200, coverURL: nil)
        XCTAssertFalse(equal.showsOriginalPrice)
        let missing = MallProductViewState(id: "p", title: "t", summary: nil,
                                           priceFen: 200, originalPriceFen: nil, coverURL: nil)
        XCTAssertFalse(missing.showsOriginalPrice)
    }

    // MARK: - TC-018-5 媒体与富文本降级

    func testInsecureOrInvalidMediaFallsBackWithoutCrash() {
        let payload: [String: Any] = [
            "productId": "p-1",
            "title": "商品",
            "images": [mallImageJSON("http://cdn.example/a.webp"),
                       mallImageJSON(nil),
                       mallImageJSON("not a url")]
        ]
        let detail = decodeMall(MallProductDetail.self, from: payload)
        XCTAssertEqual(MallViewStateMapper.productDetail(detail)?.imageURLs.count, 0)
        XCTAssertNil(MallViewStateMapper.secureURL("http://x"))
        XCTAssertNil(MallViewStateMapper.secureURL(""))
        XCTAssertNotNil(MallViewStateMapper.secureURL("https://x/a.webp"))
    }

    func testPlainTextHTMLFallback() {
        XCTAssertEqual(MallViewStateMapper.plainText(fromHTML: "<p>hello&nbsp;world</p>"),
                       "hello world")
        XCTAssertEqual(MallViewStateMapper.plainText(fromHTML: "<div>a<br/>b</div>"), "a b")
    }

    func testNonHTMLBodyIsTreatableAsText() {
        let detail = decodeMall(MallProductDetail.self, from: mallProductDetailJSON("p-1", body: "纯文本详情", contentType: "text/plain"))
        let state = MallViewStateMapper.productDetail(detail)
        XCTAssertNil(state?.bodyHTML)
        XCTAssertEqual(state?.bodyText, "纯文本详情")
    }
}
