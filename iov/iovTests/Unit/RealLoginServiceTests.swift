//
//  RealLoginServiceTests.swift
//  iovTests
//
//  Created by CR IOS-APP-DSN-CR-036 on 2026/12/22.
//
//  登录服务层解包纪律（async/await + 领域错误）：
//  服务层必须把 `TspResponse` 传输包络映射为 `Result<Void|LoginResponse, AuthError>`，
//  调用方（LoginIntent）不再感知业务码 / data 缺失的传输层细节。
//

import XCTest
@testable import iov

final class RealLoginServiceTests: XCTestCase {

    private final class StubAPIClient: APIClientProtocol {
        var requestHandler: ((any APIEndpoint) -> Result<Data, Error>) = { _ in
            .failure(URLError(.notConnectedToInternet))
        }

        func request<T: Decodable>(_ endpoint: APIEndpoint, as type: T.Type) async -> Result<T, Error> {
            switch requestHandler(endpoint) {
            case let .success(data):
                do {
                    return .success(try TspManager.makeDecoder().decode(T.self, from: data))
                } catch {
                    return .failure(error)
                }
            case let .failure(error):
                return .failure(error)
            }
        }

        func sendWithMetadata<T: Decodable>(_ endpoint: APIEndpoint, as type: T.Type) async -> Result<TspManager.MetadataEnvelope<T>, Error> {
            fatalError("RealLoginService 不调用 sendWithMetadata")
        }

        func conditionalGet<T: Decodable>(_ endpoint: APIEndpoint, ifNoneMatch: String?, as type: T.Type) async -> Result<TspManager.ConditionalGetOutcome<T>, Error> {
            fatalError("RealLoginService 不调用 conditionalGet")
        }

        func putBinary(url: String, data: Data, contentType: String) async -> Result<Int, Error> {
            fatalError("RealLoginService 不调用 putBinary")
        }

        func ensureTokenValid() async -> Result<Void, Error> {
            fatalError("RealLoginService 不调用 ensureTokenValid")
        }
    }

    private var client: StubAPIClient!
    private var service: RealLoginService!

    override func setUp() {
        super.setUp()
        client = StubAPIClient()
        service = RealLoginService(api: AuthAPI(client: client))
    }

    private func sendData(code: String) -> Data {
        try! JSONEncoder().encode(TspResponse<NoReply>(code: code))
    }

    private func loginData(code: String, data: LoginResponse?) -> Data {
        try! JSONEncoder().encode(TspResponse<LoginResponse>(code: code, data: data))
    }

    // MARK: - 发送验证码

    func testSendSuccessReturnsVoid() async {
        client.requestHandler = { _ in .success(self.sendData(code: "000000")) }
        let result = await service.sendMobileVerifyCode(countryRegionCode: "+86", mobile: "13800138000")
        guard case .success = result else {
            return XCTFail("发送成功应返回 success")
        }
    }

    func testSendBusinessFailureMapsToAuthError() async {
        client.requestHandler = { _ in .success(self.sendData(code: AuthServerCode.authenticationRejected)) }
        let result = await service.sendMobileVerifyCode(countryRegionCode: "+86", mobile: "13800138000")
        guard case let .failure(error) = result else {
            return XCTFail("业务失败应映射为 AuthError")
        }
        XCTAssertEqual(error, .authenticationRejected)
    }

    func testSendNetworkErrorMapsToNetworkUnavailable() async {
        client.requestHandler = { _ in .failure(URLError(.notConnectedToInternet)) }
        let result = await service.sendMobileVerifyCode(countryRegionCode: "+86", mobile: "13800138000")
        guard case let .failure(error) = result else {
            return XCTFail("网络错误应映射为 AuthError")
        }
        XCTAssertEqual(error, .networkUnavailable)
    }

    // MARK: - 验证码登录

    func testLoginSuccessReturnsData() async {
        client.requestHandler = { _ in .success(self.loginData(code: "000000", data: makeLoginResponse())) }
        let result = await service.mobileVerifyCodeLogin(countryRegionCode: "+86", mobile: "13800138000", verifyCode: "123456")
        guard case let .success(data) = result else {
            return XCTFail("登录成功应返回解包数据")
        }
        XCTAssertEqual(data.accessToken, "access-token-1")
    }

    func testLoginMissingDataMapsToInvalidServerResponse() async {
        client.requestHandler = { _ in .success(self.loginData(code: "000000", data: nil)) }
        let result = await service.mobileVerifyCodeLogin(countryRegionCode: "+86", mobile: "13800138000", verifyCode: "123456")
        guard case let .failure(error) = result else {
            return XCTFail("data 缺失应映射为 invalidServerResponse")
        }
        XCTAssertEqual(error, .invalidServerResponse)
    }

    func testLoginBusinessFailureMapsToAuthError() async {
        client.requestHandler = { _ in .success(self.loginData(code: AuthServerCode.verificationCodeInvalid, data: nil)) }
        let result = await service.mobileVerifyCodeLogin(countryRegionCode: "+86", mobile: "13800138000", verifyCode: "123456")
        guard case let .failure(error) = result else {
            return XCTFail("业务失败应映射为 AuthError")
        }
        XCTAssertEqual(error, .verificationCodeInvalid)
    }

    func testLoginNetworkErrorMapsToNetworkUnavailable() async {
        client.requestHandler = { _ in .failure(URLError(.notConnectedToInternet)) }
        let result = await service.mobileVerifyCodeLogin(countryRegionCode: "+86", mobile: "13800138000", verifyCode: "123456")
        guard case let .failure(error) = result else {
            return XCTFail("网络错误应映射为 AuthError")
        }
        XCTAssertEqual(error, .networkUnavailable)
    }
}
