//
//  RealServiceService.swift
//  iov
//
//  Created by CR IOS-APP-DSN-CR-044 on 2026/12/25.
//

import Foundation

/// 服务页真实服务实现：唯一网络出口为 `ServiceAPI`，失败统一映射为 `ServiceFailure`。
///
/// 兜底顺序：网络成功且可渲染 → 命中缓存（304 / 失败）→ 内置 `ServiceDefaultConfig`。
/// 不提供 mock 成功实现：源码扫描用例守护「无 mock 成功路径」。
final class RealServiceService: ServiceServiceProtocol {

    private let api: ServiceAPI
    private let cache: ServicePageCache
    private let contextProvider: () -> ServicePageContext
    private let fallbackPageProvider: () -> ServicePageViewState
    private let sessionExpiryHandler: () -> Void

    init(api: ServiceAPI = AppDependencies.shared.serviceAPI,
         cache: ServicePageCache = .shared,
         contextProvider: @escaping () -> ServicePageContext = ServicePageContext.current,
         fallbackPageProvider: @escaping () -> ServicePageViewState = { ServiceDefaultConfig.page },
         sessionExpiryHandler: @escaping () -> Void = { AuthEnvironment.shared.handleSessionExpired() }) {
        self.api = api
        self.cache = cache
        self.contextProvider = contextProvider
        self.fallbackPageProvider = fallbackPageProvider
        self.sessionExpiryHandler = sessionExpiryHandler
    }

    var currentContext: ServicePageContext {
        contextProvider()
    }

    func loadCurrentPage(ifNoneMatch: String?,
                         completion: @escaping (Result<ServicePageLoadOutcome, ServiceFailure>) -> Void) {
        let context = contextProvider()
        let cached = cache.entry(for: context)
        let conditionalTag = ifNoneMatch ?? ServiceCachePolicy.conditionalTag(for: cached)

        Task { @MainActor in
            let result = await api.serviceCurrentPage(ifNoneMatch: conditionalTag)
            switch result {
            case let .failure(error):
                let failure = ServiceFailure.from(error: error)
                if failure.requiresSessionExpiry {
                    self.sessionExpiryHandler()
                    completion(.failure(.unauthorized))
                    return
                }
                completion(.success(self.fallbackOutcome(for: context, failure: failure)))

            case let .success(outcome):
                switch outcome {
                case let .notModified(responseETag):
                    guard let cached = cached,
                          ServiceCachePolicy.canReuseNotModified(cached: cached,
                                                                 context: context,
                                                                 responseETag: responseETag) else {
                        // 304 无法匹配同上下文同版本缓存：不得复用旧缓存，回退安全默认
                        completion(.success(self.fallbackOutcome(for: context, failure: .invalidResponse)))
                        return
                    }
                    completion(.success(ServicePageLoadOutcome(page: cached.page,
                                                               source: .cache,
                                                               failure: nil,
                                                               isNotModified: true,
                                                               context: context,
                                                               etag: cached.etag)))

                case let .loaded(response, _):
                    if response.isSuccess {
                        guard let dto = response.data else {
                            completion(.success(self.fallbackOutcome(for: context, failure: .invalidResponse)))
                            return
                        }
                        switch ServiceViewStateMapper.mapPage(dto) {
                        case let .failure(failure):
                            completion(.success(self.fallbackOutcome(for: context, failure: failure)))
                        case let .success(mapped):
                            guard mapped.hasRenderableComponent else {
                                // 配置为空 / 全部未知组件：回退内置默认配置
                                completion(.success(self.fallbackOutcome(for: context, failure: .invalidResponse)))
                                return
                            }
                            let page = ServiceDefaultConfig.ensuringFallbackEntry(in: mapped)
                            self.cache.store(page, for: context)
                            completion(.success(ServicePageLoadOutcome(page: page,
                                                                       source: .network,
                                                                       failure: nil,
                                                                       isNotModified: false,
                                                                       context: context,
                                                                       etag: ServiceCachePolicy.etag(for: page))))
                        }
                    } else {
                        let failure = ServiceFailure.from(code: response.code)
                        if failure.requiresSessionExpiry {
                            self.sessionExpiryHandler()
                            completion(.failure(.unauthorized))
                            return
                        }
                        completion(.success(self.fallbackOutcome(for: context, failure: failure)))
                    }
                }
            }
        }
    }

    // MARK: - 回退

    private func fallbackOutcome(for context: ServicePageContext,
                                 failure: ServiceFailure) -> ServicePageLoadOutcome {
        if let cached = cache.entry(for: context), cached.page.hasRenderableComponent {
            return ServicePageLoadOutcome(page: cached.page,
                                          source: .cache,
                                          failure: failure,
                                          isNotModified: false,
                                          context: context,
                                          etag: cached.etag)
        }
        let fallback = ServiceDefaultConfig.ensuringFallbackEntry(in: fallbackPageProvider())
        return ServicePageLoadOutcome(page: fallback,
                                      source: .defaultConfig,
                                      failure: failure,
                                      isNotModified: false,
                                      context: context,
                                      etag: nil)
    }
}
