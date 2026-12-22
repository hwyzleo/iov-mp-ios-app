//
//  LoginService.swift
//  iov
//
//  Created by Gemini on 2026/3/14.
//

import Foundation

/// 登录业务服务协议
protocol LoginServiceProtocol {
    func sendMobileVerifyCode(countryRegionCode: String, mobile: String, completion: @escaping (Result<TspResponse<NoReply>, Error>) -> Void)
    func mobileVerifyCodeLogin(countryRegionCode: String, mobile: String, verifyCode: String, completion: @escaping (Result<TspResponse<LoginResponse>, Error>) -> Void)
}

/// 真实的 TSP API 实现（IOS-APP-DSN-CR-036：经注入的 AuthAPI 访问认证域）
class RealLoginService: LoginServiceProtocol {

    private let api: AuthAPI

    init(api: AuthAPI = AppDependencies.shared.authAPI) {
        self.api = api
    }

    func sendMobileVerifyCode(countryRegionCode: String, mobile: String, completion: @escaping (Result<TspResponse<NoReply>, Error>) -> Void) {
        Task { @MainActor in
            let result = await api.sendMobileVerifyCode(countryRegionCode: countryRegionCode, mobile: mobile)
            completion(result)
        }
    }
    
    func mobileVerifyCodeLogin(countryRegionCode: String, mobile: String, verifyCode: String, completion: @escaping (Result<TspResponse<LoginResponse>, Error>) -> Void) {
        Task { @MainActor in
            let result = await api.mobileVerifyCodeLogin(countryRegionCode: countryRegionCode, mobile: mobile, verifyCode: verifyCode)
            completion(result)
        }
    }
}
