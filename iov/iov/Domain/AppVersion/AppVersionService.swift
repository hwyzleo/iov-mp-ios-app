//
//  AppVersionService.swift
//  iov
//
//  Created by CR IOS-APP-DSN-CR-049 on 2026/12/30.
//
//  App 版本检查领域服务：唯一网络出口 AppVersionAPI，响应语义校验与失败分类
//

import Foundation
import Alamofire

protocol AppVersionServiceProtocol {
    func check(context: AppVersionContext) async -> Result<AppVersionCheckResult, AppVersionFailure>
}

final class RealAppVersionService: AppVersionServiceProtocol {

    private let api: AppVersionAPI

    init(api: AppVersionAPI = AppDependencies.shared.appVersionAPI) {
        self.api = api
    }

    func check(context: AppVersionContext) async -> Result<AppVersionCheckResult, AppVersionFailure> {
        guard context.isValid else {
            return .failure(.invalidLocalVersion)
        }
        let result = await api.check(platform: context.platform,
                                     channel: context.channel,
                                     currentVersion: context.currentVersion,
                                     buildNumber: context.buildNumber)
        switch result {
        case let .failure(error):
            return .failure(Self.failure(from: error))
        case let .success(metadata):
            let statusCode = metadata.metadata.statusCode
            let response = metadata.response
            if (200...299).contains(statusCode), response.isSuccess {
                guard let dto = response.data else {
                    return .failure(.invalidResponse)
                }
                return AppVersionValidator.validate(dto: dto, context: context)
            }
            let code = response.code.trimmingCharacters(in: .whitespacesAndNewlines)
            if code.isEmpty {
                return .failure(.invalidResponse)
            }
            return .failure(.service(httpStatus: statusCode, code: code))
        }
    }

    private static func failure(from error: Error) -> AppVersionFailure {
        if let failure = error as? AppVersionFailure {
            return failure
        }
        if let apiError = error as? AppVersionAPIError, apiError == .invalidParameters {
            return .invalidLocalVersion
        }
        if let authError = error as? AuthError {
            switch authError {
            case .networkUnavailable:
                return .network
            case .invalidServerResponse, .sessionExpired, .tokenRefreshFailed:
                return .service(httpStatus: authError == .sessionExpired ? 401 : nil, code: nil)
            default:
                return .service(httpStatus: nil, code: nil)
            }
        }
        let nsError = error as NSError
        if nsError.domain == "NetworkAPIError" {
            return .invalidResponse
        }
        if nsError.domain == NSURLErrorDomain {
            return .network
        }
        if let afError = error as? AFError {
            if afError.underlyingError is URLError || afError.isSessionTaskError {
                return .network
            }
            return .invalidResponse
        }
        return .network
    }
}
