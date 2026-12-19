//
//  SaleModelMediaTests.swift
//  iovTests
//
//  Created by CR IOS-APP-DSN-CR-017 on 2026/12/3.
//
//  TC-017-1 SaleModelMp 解码契约（video / video_cover 下划线映射、缺省、空串、共存）
//  TC-017-2 媒体优先级与降级（视频 → 图片 → 占位，非法 URL 降级）
//  TC-017-3 播放配置（自动播放 / 循环 / 静音）与源码纪律（切换释放、无 mock 媒体）
//
//  依据 IOS-APP-DSN-CR-017 §25.7 / IOS-APP-REQ-CR-017 附录 N.4
//

import XCTest
@testable import iov

final class SaleModelMediaTests: XCTestCase {

    private let decoder = TspManager.makeDecoder()

    /// 仓库根：<repo>/（含 iov/ 工作区目录与 AGENTS.md）
    static let repoRoot: URL = {
        URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()   // Unit
            .deletingLastPathComponent()   // iovTests
            .deletingLastPathComponent()   // iov（工作区）
            .deletingLastPathComponent()   // 仓库根
    }()

    static let appRoot: URL = repoRoot.appendingPathComponent("iov").appendingPathComponent("iov")

    private func source(_ relativePath: String) throws -> String {
        try String(contentsOf: Self.appRoot.appendingPathComponent(relativePath), encoding: .utf8)
    }

    private func decodeSaleModels(_ json: String) throws -> [SaleModelMp] {
        let response = try decoder.decode(TspResponse<[SaleModelMp]>.self, from: Data(json.utf8))
        return try XCTUnwrap(response.data, "SaleModelMp 数组必须解码成功")
    }

    // MARK: - TC-017-1 解码契约

    func testDecodesVideoAndVideoCoverWithSnakeCaseMapping() throws {
        let models = try decodeSaleModels("""
        { "code": "000000", "message": "ok", "data": [{
            "saleModelCode": "HC",
            "modelName": "寒川",
            "video": "https://assets.example.com/models/hc.mp4",
            "video_cover": "https://assets.example.com/models/hc.jpg"
        }] }
        """)
        XCTAssertEqual(models.count, 1)
        XCTAssertEqual(models[0].video, "https://assets.example.com/models/hc.mp4")
        // 下划线键必须映射到 videoCover，而不是被静默丢弃
        XCTAssertEqual(models[0].videoCover, "https://assets.example.com/models/hc.jpg")
        XCTAssertNil(models[0].images)
    }

    func testDecodesWhenVideoFieldsAreAbsent() throws {
        let models = try decodeSaleModels("""
        { "code": "000000", "message": "ok", "data": [{
            "saleModelCode": "HC",
            "modelName": "寒川",
            "images": ["https://assets.example.com/models/hc-1.jpg"]
        }] }
        """)
        XCTAssertNil(models[0].video)
        XCTAssertNil(models[0].videoCover)
        XCTAssertEqual(models[0].images?.count, 1)
    }

    func testDecodesWhenVideoFieldsAreNullOrEmpty() throws {
        let models = try decodeSaleModels("""
        { "code": "000000", "message": "ok", "data": [
            { "saleModelCode": "A", "modelName": "A", "video": null, "video_cover": null },
            { "saleModelCode": "B", "modelName": "B", "video": "", "video_cover": "  " }
        ] }
        """)
        XCTAssertNil(models[0].video)
        XCTAssertNil(models[0].videoCover)
        XCTAssertEqual(models[1].video, "")
        XCTAssertEqual(models[1].videoCover, "  ")
        // 空串 / 空白不得被当作可用媒体
        XCTAssertEqual(SaleModelMedia.resolve(saleModel: models[1]), .placeholder)
    }

