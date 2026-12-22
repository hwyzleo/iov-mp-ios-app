//
//  LoginService.swift
//  iov
//
//  Created by Gemini on 2026/3/14.
//

import Foundation

/// 登录业务服务协议（IOS-APP-DSN-CR-036 并发模型：async/await + 领域错误解包）
///
/// 服务层不再向调用方暴露 `TspResponse` 传输包络：
/// - 发送验证码：成功返回 `Void`，失败统一映射为 `AuthError`；
/// - 验证码登录：成功返回解包后的 `LoginResponse`，失败映射为 `AuthError`。
protocol LoginServiceProtocol {
    func sendMobileVerifyCode(countryRegionCode: String, mobile: String) async -> Result<Void, AuthError>
    func mobileVerifyCodeLogin(countryRegionCode: String, mobile: String, verifyCode: String) async -> Result<LoginResponse, AuthError>
}

/// 真实的 TSP API 实现（经注入的 AuthAPI 访问认证域）
final class RealLoginService: LoginServiceProtocol {

    private let api: AuthAPI

    init(api: AuthAPI = AppDependencies.shared.authAPI) {
        self.api = api
    }

    func sendMobileVerifyCode(countryRegionCode: String, mobile: String) async -> Result<Void, AuthError> {
        switch await api.sendMobileVerifyCode(countryRegionCode: countryRegionCode, mobile: mobile) {
        case let .success(response):
            if response.isSuccess {
                return .success(())
            }
            return .failure(AuthError.mapServerCode(response.code))
        case let .failure(error):
            return .failure(AuthError.mapNetworkError(error))
        }
    }

    func mobileVerifyCodeLogin(countryRegionCode: String, mobile: String, verifyCode: String) async -> Result<LoginResponse, AuthError> {
        switch await api.mobileVerifyCodeLogin(countryRegionCode: countryRegionCode, mobile: mobile, verifyCode: verifyCode) {
        case let .success(response):
            guard response.isSuccess else {
                return .failure(AuthError.mapServerCode(response.code))
            }
            guard let data = response.data else {
                return .failure(.invalidServerResponse)
            }
            return .success(data)
        case let .failure(error):
            return .failure(AuthError.mapNetworkError(error))
        }
    }
}
