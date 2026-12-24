//
//  VehicleNicknameStore.swift
//  iov
//
//  Created by hwyz_leo on 2026/12/24.
//

import Foundation
import Combine

/// 车辆昵称内存缓存（IOV-TSP-DSN-CR-028 消费侧）。
///
/// 唯一事实源为 IOV-TSP `GET /api/mobile/activation/v1/bindings`；
/// 缓存只保存「当前账号 ACTIVE 绑定」的 VIN → 昵称映射。
/// 未设置为无昵称（字典缺失），展示回退车架号，不伪造默认昵称。
final class VehicleNicknameStore: ObservableObject {

    static let shared = VehicleNicknameStore(service: AppDependencies.shared.vehicleBindingService)

    /// 规范化 VIN（trim + 大写）→ 昵称（非空）
    @Published private(set) var nicknames: [String: String] = [:]

    private let service: VehicleBindingServiceProtocol
    /// 刷新代次：账号/车辆切换后的迟到响应丢弃；本地更新后使旧刷新失效
    private var generation = 0
    private var isFetching = false

    init(service: VehicleBindingServiceProtocol) {
        self.service = service
    }

    /// 查询指定 VIN 的昵称（无效/缺失返回 nil）
    func nickname(for vin: String?) -> String? {
        guard let normalized = VehicleVin.normalize(vin) else { return nil }
        return nicknames[normalized]
    }

    /// 拉取当前账号全部 ACTIVE 绑定的昵称；失败保留已有缓存（不误清昵称）
    func refresh() {
        guard !isFetching else { return }
        isFetching = true
        generation &+= 1
        let requestedGeneration = generation
        service.queryVehicleBindings { [weak self] result in
            guard let self else { return }
            let apply = {
                self.isFetching = false
                guard requestedGeneration == self.generation else { return }
                guard case let .success(items) = result else { return }
                self.nicknames = Self.map(items)
            }
            if Thread.isMainThread {
                apply()
            } else {
                DispatchQueue.main.async(execute: apply)
            }
        }
    }

    /// 服务端写入成功后的本地一致更新（按返回的规范化 VIN / 昵称）
    func apply(vin: String, nickname: String?) {
        let mutate = {
            guard let normalizedVin = VehicleVin.normalize(vin) else { return }
            self.generation &+= 1
            var updated = self.nicknames
            let trimmed = nickname?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            if trimmed.isEmpty {
                updated.removeValue(forKey: normalizedVin)
            } else {
                updated[normalizedVin] = trimmed
            }
            self.nicknames = updated
        }
        if Thread.isMainThread {
            mutate()
        } else {
            DispatchQueue.main.async(execute: mutate)
        }
    }

    /// 退出登录 / 账号切换时清理内存缓存
    func clear() {
        let mutate = {
            self.generation &+= 1
            self.nicknames = [:]
        }
        if Thread.isMainThread {
            mutate()
        } else {
            DispatchQueue.main.async(execute: mutate)
        }
    }

    static func map(_ items: [VehicleBindingItemResult]) -> [String: String] {
        var result: [String: String] = [:]
        for item in items {
            guard let vin = VehicleVin.normalize(item.vin),
                  let nickname = item.vehicleNickname?.trimmingCharacters(in: .whitespacesAndNewlines),
                  !nickname.isEmpty else { continue }
            result[vin] = nickname
        }
        return result
    }
}