    func testDecodesWhenImagesAndVideoCoexist() throws {
        let models = try decodeSaleModels("""
        { "code": "000000", "message": "ok", "data": [{
            "saleModelCode": "HC",
            "modelName": "寒川",
            "video": "https://assets.example.com/models/hc.mp4",
            "video_cover": "https://assets.example.com/models/hc.jpg",
            "images": ["https://assets.example.com/models/hc-1.jpg"]
        }] }
        """)
        XCTAssertNotNil(models[0].video)
        XCTAssertEqual(models[0].images?.count, 1)
        // 契约互斥但共存时不得崩溃，且视频优先（D-017-2）
        guard case let .video(url, cover) = SaleModelMedia.resolve(saleModel: models[0]) else {
            return XCTFail("video 非空时必须优先走视频")
        }
        XCTAssertEqual(url.absoluteString, "https://assets.example.com/models/hc.mp4")
        XCTAssertEqual(cover?.absoluteString, "https://assets.example.com/models/hc.jpg")
    }

    func testExistingFieldsStillDecode() throws {
        let models = try decodeSaleModels("""
        { "code": "000000", "message": "ok", "data": [{
            "saleModelCode": "HC",
            "carlineCode": "CL",
            "carlineName": "寒川系列",
            "modelName": "寒川",
            "startingPrice": 199800,
            "earnestMoneyPrice": 5000,
            "images": ["https://assets.example.com/models/hc-1.jpg"],
            "marketingCopy": "卖点",
            "icon": "https://assets.example.com/models/hc-icon.png",
            "sortWeight": 3
        }] }
        """)
        let model = models[0]
        XCTAssertEqual(model.carlineCode, "CL")
        XCTAssertEqual(model.carlineName, "寒川系列")
        XCTAssertEqual(model.startingPrice, Decimal(199800))
        XCTAssertEqual(model.earnestMoneyPrice, Decimal(5000))
        XCTAssertEqual(model.marketingCopy, "卖点")
        XCTAssertEqual(model.icon, "https://assets.example.com/models/hc-icon.png")
        XCTAssertEqual(model.sortWeight, 3)
        XCTAssertTrue(model.earnestMoney)
    }

    // MARK: - TC-017-2 媒体优先级与降级

    func testVideoWinsWhenPresent() {
        let media = SaleModelMedia.resolve(video: "https://a.example.com/v.mp4",
                                           videoCover: "https://a.example.com/c.jpg",
                                           images: ["https://a.example.com/1.jpg"])
        XCTAssertEqual(media, .video(url: URL(string: "https://a.example.com/v.mp4")!,
                                     cover: URL(string: "https://a.example.com/c.jpg")!))
    }

    func testVideoWithoutCover() {
        let media = SaleModelMedia.resolve(video: "https://a.example.com/v.mp4",
                                           videoCover: "not a url",
                                           images: nil)
        XCTAssertEqual(media, .video(url: URL(string: "https://a.example.com/v.mp4")!, cover: nil))
    }

    func testImagesWhenVideoMissing() {
        let media = SaleModelMedia.resolve(video: nil,
                                           videoCover: "https://a.example.com/c.jpg",
                                           images: ["https://a.example.com/1.jpg", "https://a.example.com/2.jpg"])
        XCTAssertEqual(media, .images([URL(string: "https://a.example.com/1.jpg")!,
                                       URL(string: "https://a.example.com/2.jpg")!]))
    }

    func testPlaceholderWhenBothEmpty() {
        XCTAssertEqual(SaleModelMedia.resolve(video: nil, videoCover: nil, images: nil), .placeholder)
        XCTAssertEqual(SaleModelMedia.resolve(video: "", videoCover: "", images: []), .placeholder)
        XCTAssertEqual(SaleModelMedia.resolve(video: "   ", videoCover: nil, images: ["", "  "]), .placeholder)
    }

    func testIllegalVideoFallsBackToImages() {
        let media = SaleModelMedia.resolve(video: "mock://video/1.mp4",
                                           videoCover: nil,
                                           images: ["https://a.example.com/1.jpg"])
        XCTAssertEqual(media, .images([URL(string: "https://a.example.com/1.jpg")!]))
    }

    func testIllegalImagesAreFilteredButOrderKept() {
        let media = SaleModelMedia.resolve(video: nil,
                                           videoCover: nil,
                                           images: ["", "https://a.example.com/2.jpg", "javascript:alert(1)",
                                                    "https://a.example.com/1.jpg"])
        XCTAssertEqual(media, .images([URL(string: "https://a.example.com/2.jpg")!,
                                       URL(string: "https://a.example.com/1.jpg")!]))
    }

