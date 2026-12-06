//
//  PointsTestSupport.swift
//  iovTests
//
//  Created by CR IOS-APP-DSN-CR-024 on 2026/12/06.
//

import Foundation
import XCTest
@testable import iov

// MARK: - 响应包络 / JSON

/// MKT-POINTS `ApiResponse` 包络（成功 `code=000000`；失败可携带业务码）
func pointsEnvelope(data: Any? = nil, code: String = "000000", message: String? = nil) -> Data {
    var payload: [String: Any] = [
        "code": code,
        "message": message ?? (code == "000000" ? "ok" : "error"),
        "ts": 1_700_000_000_000,
        "timestamp": 1_700_000_000_000
    ]
    if let data = data {
        payload["data"] = data
    }
    return try! JSONSerialization.data(withJSONObject: payload)
}

// MARK: - 夹具

func pointsAccountJSON(userId: Any = "user-1",
                       pointsType: Any = "POINTS",
                       balance: Any = 120,
                       totalEarned: Any = 150,
                       totalConsumed: Any = 30,
                       status: Any = "ENABLED",
                       lockVersion: Any = 3,
                       updatedAt: Any? = "2026-12-06T08:00:00Z") -> [String: Any] {
    var payload: [String: Any] = [
        "userId": userId,
        "pointsType": pointsType,
        "balance": balance,
        "totalEarned": totalEarned,
        "totalConsumed": totalConsumed,
        "status": status,
        "lockVersion": lockVersion
    ]
    if let updatedAt = updatedAt { payload["updatedAt"] = updatedAt }
    return payload
}

func pointsLedgerJSON(ledgerId: String = "ledger-1",
                      userId: Any = "user-1",
                      pointsType: Any = "POINTS",
                      direction: Any = "EARN",
                      amount: Any = 10,
                      balanceAfter: Any = 120,
                      sourceType: Any? = "COMMUNITY_POST",
                      consumeType: Any? = nil,
                      bizId: Any? = "biz-1",
                      requestId: Any? = "req-1",
                      refLedgerId: Any? = nil,
                      operatorName: Any? = nil,
                      occurredAt: Any? = "2026-12-06T08:00:00Z",
                      remark: Any? = nil) -> [String: Any] {
    var payload: [String: Any] = [
        "ledgerId": ledgerId,
        "userId": userId,
        "pointsType": pointsType,
        "direction": direction,
        "amount": amount,
        "balanceAfter": balanceAfter
    ]
    if let sourceType = sourceType { payload["sourceType"] = sourceType }
    if let consumeType = consumeType { payload["consumeType"] = consumeType }
    if let bizId = bizId { payload["bizId"] = bizId }
    if let requestId = requestId { payload["requestId"] = requestId }
    if let refLedgerId = refLedgerId { payload["refLedgerId"] = refLedgerId }
    if let operatorName = operatorName { payload["operator"] = operatorName }
    if let occurredAt = occurredAt { payload["occurredAt"] = occurredAt }
    if let remark = remark { payload["remark"] = remark }
    return payload
}

func pointsPagePayload(items: [[String: Any]],
                       total: Int = 0,
                       page: Int = 0,
                       size: Int = 10) -> [String: Any] {
    return [
        "items": items,
        "total": total,
        "page": page,
        "size": size
    ]
}

func makePointsAccount(userId: String = "user-1",
                       balance: Int64 = 120,
                       totalEarned: Int64 = 150,
                       totalConsumed: Int64 = 30,
                       status: String = "ENABLED",
                       updatedAtText: String? = "2026-12-06T08:00:00Z") -> PointsAccountBean {
    return PointsAccountBean(userId: userId,
                             pointsType: "POINTS",
                             balance: balance,
                             totalEarned: totalEarned,
                             totalConsumed: totalConsumed,
                             status: status,
                             lockVersion: 0,
                             updatedAtText: updatedAtText)
}

