//
//  ServiceAfterSalesService.swift
//  iov
//
//  Created by CR IOS-APP-DSN-CR-048 on 2026/12/30.
//
//  售后服务组件 / 落地页数据编排（唯一网络出口：TSP status + AfterSalesAPI）：
//  1. 未登录 → 零请求，`.loginRequired`（优先于未绑定判断）
//  2. 未绑定（本地无 VIN）→ 零请求，`.unbound`
//  3. TSP status 位置矩阵（复用 ServiceEnergyLocationPolicy）：
//     未授权 / 不可用 → 零门店查询；STALE 按车辆最后位置正常查询并展示（保留 collectedAt）
//  4. FRESH / VALID / STALE → AfterSalesAPI.list(radiusMeters=组件配置) 或 store(dealershipCode)
//

import Foundation

/// 售后组件运行上下文（与 `ServiceEnergyContext` 同构：按账号 / 车辆隔离）
struct ServiceAfterSalesContext: Equatable {
    let isLoggedIn: Bool
    let userId: String?
    let vin: String?

    init(isLoggedIn: Bool, userId: String? = nil, vin: String? = nil) {
        self.isLoggedIn = isLoggedIn
        let trimmedUser = userId?.trimmingCharacters(in: .whitespacesAndNewlines)
        self.userId = trimmedUser?.isEmpty == false ? trimmedUser : nil
        let trimmedVin = vin?.trimmingCharacters(in: .whitespacesAndNewlines)
        self.vin = trimmedVin?.isEmpty == false ? trimmedVin : nil
    }

    static func current() -> ServiceAfterSalesContext {
        let session = AuthEnvironment.shared.sessionRepository.loadSession()
        let isLoggedIn = session?.hasCredentials == true
        return ServiceAfterSalesContext(isLoggedIn: isLoggedIn,
                                        userId: isLoggedIn ? session?.userId : nil,
                                        vin: VehicleManager.shared.getCurrentVin())
    }
}

protocol ServiceAfterSalesServiceProtocol {
    var currentContext: ServiceAfterSalesContext { get }
    /// 加载售后服务组件（车辆位置矩阵 + 附近门店列表；失败折叠为状态，不抛错）
    func loadNearby(config: ServiceAfterSalesConfig,
                    completion: @escaping (ServiceAfterSalesState) -> Void)
    /// 加载门店详情（落地页：门店详情 / 售后预约占位）
    func loadStore(dealershipCode: String,
                   completion: @escaping (Result<ServiceAfterSalesStore, ServiceAfterSalesFailure>) -> Void)
}

final class RealServiceAfterSalesService: ServiceAfterSalesServiceProtocol {

    private let afterSalesAPI: AfterSalesAPI
    private let remoteControlAPI: RemoteControlAPI
    private let contextProvider: () -> ServiceAfterSalesContext
    private let now: () -> Date

    init(afterSalesAPI: AfterSalesAPI = AppDependencies.shared.afterSalesAPI,
         remoteControlAPI: RemoteControlAPI = AppDependencies.shared.remoteControlAPI,
         contextProvider: @escaping () -> ServiceAfterSalesContext = { ServiceAfterSalesContext.current() },
         now: @escaping () -> Date = Date.init) {
        self.afterSalesAPI = afterSalesAPI
        self.remoteControlAPI = remoteControlAPI
        self.contextProvider = contextProvider
        self.now = now
    }

    var currentContext: ServiceAfterSalesContext {
        contextProvider()
    }

    // MARK: - 附近门店（位置矩阵）

    func loadNearby(config: ServiceAfterSalesConfig,
                    completion: @escaping (ServiceAfterSalesState) -> Void) {
        let context = contextProvider()

        guard context.isLoggedIn else {
            completion(.loginRequired)
            return
        }
        guard let vin = context.vin, !vin.isEmpty else {
            completion(.unbound)
            return
        }

        Task { @MainActor in
            let state = await self.loadNearbyState(config: config, vin: vin)
            completion(state)
        }
    }

