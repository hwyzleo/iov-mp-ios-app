//
//  APIClient.swift
//  iov
//
//  Created by CR IOS-APP-DSN-CR-036 on 2026/12/22.
//

import Foundation
import Alamofire

/// 认证处理策略（IOS-APP-DSN-CR-036）
enum APIAuthMode {
    /// 常规接口：token 即将过期时先走单飞刷新，再携带 Authorization
    case standard
    /// 不需要刷新检查，仍携带当前 Authorization（发送验证码 / 验证码登录）
    case currentToken
    /// 刷新令牌接口：仅公共头，不携带 Authorization（避免刷新递归）
    case refreshToken
    /// 匿名公共接口：仅公共头，不读取/注入 token、不触发刷新（App 版本检查）
    case anonymous
}

/// 统一网络抽象（IOS-APP-DSN-CR-036）
///
/// 承载：token 注入与刷新编排（复用 `TokenRefreshCoordinator` 单飞）、请求构造、
/// 错误归一、日志脱敏（`SafeLog`）、响应解码（复用 `TspManager.makeDecoder / parseData`）。
/// `NetworkManager` 仍作为 Alamofire 底层执行器，网络错误映射 / 超时 / HTTP 元信息能力不变。
protocol APIClientProtocol {
    /// 执行端点并解码为 `T`（通常是 `TspResponse<X>`）
    func request<T: Decodable>(_ endpoint: APIEndpoint, as type: T.Type) async -> Result<T, Error>
    /// 执行端点并保留 HTTP 状态码 / 响应头（`MetadataEnvelope<T>`）
    func sendWithMetadata<T: Decodable>(_ endpoint: APIEndpoint, as type: T.Type) async -> Result<TspManager.MetadataEnvelope<T>, Error>
    /// 条件 GET：支持 ETag / HTTP 304，304 不解析包络
    func conditionalGet<T: Decodable>(_ endpoint: APIEndpoint,
                                      ifNoneMatch: String?,
                                      as type: T.Type) async -> Result<TspManager.ConditionalGetOutcome<T>, Error>
    /// 预签名地址二进制直传（绝对 URL、无业务凭证头），返回 HTTP 状态码
    func putBinary(url: String, data: Data, contentType: String) async -> Result<Int, Error>
    /// 确保 access token 有效（即将过期时触发单飞刷新）
    func ensureTokenValid() async -> Result<Void, Error>
}

/// 生产实现：组合 `NetworkManager` + `AuthEnvironment` 会话/刷新能力
final class APIClient: APIClientProtocol {

    private let networkManager: NetworkManager
    private let sessionRepository: AuthSessionRepositoryProtocol
    private let refreshCoordinator: TokenRefreshCoordinator
    private let baseURL: () -> String

    init(networkManager: NetworkManager = .shared,
         sessionRepository: AuthSessionRepositoryProtocol = AuthEnvironment.shared.sessionRepository,
         refreshCoordinator: TokenRefreshCoordinator = AuthEnvironment.shared.refreshCoordinator,
         baseURL: @escaping () -> String = { AppConfig.baseURL }) {
        self.networkManager = networkManager
        self.sessionRepository = sessionRepository
        self.refreshCoordinator = refreshCoordinator
        self.baseURL = baseURL
    }

    // MARK: - 普通请求

    func request<T: Decodable>(_ endpoint: APIEndpoint, as type: T.Type) async -> Result<T, Error> {
        switch await prepareHeaders(for: endpoint) {
        case let .failure(error):
            return .failure(error)
        case let .success(headers):
            let result = await perform(endpoint, headers: headers)
            switch result {
            case let .failure(error):
                return .failure(error)
            case let .success(data):
                return TspManager.parseData(data, logResponseBody: endpoint.logResponseBody)
            }
        }
    }

    // MARK: - 带元信息请求

