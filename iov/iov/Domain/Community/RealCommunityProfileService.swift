//
//  RealCommunityProfileService.swift
//  iov
//
//  Created by CR IOS-APP-DSN-CR-023 on 2026/12/06.
//

import Foundation

/// 社区统计真实服务实现：唯一网络出口为 `CommunityAPI`，失败统一映射为 `CommProfileError`。
///
/// 不提供 mock 实现：源码扫描用例守护「无 mock 成功路径」。
/// 保留 HTTP 状态码（`sendWithMetadata`）：缺鉴权头是 HTTP 401，
/// 业务失败是 HTTP 200 + 业务码，只能靠状态码区分（IOS-APP-DSN-CR-023 §4）。
final class RealCommunityProfileService: CommunityProfileServiceProtocol {

    private let api: CommunityAPI

    init(api: CommunityAPI = AppDependencies.shared.communityAPI) {
        self.api = api
    }

    func profile(userId: String, completion: @escaping (Result<CommProfile, CommProfileError>) -> Void) {
        let trimmed = userId.trimmingCharacters(in: .whitespacesAndNewlines)
        // userId 为空时请求路径无意义：不发请求，直接按响应异常降级
        guard !trimmed.isEmpty else {
            completion(.failure(.invalidResponse))
            return
        }
        Task { @MainActor in
            let result = await api.commProfile(userId: trimmed)
            switch result {
            case let .success(payload):
                if payload.metadata.statusCode == 401 {
                    completion(.failure(.unauthorized))
                    return
                }
                let response = payload.response
                guard response.isSuccess else {
                    completion(.failure(CommProfileError.from(statusCode: payload.metadata.statusCode,
                                                              code: response.code)))
                    return
                }
                // 成功码但缺 data：不得当作“全 0 统计”覆盖本地既有值
                guard let profile = response.data else {
                    completion(.failure(.invalidResponse))
                    return
                }
                completion(.success(profile))
            case let .failure(error):
                completion(.failure(CommProfileError.from(error: error)))
            }
        }
    }
}