    func testRemoteURLValidation() {
        XCTAssertNotNil(SaleModelMedia.remoteURL("https://a.example.com/v.mp4"))
        XCTAssertNotNil(SaleModelMedia.remoteURL("http://a.example.com/v.mp4"))
        XCTAssertNotNil(SaleModelMedia.remoteURL("  https://a.example.com/v.mp4  "))
        XCTAssertNil(SaleModelMedia.remoteURL(nil))
        XCTAssertNil(SaleModelMedia.remoteURL(""))
        XCTAssertNil(SaleModelMedia.remoteURL("   "))
        XCTAssertNil(SaleModelMedia.remoteURL("/relative/v.mp4"))
        XCTAssertNil(SaleModelMedia.remoteURL("mock://esign/sign/1"))
        XCTAssertNil(SaleModelMedia.remoteURL("https://"))
    }

    func testResolveFromSaleModel() {
        let model = SaleModelMp(saleModelCode: "HC",
                                modelName: "寒川",
                                video: "https://a.example.com/v.mp4",
                                videoCover: "https://a.example.com/c.jpg")
        XCTAssertEqual(SaleModelMedia.resolve(saleModel: model),
                       .video(url: URL(string: "https://a.example.com/v.mp4")!,
                              cover: URL(string: "https://a.example.com/c.jpg")!))
    }

    // MARK: - TC-017-3 播放配置与源码纪律

    func testStandardPlaybackConfiguration() {
        let config = LoopingVideoPlaybackConfiguration.standard
        XCTAssertTrue(config.autoPlay, "必须自动播放")
        XCTAssertTrue(config.loop, "必须循环播放")
        XCTAssertTrue(config.muted, "必须静音播放")
    }

    func testPlayerAppliesLoopAndMuteAndReleasesOnTeardown() throws {
        let code = try source("Component/View/LoopingVideoPlayer.swift")
        XCTAssertTrue(code.contains("AVPlayerLooper"), "循环必须由 AVPlayerLooper 实现")
        XCTAssertTrue(code.contains("configuration.muted"), "静音必须来自标准配置")
        XCTAssertTrue(code.contains("playerLayer.player = nil"), "切换/释放时必须解除播放器")
        XCTAssertTrue(code.contains("looper?.disableLooping()"), "释放时必须停止循环")
        XCTAssertTrue(code.contains("static func dismantleUIView"), "视图销毁必须释放播放器")
        XCTAssertTrue(code.contains("player.pause()"), "非激活状态必须暂停")
    }

    func testSliderIsolatesActiveSaleModel() throws {
        let code = try source("Module/Marketing/Page/MarketingIndexPage_NoOrder.swift")
        XCTAssertTrue(code.contains("isActive: modelIndex == selectedIndex"),
                      "只有选中车型允许播放，避免多路解码与串台（D-017-5）")
        XCTAssertTrue(code.contains("SaleModelMedia.resolve(saleModel:"), "媒体必须由纯派生函数决定")
        XCTAssertFalse(code.contains("Color.clear"), "占位不得再使用 Color.clear（AC-017-5）")
        XCTAssertFalse(code.contains("KFImage(URL(string: images.first ?? \"\"))"),
                       "不得对图片 URL 使用强制形态构造")
    }

    func testNoMockSaleModelMediaRemains() throws {
        let mockBeanURL = Self.appRoot.appendingPathComponent("Data/Bean/MockBean.swift")
        XCTAssertFalse(FileManager.default.fileExists(atPath: mockBeanURL.path),
                       "MockBean.swift 已随 IOS-APP-DSN-CR-035 删除，云端已提供真实接口")
        let service = try source("Module/Marketing/Service/MarketingService.swift")
        XCTAssertFalse(service.contains("mockSaleModelList"), "Mock 实现不得再返回销售车型假数据")
        XCTAssertFalse(service.contains("MockMarketingService"), "MockMarketingService 已随 IOS-APP-DSN-CR-035 删除")
    }
}
