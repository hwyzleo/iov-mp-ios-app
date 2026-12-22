//
//  AuthAPI.swift
//  iov
//
//  Created by CR IOS-APP-DSN-CR-036 on 2026/12/22.
//

import Foundation
import UIKit
import Alamofire

/// 认证域端点（IOS-APP-DSN-CR-036）
enum AuthEndpoint: APIEndpoint {
    case sendMobileVerifyCode(countryRegionCode: String, mobile: String)
    case mobileVerifyCodeLogin(countryRegionCode: String, mobile: String, verifyCode: String)
    case refreshToken(refreshToken: String)
    case logout
    case changeLanguage(language: String)

    var path: String {
        switch self {
        case .sendMobileVerifyCode:
            return "/api/mobile/auth/v1/sms/send"
        case .mobileVerifyCodeLogin:
            return "/api/mobile/auth/v1/login/mobile"
        case .refreshToken:
            return "/api/mobile/auth/v1/token/refresh"
        case .logout:
            return "/api/mobile/auth/v1/logout"
        case .changeLanguage:
            return "/api/mobile/auth/v1/device/language"
        }
    }

    var method: APIHTTPMethod { .post }

    var parameters: Parameters {
        switch self {
        case let .sendMobileVerifyCode(countryRegionCode, mobile):
            let request = SendMobileCodeRequest(mobile: mobile, countryCode: countryRegionCode)
            return TspManager.model2Dic(request) ?? [:]
        case let .mobileVerifyCodeLogin(countryRegionCode, mobile, verifyCode):
            let langCode = AppGlobalState.shared.serverLanguageCode
            let request = MobileLoginRequest(
                mobile: mobile,
                countryCode: countryRegionCode,
                code: verifyCode,
                deviceInfo: DeviceInfo(
                    deviceName: UIDevice.current.name,
                    deviceFingerprint: UIDevice.current.identifierForVendor?.uuidString,
                    language: langCode
                )
            )
            return TspManager.model2Dic(request) ?? [:]
        case let .refreshToken(refreshToken):
            return ["refreshToken": refreshToken]
        case .logout:
            return [:]
        case let .changeLanguage(language):
            return ["language": language]
        }
    }

    var authMode: APIAuthMode {
        switch self {
        case .sendMobileVerifyCode, .mobileVerifyCodeLogin:
            return .currentToken
        case .refreshToken:
            return .refreshToken
        case .logout, .changeLanguage:
            return .standard
        }
    }
}

/// 认证域 API 客户端（5 个接口）
struct AuthAPI {

    private let client: any APIClientProtocol

    init(client: any APIClientProtocol = AppDependencies.shared.apiClient) {
        self.client = client
    }

    /// 发送手机号登录验证码
    func sendMobileVerifyCode(countryRegionCode: String, mobile: String) async -> Result<TspResponse<NoReply>, Error> {
        await client.request(AuthEndpoint.sendMobileVerifyCode(countryRegionCode: countryRegionCode, mobile: mobile),
                          as: TspResponse<NoReply>.self)
    }

    /// 手机号验证码登录
    func mobileVerifyCodeLogin(countryRegionCode: String,
                               mobile: String,
                               verifyCode: String) async -> Result<TspResponse<LoginResponse>, Error> {
        await client.request(AuthEndpoint.mobileVerifyCodeLogin(countryRegionCode: countryRegionCode, mobile: mobile, verifyCode: verifyCode),
                          as: TspResponse<LoginResponse>.self)
    }

    /// 刷新访问令牌
    /// 刷新请求只携带 Refresh Token 请求体与公共请求头，不携带 Authorization（IOS-APP-DSN-CR-001 §6.3）
    func refreshToken(refreshToken: String) async -> Result<TspResponse<LoginResponse>, Error> {
        await client.request(AuthEndpoint.refreshToken(refreshToken: refreshToken),
                          as: TspResponse<LoginResponse>.self)
    }

    /// 退出登录
    func logout() async -> Result<TspResponse<NoReply>, Error> {
        await client.request(AuthEndpoint.logout, as: TspResponse<NoReply>.self)
    }

    /// 切换语言
    func changeLanguage(language: String) async -> Result<TspResponse<NoReply>, Error> {
        await client.request(AuthEndpoint.changeLanguage(language: language), as: TspResponse<NoReply>.self)
    }
}
