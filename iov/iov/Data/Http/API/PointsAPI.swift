//
//  PointsAPI.swift
//  iov
//
//  Created by CR IOS-APP-DSN-CR-036 on 2026/12/22.
//

import Foundation
import Alamofire

/// 积分域端点（IOS-APP-DSN-CR-036）
enum PointsEndpoint: APIEndpoint {
    case account
    case ledgers(direction: PointsDirection?, page: Int, size: Int)

    var path: String {
        switch self {
        case .account:
            return PointsAPI.pointsBasePath + "/accounts/my"
        case .ledgers:
            return PointsAPI.pointsBasePath + "/accounts/my/ledgers"
        }
    }

    var method: APIHTTPMethod { .get }

    var parameters: Parameters {
        switch self {
        case .account:
            return [:]
        case let .ledgers(direction, page, size):
            var parameters: Parameters = [
                "page": max(page, 0),
                "size": min(max(size, 1), PointsAPI.pointsMaxPageSize)
            ]
            if let direction = direction {
                parameters["direction"] = direction.rawValue
            }
            return parameters
        }
    }
}

/// 积分域 API 客户端（2 个接口）
struct PointsAPI {

    static let pointsBasePath = "/api/mobile/points/v1"
    static let pointsDefaultPageSize = 10
    static let pointsMaxPageSize = 50

    private let client: any APIClientProtocol

    init(client: any APIClientProtocol = AppDependencies.shared.apiClient) {
        self.client = client
    }

    /// 本人积分账户（成功码 `000000`，`data` 为 `PointsAccountBean`）
    func pointsAccount() async -> Result<TspManager.MetadataEnvelope<PointsAccountBean>, Error> {
        await client.sendWithMetadata(PointsEndpoint.account, as: PointsAccountBean.self)
    }

    /// 本人积分流水（direction 为空表示全部；page 从 0 开始）
    func pointsLedgers(direction: PointsDirection?,
                       page: Int,
                       size: Int = PointsAPI.pointsDefaultPageSize) async -> Result<TspManager.MetadataEnvelope<PointsLedgerPageBean>, Error> {
        await client.sendWithMetadata(PointsEndpoint.ledgers(direction: direction, page: page, size: size),
                                      as: PointsLedgerPageBean.self)
    }
}