func makePointsLedger(ledgerId: String = "ledger-1",
                      direction: String = "EARN",
                      amount: Int64 = 10,
                      balanceAfter: Int64 = 120,
                      sourceType: String? = "COMMUNITY_POST",
                      consumeType: String? = nil,
                      occurredAtText: String? = "2026-12-06T08:00:00Z",
                      remark: String? = nil) -> PointsLedgerBean {
    return PointsLedgerBean(ledgerId: ledgerId,
                            userId: "user-1",
                            pointsType: "POINTS",
                            direction: direction,
                            amount: amount,
                            balanceAfter: balanceAfter,
                            sourceType: sourceType,
                            consumeType: consumeType,
                            occurredAtText: occurredAtText,
                            remark: remark)
}

func makePointsPage(_ items: [PointsLedgerBean],
                    total: Int64? = nil,
                    page: Int = 0,
                    size: Int = 10) -> PointsLedgerPageBean {
    return PointsLedgerPageBean(items: items,
                                total: total ?? Int64(items.count),
                                page: page,
                                size: size)
}

func decodePointsAccount(_ payload: [String: Any]) throws -> PointsAccountBean {
    let data = try JSONSerialization.data(withJSONObject: payload)
    return try JSONDecoder().decode(PointsAccountBean.self, from: data)
}

func decodePointsLedger(_ payload: [String: Any]) throws -> PointsLedgerBean {
    let data = try JSONSerialization.data(withJSONObject: payload)
    return try JSONDecoder().decode(PointsLedgerBean.self, from: data)
}

func decodePointsPage(_ payload: [String: Any]) throws -> PointsLedgerPageBean {
    let data = try JSONSerialization.data(withJSONObject: payload)
    return try JSONDecoder().decode(PointsLedgerPageBean.self, from: data)
}

// MARK: - 服务替身（仅 Intent / Model 单测；生产链路无 mock 实现）

final class PointsStubService: PointsServiceProtocol {

    private(set) var accountCalls = 0
    private(set) var ledgerCalls: [(direction: PointsDirection?, page: Int, size: Int)] = []

    var accountHandler: () -> Result<PointsAccountBean, PointsError> = { .success(makePointsAccount()) }
    var ledgersHandler: (PointsDirection?, Int, Int) -> Result<PointsLedgerPageBean, PointsError> = { _, _, _ in
        .success(makePointsPage([]))
    }

    func account(completion: @escaping (Result<PointsAccountBean, PointsError>) -> Void) {
        accountCalls += 1
        completion(accountHandler())
    }

    func ledgers(direction: PointsDirection?,
                 page: Int,
                 size: Int,
                 completion: @escaping (Result<PointsLedgerPageBean, PointsError>) -> Void) {
        ledgerCalls.append((direction, page, size))
        completion(ledgersHandler(direction, page, size))
    }
}

/// 会话失效回调计数替身
final class PointsSessionExpirySpy {
    private(set) var count = 0

    func handle() {
        count += 1
    }
}

// MARK: - 组装

func makeMyPointsSUT(service: PointsStubService = PointsStubService(),
                     expiry: PointsSessionExpirySpy = PointsSessionExpirySpy()) -> (model: MyPointsModel,
                                                                                   intent: MyPointsIntent,
                                                                                   service: PointsStubService,
                                                                                   expiry: PointsSessionExpirySpy) {
    let model = MyPointsModel()
    let intent = MyPointsIntent(model: model,
                                service: service,
                                sessionExpiryHandler: { expiry.handle() })
    return (model, intent, service, expiry)
}

func makeMyPointsLedgerSUT(service: PointsStubService = PointsStubService(),
                           expiry: PointsSessionExpirySpy = PointsSessionExpirySpy()) -> (model: MyPointsLedgerModel,
                                                                                         intent: MyPointsLedgerIntent,
                                                                                         service: PointsStubService,
                                                                                         expiry: PointsSessionExpirySpy) {
    let model = MyPointsLedgerModel()
    let intent = MyPointsLedgerIntent(model: model,
                                      service: service,
                                      sessionExpiryHandler: { expiry.handle() })
    return (model, intent, service, expiry)
}
