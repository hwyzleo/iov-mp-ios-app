//
//  VehicleBodyFlowIntegrationTests.swift
//  iovTests
//
//  Created by CR IOS-APP-DSN-CR-021 on 2026/12/5.
//
//  TC-021-7 集成链路（IOS-APP-DSN-CR-021 §29.4 / §29.6 / §29.5.3）
//  生产网络栈（TspManager → TspApi → RealVehicleBodyService → VehicleBodyRenderSelector → VehicleBodyCache），
//  仅以 `StubURLProtocol` 替身替换服务端：成功 / 812155 / HTTP 500 三条路径。
//

import XCTest
@testable import iov

final class VehicleBodyFlowIntegrationTests: XCTestCase {

    private var directory: URL!

    private let locator = VehicleBodyLocator(configurationCode: "CFG000001")

    override func setUpWithError() throws {
        try super.setUpWithError()
        directory = FileManager.default.temporaryDirectory
            .appendingPathComponent("VehicleBodyFlow-" + UUID().uuidString, isDirectory: true)
        try FileManager.default.createDirectory(at: directory, withIntermediateDirectories: true)

        StubURLProtocol.reset()
        TspManager.networkManagerProvider = { makeStubbedNetworkManager() }
        try? AuthEnvironment.shared.sessionRepository.saveSession(makeSession())
        AppGlobalState.shared.isMock = true
        AppGlobalState.shared.refreshLoginStatus()
    }

    override func tearDownWithError() throws {
        TspManager.networkManagerProvider = { NetworkManager.shared }
        StubURLProtocol.reset()
        AuthEnvironment.shared.sessionRepository.clearSession()
        if let directory, FileManager.default.fileExists(atPath: directory.path) {
            try? FileManager.default.removeItem(at: directory)
        }
        try super.tearDownWithError()
    }

    private func makeService() -> RealVehicleBodyService {
        return RealVehicleBodyService(cache: VehicleBodyCache(directory: directory))
    }

    private func resolve(_ service: RealVehicleBodyService) -> BodyImageResult {
        let done = expectation(description: "resolve")
        var output: BodyImageResult = .fallback
        service.resolveBodyRender(vehicle: locator, vehicleId: "V-1") { result in
            output = result
            done.fulfill()
        }
        wait(for: [done], timeout: 10)
        return output
    }

    func testSuccessPathLoadsImageAndWarmsCache() {
        StubURLProtocol.handler = { _ in
            StubURLProtocol.StubResponse.json(tspEnvelope(code: "000000",
                                                          data: VehicleBodyContractTests.samplePayload()))
        }
        let service = makeService()

        XCTAssertEqual(resolve(service), .loaded("https://img.example.com/KEY-11"))
        XCTAssertEqual(StubURLProtocol.requests.last?.url?.path, "/api/mobile/vehicleBody/v1/resolve")

        let cached = expectation(description: "cached")
        var cachedUrl: String?
        service.cachedBodyImage(for: "V-1", locator: locator) { url in
            cachedUrl = url
            cached.fulfill()
        }
        wait(for: [cached], timeout: 5)
        XCTAssertEqual(cachedUrl, "https://img.example.com/KEY-11", "成功响应必须写入清单缓存供冷启动先用")
    }

    func testNoReadyPackageFallsBackWithoutCaching() {
        StubURLProtocol.handler = { _ in
            StubURLProtocol.StubResponse.json(tspEnvelope(code: "812155"))
        }
        let service = makeService()

        XCTAssertEqual(resolve(service), .fallback)

        let cached = expectation(description: "cached")
        var cachedUrl: String?
        service.cachedBodyImage(for: "V-1", locator: locator) { url in
            cachedUrl = url
            cached.fulfill()
        }
        wait(for: [cached], timeout: 5)
        XCTAssertNil(cachedUrl)
    }

    func testHTTP500FallsBackWithoutThrowing() {
        StubURLProtocol.handler = { _ in
            StubURLProtocol.StubResponse(status: 500, body: Data())
        }
        XCTAssertEqual(resolve(makeService()), .fallback)
    }
}