    private func loadNearbyState(config: ServiceAfterSalesConfig, vin: String) async -> ServiceAfterSalesState {
        let statusResult = await remoteControlAPI.getVehicleStatus(vin: vin)
        let snapshot: VehicleStatusSnapshotDTO
        switch statusResult {
        case let .failure(error):
            return Self.state(for: ServiceAfterSalesFailure.from(error: error))
        case let .success(envelope):
            if let failure = Self.envelopeFailure(statusCode: envelope.statusCode,
                                                  code: envelope.envelope.code) {
                return Self.state(for: failure)
            }
            guard envelope.isBusinessSuccess, let data = envelope.envelope.data else {
                return Self.state(for: ServiceAfterSalesFailure.from(statusCode: envelope.statusCode,
                                                                     code: envelope.envelope.code))
            }
            if envelope.statusCode == 401 { return .loginRequired }
            snapshot = data
        }

        // 复用能源位置策略（不复制漂移）：未授权 / 不可用返回阻断态，STALE 按最后位置继续
        let outcome = ServiceEnergyLocationPolicy.resolve(snapshot: snapshot, now: now())
        let location: ServiceEnergyLocation
        switch outcome {
        case .unauthorized:
            return .locationUnauthorized
        case .unavailable:
            return .locationUnavailable
        case let .stale(lastLocation):
            location = lastLocation
        case let .fresh(freshLocation):
            location = freshLocation
        }

        let listResult = await afterSalesAPI.list(lng: location.longitude,
                                                  lat: location.latitude,
                                                  radiusMeters: config.radiusMeters)
        switch listResult {
        case let .failure(error):
            return Self.state(for: ServiceAfterSalesFailure.from(error: error))
        case let .success(metadata):
            let statusCode = metadata.metadata.statusCode
            if statusCode == 401 {
                return .loginRequired
            }
            let response = metadata.response
            if let failure = Self.envelopeFailure(statusCode: statusCode, code: response.code) {
                return Self.state(for: failure)
            }
            guard response.isSuccess, let dtos = response.data else {
                return Self.state(for: ServiceAfterSalesFailure.from(statusCode: statusCode,
                                                                     code: response.code))
            }
            if dtos.isEmpty {
                return .empty
            }
            let stores = ServiceAfterSalesMapper.mapStores(dtos)
            return .content(ServiceAfterSalesContentState(config: config,
                                                          location: location,
                                                          stores: stores))
        }
    }

    // MARK: - 门店详情

    func loadStore(dealershipCode: String,
                   completion: @escaping (Result<ServiceAfterSalesStore, ServiceAfterSalesFailure>) -> Void) {
        let code = dealershipCode.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !code.isEmpty else {
            completion(.failure(.invalidParameter))
            return
        }
        let context = contextProvider()
        guard context.isLoggedIn else {
            completion(.failure(.unauthorized))
            return
        }

        Task { @MainActor in
            let result = await self.afterSalesAPI.store(dealershipCode: code)
            switch result {
            case let .failure(error):
                completion(.failure(ServiceAfterSalesFailure.from(error: error)))
            case let .success(metadata):
                let statusCode = metadata.metadata.statusCode
                if statusCode == 401 {
                    completion(.failure(.unauthorized))
                    return
                }
                let response = metadata.response
                if let failure = Self.envelopeFailure(statusCode: statusCode, code: response.code) {
                    completion(.failure(failure))
                    return
                }
                guard response.isSuccess, let dto = response.data else {
                    completion(.failure(ServiceAfterSalesFailure.from(statusCode: statusCode,
                                                                      code: response.code)))
                    return
                }
                let store = ServiceAfterSalesMapper.mapStore(dto)
                if ServiceAfterSalesPresenter.isServiceUnavailable(store) {
                    completion(.failure(.notFound))
                    return
                }
                completion(.success(store))
            }
        }
    }

    // MARK: - 包络判定

    private static func envelopeFailure(statusCode: Int, code: String) -> ServiceAfterSalesFailure? {
        if statusCode == 401 { return .unauthorized }
        if statusCode == 404 || statusCode == 313 { return .notFound }
        if (500...599).contains(statusCode) { return .dataSource }
        let trimmedCode = code.trimmingCharacters(in: .whitespacesAndNewlines)
        if trimmedCode == "000000" || trimmedCode == "0" {
            if (400...499).contains(statusCode) { return .dataSource }
            return nil
        }
        return ServiceAfterSalesFailure.from(statusCode: statusCode, code: trimmedCode)
    }

    private static func state(for failure: ServiceAfterSalesFailure) -> ServiceAfterSalesState {
        switch failure {
        case .unauthorized:
            return .loginRequired
        case .notBound:
            return .unbound
        default:
            return .error(failure)
        }
    }
}
