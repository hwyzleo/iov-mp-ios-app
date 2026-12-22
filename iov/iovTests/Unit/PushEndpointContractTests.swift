//
//  PushEndpointContractTests.swift
//  iovTests
//
//  Created by CR IOS-APP-DSN-CR-015 on 2026/12/1.
//
//  TC-015-1 上报请求构造 / 清除语义（IOS-APP-DSN-CR-015 §23.4）
//  断言 URL 路径、方法、既有公共头（X-Device-Id / X-Client-Id / X-Client-Type）与请求体字段。
//

import XCTest
import Alamofire
@testable import iov

final class PushEndpointContractTests: XCTestCase {

    private static let endpointPath = "/api/mobile/account/v1/devices/push"

    override func setUp() {
        super.setUp()
        StubURLProtocol.reset()
        try? AuthEnvironment.shared.sessionRepository.saveSession(makeSession())
        AppGlobalState.shared.refreshLoginStatus()
        stubSuccess()
    }

    override func tearDown() {
        StubURLProtocol.reset()
        AuthEnvironment.shared.sessionRepository.clearSession()
        super.tearDown()
    }

    private func stubSuccess() {
        StubURLProtocol.handler = { _ in
            StubURLProtocol.StubResponse.json(RemoteControlFixtures.envelope())
        }
    }

    private func request() -> DevicePushReportRequest {
        return DevicePushReportRequest(deviceId: getDeviceId(),
                                       pushToken: "registration-id-abcd",
                                       channel: DevicePushReportRequest.channelJPush,
                                       appId: AppConfig.tspClientId,
                                       os: "iOS 18.2")
    }

    /// 发送并返回业务码（nil 表示请求失败）
    private func sendAndCaptureCode(_ request: DevicePushReportRequest) -> String? {
        var code: String?
        let done = expectation(description: "push-report")
        reportDevicePush(request) { result in
            if case let .success(response) = result {
                code = response.code
            }
            done.fulfill()
        }
        wait(for: [done], timeout: 5)
        return code
    }

    // MARK: - 上报

    func testReportDevicePushSendsContractRequest() throws {
        XCTAssertEqual(sendAndCaptureCode(request()), "000000")

        let captured = try XCTUnwrap(StubURLProtocol.requests.first)
        XCTAssertEqual(captured.url?.path, Self.endpointPath)
        XCTAssertEqual(captured.httpMethod, "POST")

        // 复用既有公共头（D-015-3：单一标识来源）
        XCTAssertEqual(captured.avatarTestHeader("X-Device-Id"), getDeviceId())
        XCTAssertEqual(captured.avatarTestHeader("X-Client-Id"), AppConfig.tspClientId)
        XCTAssertEqual(captured.avatarTestHeader("X-Client-Type"), "MOBILE")
        XCTAssertEqual(captured.avatarTestHeader("Authorization"), "Bearer access-token-1")

        let body = try XCTUnwrap(captured.avatarTestJSONBody())
        XCTAssertEqual(body["deviceId"] as? String, getDeviceId())
        XCTAssertEqual(body["pushToken"] as? String, "registration-id-abcd")
        XCTAssertEqual(body["channel"] as? String, "JPUSH")
        XCTAssertEqual(body["appId"] as? String, AppConfig.tspClientId)
        XCTAssertEqual(body["os"] as? String, "iOS 18.2")
    }

    func testClearSendsExplicitEmptyPushToken() throws {
        var request = request()
        request.pushToken = ""

        _ = sendAndCaptureCode(request)

        let captured = try XCTUnwrap(StubURLProtocol.requests.first)
        let body = try XCTUnwrap(captured.avatarTestJSONBody())
        XCTAssertEqual(body["pushToken"] as? String, "", "清除必须传空串且字段存在")
        XCTAssertEqual(body["channel"] as? String, "JPUSH")
        XCTAssertEqual(body["appId"] as? String, AppConfig.tspClientId)
    }

    func testOptionalOsIsOmittedWhenEmpty() throws {
        var request = request()
        request.os = nil

        _ = sendAndCaptureCode(request)

        let captured = try XCTUnwrap(StubURLProtocol.requests.first)
        let body = try XCTUnwrap(captured.avatarTestJSONBody())
        XCTAssertNil(body["os"])
    }

    // MARK: - 业务码透传（不得伪装成功）

    func testBusinessCodeIsPropagatedWithoutFakingSuccess() {
        StubURLProtocol.handler = { _ in
            StubURLProtocol.StubResponse.json(RemoteControlFixtures.envelope(code: "701303"))
        }

        let code = sendAndCaptureCode(request())

        XCTAssertEqual(code, "701303")
        XCTAssertEqual(TspApiPushEndpointSender.classify(code: code ?? ""), .rejected(code: "701303"))
    }

    private func reportDevicePush(_ request: DevicePushReportRequest,
                                  completion: @escaping (Result<TspResponse<NoReply>, Error>) -> Void) {
        let api = PushAPI(client: makeStubbedAPIClient())
        Task { completion(await api.reportDevicePush(request)) }
    }
}
