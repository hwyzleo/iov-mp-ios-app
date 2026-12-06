//
//  RealPointsService.swift
//  iov
//
//  Created by CR IOS-APP-DSN-CR-024 on 2026/12/06.
//

import Foundation

/// 积分真实服务实现：唯一网络出口为 `TspApi`，失败统一映射为 `PointsError`。
///
/// 不提供 mock 实现：源码扫描用例守护「无 mock 成功路径」。
/// 保留 HTTP 状态码（`requestGetWithMetadata`）：缺鉴权头是 HTTP 401，
/// 业务失败是包络业务码，只能靠状态码区分（IOS-APP-DSN-CR-024 §D-024-5）。
final class RealPointsService: PointsServiceProtocol {

    private let api: TspApi.Type

    init(api: TspApi.Type = TspApi.self) {
        self.api = api
    }

    func account(completion: @escaping (Result<PointsAccountBean, PointsError>) -> Void) {
        api.pointsAccount { result in
            switch result {
            case let .success(payload):
                if payload.metadata.statusCode == 401 {
                    completion(.failure(.unauthorized))
                    return
                }
                let response = payload.response
                guard response.isSuccess else {
                    completion(.failure(PointsError.from(statusCode: payload.metadata.statusCode,
                                                         code: response.code,
                                                         message: response.message)))
                    return
                }
                // 成功码但缺 data：不得当作“0 积分账户”伪造
                guard let account = response.data else {
                    completion(.failure(.invalidResponse))
                    return
                }
                completion(.success(account))
            case let .failure(error):
                completion(.failure(PointsError.from(error: error)))
            }
        }
    }

    func ledgers(direction: PointsDirection?,
                 page: Int,
                 size: Int,
                 completion: @escaping (Result<PointsLedgerPageBean, PointsError>) -> Void) {
        api.pointsLedgers(direction: direction,
                          page: PointsPaging.clampPage(page),
                          size: PointsPaging.clampPageSize(size)) { result in
            switch result {
            case let .success(payload):
                if payload.metadata.statusCode == 401 {
                    completion(.failure(.unauthorized))
                    return
                }
                let response = payload.response
                guard response.isSuccess else {
                    completion(.failure(PointsError.from(statusCode: payload.metadata.statusCode,
                                                         code: response.code,
                                                         message: response.message)))
                    return
                }
                // 成功码但缺 data：不得当作“空流水”伪造
                guard var pageBean = response.data else {
                    completion(.failure(.invalidResponse))
                    return
                }
                // 缺 ledgerId 的条目无法作为分页去重键，直接剔除
                pageBean.items = pageBean.items.filter { $0.isValid }
                completion(.success(pageBean))
            case let .failure(error):
                completion(.failure(PointsError.from(error: error)))
            }
        }
    }
}
