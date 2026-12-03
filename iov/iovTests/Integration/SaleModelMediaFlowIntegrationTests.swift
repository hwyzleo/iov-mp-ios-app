//
//  SaleModelMediaFlowIntegrationTests.swift
//  iovTests
//
//  Created by CR IOS-APP-DSN-CR-017 on 2026/12/3.
//
//  集成：共享网络层 → RealMarketingService.getSaleModelList → SaleModelMp 解码 → SaleModelMedia 派生。
//  真实 VSO 视频资源联调与真机播放验收未执行（见 CR 结果记录）。
//

import XCTest
import Alamofire
@testable import iov

final class SaleModelMediaFlowIntegrationTests: XCTestCase {

    private let service = RealMarketingService()
    private var requestedPaths: [String] = []
    private let pathLock = NSLock()

    override func setUp() {
        super.setUp()
        StubURLProtocol.reset()
        TspManager.networkManagerProvider = { makeStubbedNetworkManager() }
        pathLock.lock()
        requestedPaths = []
        pathLock.unlock()
    }

    override func tearDown() {
        TspManager.networkManagerProvider = { NetworkManager.shared }
        StubURLProtocol.reset()
        super.tearDown()
    }

    private func record(_ request: URLRequest) {
        pathLock.lock()
        requestedPaths.append((request.url?.path ?? "") + "?" + (request.url?.query ?? ""))
        pathLock.unlock()
    }

    private func stubSaleModelList(body: String) {
        StubURLProtocol.handler = { [weak self] request in
            self?.record(request)
            return .json(Data(body.utf8))
        }
    }

    func testSaleModelListFlowRendersVideoImageAndPlaceholder() {
        stubSaleModelList(body: """
        { "code": "000000", "message": "ok", "timestamp": 1794473020019, "data": [
          {
            "saleModelCode": "HC_VIDEO",
            "modelName": "寒川·视频",
            "video": "https://assets.example.com/models/hc.mp4",
            "video_cover": "https://assets.example.com/models/hc.jpg"
          },
          {
            "saleModelCode": "HC_IMAGE",
            "modelName": "寒川·图片",
            "images": ["https://assets.example.com/models/hc-1.jpg"]
          },
          {
            "saleModelCode": "HC_EMPTY",
            "modelName": "寒川·空媒体",
            "images": []
          }
        ] }
        """)

        let expectation = expectation(description: "saleModelList")
        service.getSaleModelList { result in
            defer { expectation.fulfill() }
            switch result {
            case let .failure(error):
                XCTFail("请求失败：\(error)")
            case let .success(response):
                XCTAssertEqual(response.code, "000000")
                let models = response.data ?? []
                XCTAssertEqual(models.count, 3)
                XCTAssertEqual(SaleModelMedia.resolve(saleModel: models[0]),
                               .video(url: URL(string: "https://assets.example.com/models/hc.mp4")!,
                                      cover: URL(string: "https://assets.example.com/models/hc.jpg")!))
                XCTAssertEqual(SaleModelMedia.resolve(saleModel: models[1]),
                               .images([URL(string: "https://assets.example.com/models/hc-1.jpg")!]))
                XCTAssertEqual(SaleModelMedia.resolve(saleModel: models[2]), .placeholder)
            }
        }
        wait(for: [expectation], timeout: 5)

        pathLock.lock()
        let paths = requestedPaths
        pathLock.unlock()
        XCTAssertEqual(paths.count, 1)
        XCTAssertTrue(paths[0].hasPrefix("/api/mobile/saleModel/v1"),
                      "必须命中 VSO 销售车型接口，实际：\(paths[0])")
    }

    func testIllegalVideoKeepsImageFallbackThroughService() {
        stubSaleModelList(body: """
        { "code": "000000", "message": "ok", "timestamp": 1794473020019, "data": [
          {
            "saleModelCode": "HC",
            "modelName": "寒川",
            "video": "rtmp://assets.example.com/live",
            "video_cover": "https://assets.example.com/models/hc.jpg",
            "images": ["https://assets.example.com/models/hc-1.jpg"]
          }
        ] }
        """)

        let expectation = expectation(description: "saleModelList")
        service.getSaleModelList { result in
            defer { expectation.fulfill() }
            guard case let .success(response) = result, let model = response.data?.first else {
                return XCTFail("响应解码失败")
            }
            // 非 http(s) 视频地址不可播放，必须降级到图片而不是黑屏
            XCTAssertEqual(SaleModelMedia.resolve(saleModel: model),
                           .images([URL(string: "https://assets.example.com/models/hc-1.jpg")!]))
        }
        wait(for: [expectation], timeout: 5)
    }
}