    func sendWithMetadata<T: Decodable>(_ endpoint: APIEndpoint, as type: T.Type) async -> Result<TspManager.MetadataEnvelope<T>, Error> {
        switch await prepareHeaders(for: endpoint) {
        case let .failure(error):
            return .failure(error)
        case let .success(headers):
            let requestResult: Result<HTTPResponseMetadata, Error>
            let url = baseURL() + endpoint.path
            switch endpoint.method {
            case .get:
                logEndpointRequest("get", endpoint: endpoint, headers: headers)
                requestResult = await withCheckedContinuation { continuation in
                    networkManager.requestGetWithMetadata(path: url,
                                                          parameters: endpoint.parameters,
                                                          headers: headers) { completion in
                        continuation.resume(returning: completion)
                    }
                }
            case .post:
                logEndpointRequest("post", endpoint: endpoint, headers: headers)
                requestResult = await withCheckedContinuation { continuation in
                    networkManager.requestPostWithMetadata(path: url,
                                                           parameters: endpoint.parameters,
                                                           headers: headers) { completion in
                        continuation.resume(returning: completion)
                    }
                }
            case .put:
                logEndpointRequest("put", endpoint: endpoint, headers: headers)
                requestResult = await withCheckedContinuation { continuation in
                    networkManager.requestPutWithMetadata(path: url,
                                                          parameters: endpoint.parameters,
                                                          headers: headers) { completion in
                        continuation.resume(returning: completion)
                    }
                }
            case .delete:
                logEndpointRequest("delete", endpoint: endpoint, headers: headers)
                requestResult = await withCheckedContinuation { continuation in
                    networkManager.requestDeleteWithMetadata(path: url,
                                                             parameters: endpoint.parameters,
                                                             headers: headers) { completion in
                        continuation.resume(returning: completion)
                    }
                }
            }
            switch requestResult {
            case let .failure(error):
                return .failure(error)
            case let .success(metadata):
                let parsed: Result<TspResponse<T>, Error> = TspManager.parseData(metadata.data, logResponseBody: endpoint.logResponseBody)
                switch parsed {
                case let .success(response):
                    return .success(TspManager.MetadataEnvelope(response: response, metadata: metadata))
                case let .failure(error):
                    // HTTP 401 无包络 / 非 JSON：保留认证语义（不把缺鉴权当响应异常）
                    if metadata.statusCode == 401 {
                        return .failure(AuthError.sessionExpired)
                    }
                    return .failure(error)
                }
            }
        }
    }

    // MARK: - 条件 GET

    func conditionalGet<T: Decodable>(_ endpoint: APIEndpoint,
                                      ifNoneMatch: String?,
                                      as type: T.Type) async -> Result<TspManager.ConditionalGetOutcome<T>, Error> {
        switch await prepareHeaders(for: endpoint) {
        case let .failure(error):
            return .failure(error)
        case let .success(baseHeaders):
            var headers = baseHeaders
            if let tag = ifNoneMatch, !tag.isEmpty {
                headers["If-None-Match"] = tag
            }
            SafeLog.log("request conditional get tsp:", endpoint.path, SafeLog.redacted(parameters: endpoint.parameters), SafeLog.redacted(headers: headers))
            let requestResult: Result<HTTPConditionalResponse, Error> = await withCheckedContinuation { continuation in
                networkManager.requestGetWithStatus(path: baseURL() + endpoint.path,
                                                    parameters: endpoint.parameters,
                                                    headers: headers) { completion in
                    continuation.resume(returning: completion)
                }
            }
            switch requestResult {
            case let .failure(error):
                return .failure(error)
            case let .success(conditional):
                if conditional.statusCode == 304 {
                    return .success(.notModified(etag: conditional.etag))
                }
                // HTTP 401：缺鉴权 / 会话失效（conditonal GET 不解析业务包络）
                if conditional.statusCode == 401 {
                    return .failure(AuthError.sessionExpired)
                }
                let parsed: Result<TspResponse<T>, Error> = TspManager.parseData(conditional.data, logResponseBody: false)
                switch parsed {
                case let .success(response):
                    return .success(.loaded(response, etag: conditional.etag))
                case let .failure(error):
                    return .failure(error)
                }
            }
        }
    }

    // MARK: - 预签名直传

    func putBinary(url: String, data: Data, contentType: String) async -> Result<Int, Error> {
        await withCheckedContinuation { continuation in
            networkManager.putBinary(url: url, data: data, contentType: contentType) { completion in
                continuation.resume(returning: completion)
            }
        }
    }

    // MARK: - Token 有效性

