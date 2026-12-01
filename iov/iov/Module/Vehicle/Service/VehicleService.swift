//
//  VehicleService.swift
//  iov
//
//  Created by Gemini on 2026/3/14.
//

import Foundation

/// 车辆业务服务协议
protocol VehicleServiceProtocol {
    /// 车况摘要（续航 / 能源等**非远控**字段；远控字段一律走快照）
    func getVehicleIndex(completion: @escaping (Result<TspResponse<VehicleIndex>, Error>) -> Void)
}

/// 真实的 TSP API 实现
class RealVehicleService: VehicleServiceProtocol {
    func getVehicleIndex(completion: @escaping (Result<TspResponse<VehicleIndex>, Error>) -> Void) {
        TspApi.getVehicleIndex(completion: completion)
    }
}

/// Mock 数据实现
class MockVehicleService: VehicleServiceProtocol {
    func getVehicleIndex(completion: @escaping (Result<TspResponse<VehicleIndex>, Error>) -> Void) {
        // 模拟网络延迟
        DispatchQueue.global().asyncAfter(deadline: .now() + 0.5) {
            let mockData = mockVehicleIndex()
            let response = TspResponse(code: "000000", message: "Success", ts: Int64(Date().timeIntervalSince1970 * 1000), data: mockData, traceId: nil, timestamp: Int64(Date().timeIntervalSince1970 * 1000))
            DispatchQueue.main.async {
                completion(.success(response))
            }
        }
    }
}
