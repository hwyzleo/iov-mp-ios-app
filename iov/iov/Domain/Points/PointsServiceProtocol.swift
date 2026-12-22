//
//  PointsServiceProtocol.swift
//  iov
//
//  Created by CR IOS-APP-DSN-CR-024 on 2026/12/06.
//

import Foundation

/// 积分服务（MKT-POINTS `/api/mobile/points/v1`，IOS-APP-DSN-CR-024 §D-024-2）。
///
/// 只保留 Protocol + Real：**不提供 mock 成功实现**，避免“假余额 / 假流水”回流。
/// 失败统一为 `PointsError`，调用方（MyPoints / MyPointsLedger）只消费分类结果与文案 key。
protocol PointsServiceProtocol {

    /// 拉取本人积分账户
    func account(completion: @escaping (Result<PointsAccountBean, PointsError>) -> Void)

    /// 拉取本人积分流水（`direction == nil` 表示全部；`page` 从 0 开始）
    func ledgers(direction: PointsDirection?,
                 page: Int,
                 size: Int,
                 completion: @escaping (Result<PointsLedgerPageBean, PointsError>) -> Void)
}

// MARK: - 分页口径

/// 流水分页常量（与服务端 `points.page-size-default / max` 一致）
enum PointsPaging {
    static let defaultPageSize = PointsAPI.pointsDefaultPageSize
    static let maxPageSize = PointsAPI.pointsMaxPageSize

    static func clampPageSize(_ size: Int) -> Int {
        min(max(size, 1), maxPageSize)
    }

    static func clampPage(_ page: Int) -> Int {
        max(page, 0)
    }
}
