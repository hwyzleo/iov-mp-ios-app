//
//  VehicleBodyModel3dContractTests.swift
//  iovTests
//
//  Created by CR IOS-APP-DSN-CR-037 on 2026/12/23.
//
//  TC-037-2：3D 车模接口契约（resolve 二选一、重签路径、成功/业务码/缺 data）。
//

import XCTest
import Alamofire
@testable import iov

final class VehicleBodyModel3dContractTests: XCTestCase {

    private let resolvePath = "/api/mobile/vehicleBody/v1/models3d/resolve"

    override func setUp() {
        super.setUp()
        StubURLProtocol.reset()
        RunLoop.current.run(until: Date().addingTimeInterval(0.1))
        StubURLProtocol.reset()
        try? AuthEnvironment.shared.sessionRepository.saveSession(makeSession())
        AppGlobalState.shared.refreshLoginStatus()
    }

    override func tearDown() {
        StubURLProtocol.reset()
        AuthEnvironment.shared.sessionRepository.clearSession()
        super.tearDown()
    }

    private func makeAPI() -> VehicleBodyAPI {
        return makeStubbedDependencies().vehicleBodyAPI
    }

    // MARK: - resolve 请求契约

    func testResolveUsesConfigurationCodeOnly() async throws {
        StubURLProtocol.handler = { _ in
            .json(tspEnvelope(code: "000000", data: VehicleBodyModel3dDecodingTests.model3dPayload()))
        }
        let locator = VehicleBodyLocator(configurationCode: "CFG-1",
                                         modelCode: "MODEL-1",
                                         bodyColorOptionCode: "COLOR-1")
        let parameters = try XCTUnwrap(locator.model3dRequest)

        let result = await makeAPI().resolveVehicleBodyModel3d(parameters)

        guard case let .success(response) = result else {
            return XCTFail("resolve 应成功")
        }
        XCTAssertEqual(response.code, "000000")
        XCTAssertEqual(response.data?.model3dId, "M3D-1")

        let request = try XCTUnwrap(StubURLProtocol.requests.last)
        XCTAssertEqual(request.httpMethod, "POST")
        XCTAssertEqual(request.url?.path, resolvePath)
        let body = try XCTUnwrap(request.avatarTestJSONBody())
        XCTAssertEqual(Set(body.keys), ["configurationCode"])
        XCTAssertEqual(body["configurationCode"] as? String, "CFG-1")
        XCTAssertEqual(request.value(forHTTPHeaderField: "Authorization"), "Bearer access-token-1")
    }

    func testResolveUsesExplicitDimensions() async throws {
        StubURLProtocol.handler = { _ in
            .json(tspEnvelope(code: "000000", data: VehicleBodyModel3dDecodingTests.model3dPayload()))
        }
        let locator = VehicleBodyLocator(modelCode: "MODEL-1",
                                         variantCode: "VARIANT_A",
                                         bodyColorOptionCode: "COLOR-1")
        let parameters = try XCTUnwrap(locator.model3dRequest)

        _ = await makeAPI().resolveVehicleBodyModel3d(parameters)

        let request = try XCTUnwrap(StubURLProtocol.requests.last)
        XCTAssertEqual(request.httpMethod, "POST")
        XCTAssertEqual(request.url?.path, resolvePath)
        let body = try XCTUnwrap(request.avatarTestJSONBody())
        XCTAssertEqual(Set(body.keys), ["modelCode", "variantCode", "bodyColorOptionCode"])
        XCTAssertNil(body["optionCodes"])
    }

    // MARK: - 重签请求契约

    func testReissueUsesGetWithEncodedPathAndNoBody() async throws {
        StubURLProtocol.handler = { _ in
            .json(tspEnvelope(code: "000000", data: VehicleBodyModel3dDecodingTests.model3dPayload()))
        }

        let result = await makeAPI().reissueVehicleBodyModel3d(model3dId: "M3D/1 2")

        guard case .success = result else {
            return XCTFail("重签应成功")
        }
        let request = try XCTUnwrap(StubURLProtocol.requests.last)
        XCTAssertEqual(request.httpMethod, "GET")
        let absolute = try XCTUnwrap(request.url?.absoluteString)
        XCTAssertTrue(absolute.contains("/api/mobile/vehicleBody/v1/models3d/M3D%2F1%202"),
                      "model3dId 必须做路径段编码：\(absolute)")
        XCTAssertNil(request.avatarTestJSONBody())
    }

    // MARK: - 业务失败与缺 data

    func testNonSuccessBusinessCodeIsDecodedForServiceFallback() async throws {
        StubURLProtocol.handler = { _ in
            .json(tspEnvelope(code: "812159"))
        }
        let parameters = try XCTUnwrap(VehicleBodyLocator(configurationCode: "CFG-1").model3dRequest)

        let result = await makeAPI().resolveVehicleBodyModel3d(parameters)

        guard case let .success(response) = result else {
            return XCTFail("HTTP 200 + 业务码应正常解码为响应")
        }
        XCTAssertEqual(response.code, "812159")
        XCTAssertNil(response.data)
        XCTAssertFalse(response.isSuccess)
    }

    func testSuccessWithoutDataDecodesToNil() async throws {
        StubURLProtocol.handler = { _ in
            .json(tspEnvelope(code: "000000"))
        }
        let parameters = try XCTUnwrap(VehicleBodyLocator(configurationCode: "CFG-1").model3dRequest)

        let result = await makeAPI().resolveVehicleBodyModel3d(parameters)

        guard case let .success(response) = result else {
            return XCTFail("包络应可解码")
        }
        XCTAssertTrue(response.isSuccess)
        XCTAssertNil(response.data)
    }

    func testHTTP500ReturnsFailure() async throws {
        StubURLProtocol.handler = { _ in
            StubURLProtocol.StubResponse(status: 500, body: Data())
        }
        let parameters = try XCTUnwrap(VehicleBodyLocator(configurationCode: "CFG-1").model3dRequest)

        let result = await makeAPI().resolveVehicleBodyModel3d(parameters)

        guard case .failure = result else {
            return XCTFail("HTTP 500 应返回失败")
        }
    }
}