    func ensureTokenValid() async -> Result<Void, Error> {
        guard sessionRepository.hasSession() else {
            return .success(())
        }

        guard sessionRepository.isAccessTokenExpiring(within: 300) else {
            return .success(())
        }

        SafeLog.log("access_token 即将过期，开始刷新")
        return await withCheckedContinuation { continuation in
            refreshCoordinator.refresh { result in
                switch result {
                case .success:
                    continuation.resume(returning: .success(()))
                case let .failure(error):
                    // 会话失效由 TokenRefreshCoordinator 统一发布 sessionExpired 事件
                    SafeLog.log("access_token 刷新失败:", error.logCategory)
                    continuation.resume(returning: .failure(error))
                }
            }
        }
    }

    // MARK: - Private

    /// 当前会话请求头（凭证来自注入的 sessionRepository，保证与 ensureTokenValid 同源）
    private var currentHeaders: HTTPHeaders {
        var headers = tspBaseHeaders
        let token = sessionRepository.currentAccessToken()
        if !token.isEmpty {
            headers["Authorization"] = "Bearer \(token)"
        }
        return headers
    }

    private func prepareHeaders(for endpoint: APIEndpoint) async -> Result<HTTPHeaders, Error> {
        switch endpoint.authMode {
        case .standard:
            switch await ensureTokenValid() {
            case let .failure(error):
                return .failure(error)
            case .success:
                return .success(applying(extraHeaders: endpoint.extraHeaders, to: currentHeaders))
            }
        case .currentToken:
            return .success(applying(extraHeaders: endpoint.extraHeaders, to: currentHeaders))
        case .refreshToken:
            return .success(applying(extraHeaders: endpoint.extraHeaders, to: tspBaseHeaders))
        case .anonymous:
            return .success(applying(extraHeaders: endpoint.extraHeaders, to: tspBaseHeaders))
        }
    }

    /// 统一请求日志：敏感端点仅输出路径，不输出请求体 / 请求头（避免反馈正文、联系方式、幂等键入日志）
    private func logEndpointRequest(_ method: String, endpoint: APIEndpoint, headers: HTTPHeaders) {
        if endpoint.logRequestDetails {
            SafeLog.log("request \(method) tsp:", endpoint.path,
                        SafeLog.redacted(parameters: endpoint.parameters),
                        SafeLog.redacted(headers: headers))
        } else {
            SafeLog.log("request \(method) tsp:", endpoint.path, "[redacted]")
        }
    }

    private func applying(extraHeaders: HTTPHeaders?, to base: HTTPHeaders) -> HTTPHeaders {
        guard let extraHeaders = extraHeaders else { return base }
        var headers = base
        extraHeaders.forEach { headers[$0.name] = $0.value }
        return headers
    }

    private func perform(_ endpoint: APIEndpoint, headers: HTTPHeaders) async -> Result<Data, Error> {
        let url = baseURL() + endpoint.path
        switch endpoint.method {
        case .get:
            logEndpointRequest("get", endpoint: endpoint, headers: headers)
            return await withCheckedContinuation { continuation in
                networkManager.requestGet(path: url,
                                          parameters: endpoint.parameters,
                                          headers: headers) { completion in
                    continuation.resume(returning: completion)
                }
            }
        case .post:
            if endpoint.authMode == .refreshToken {
                SafeLog.log("request refresh token:", SafeLog.redacted(parameters: endpoint.parameters), SafeLog.redacted(headers: headers))
            } else {
                logEndpointRequest("post", endpoint: endpoint, headers: headers)
            }
            return await withCheckedContinuation { continuation in
                networkManager.requestPost(path: url,
                                           parameters: endpoint.parameters,
                                           headers: headers) { completion in
                    continuation.resume(returning: completion)
                }
            }
        case .put:
            logEndpointRequest("put", endpoint: endpoint, headers: headers)
            return await withCheckedContinuation { continuation in
                networkManager.requestPut(path: url,
                                          parameters: endpoint.parameters,
                                          headers: headers) { completion in
                    continuation.resume(returning: completion)
                }
            }
        case .delete:
            logEndpointRequest("delete", endpoint: endpoint, headers: headers)
            return await withCheckedContinuation { continuation in
                networkManager.requestDelete(path: url,
                                             parameters: endpoint.parameters,
                                             headers: headers) { completion in
                    continuation.resume(returning: completion)
                }
            }
        }
    }
}
