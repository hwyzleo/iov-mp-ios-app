//
//  ServiceEnergyService.swift
//  iov
//
//  Created by CR IOS-APP-DSN-CR-045 on 2026/12/28.
//
//  能源组件数据编排（唯一网络出口：TSP status + IOV-ES nearby）：
//  1. 未登录 → 零请求，`.loginRequired`（优先于未绑定判断）
//  2. 未绑定（本地无 VIN）→ 零请求，`.unbound`
//  3. TSP status 位置矩阵：未授权 / 不可用 / STALE（车辆最后位置）/ FRESH
//     - 未授权 / 不可用不调用 nearby；STALE 按车辆最后位置正常调用 nearby（保留采集时间，不冒充实时）
//  4. FRESH/VALID 与 STALE（最后位置）→ nearby(pageSize=1) → total/radiusStationTotal 双字段判定
//

import Foundation

/// 能源组件运行上下文（按账号 / 车辆隔离；上下文变化时 Intent 丢弃迟到响应并重判）
struct ServiceEnergyContext: Equatable {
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

    static func current() -> ServiceEnergyContext {
        let session = AuthEnvironment.shared.sessionRepository.loadSession()
        let isLoggedIn = session?.hasCredentials == true
        return ServiceEnergyContext(isLoggedIn: isLoggedIn,
                                    userId: isLoggedIn ? session?.userId : nil,
                                    vin: VehicleManager.shared.getCurrentVin())
    }
}

protocol ServiceEnergyServiceProtocol {
    var currentContext: ServiceEnergyContext { get }
    /// 加载能源组件展示状态（不含 `.loading`；失败也折叠为状态，不抛错）
    func loadEnergy(config: ServiceEnergyConfig,
                    completion: @escaping (ServiceEnergyState) -> Void)
}

final class RealServiceEnergyService: ServiceEnergyServiceProtocol {

    private let serviceAPI: ServiceAPI
    private let remoteControlAPI: RemoteControlAPI
    private let contextProvider: () -> ServiceEnergyContext
    private let now: () -> Date

    init(serviceAPI: ServiceAPI = AppDependencies.shared.serviceAPI,
         remoteControlAPI: RemoteControlAPI = AppDependencies.shared.remoteControlAPI,
         contextProvider: @escaping () -> ServiceEnergyContext = { ServiceEnergyContext.current() },
         now: @escaping () -> Date = Date.init) {
        self.serviceAPI = serviceAPI
        self.remoteControlAPI = remoteControlAPI
        self.contextProvider = contextProvider
        self.now = now
    }

    var currentContext: ServiceEnergyContext {
        contextProvider()
    }

    func loadEnergy(config: ServiceEnergyConfig,
                    completion: @escaping (ServiceEnergyState) -> Void) {
        let context = contextProvider()

        // 1) 未登录：不发起请求，走登录门禁（优先于未绑定判定）
        guard context.isLoggedIn else {
            completion(.loginRequired)
            return
        }
        // 2) 未绑定车辆：不调 TSP 位置、不调 nearby，零请求
        guard let vin = context.vin, !vin.isEmpty else {
            completion(.unbound)
            return
        }

        Task { @MainActor in
            let state = await self.loadState(config: config, vin: vin)
            completion(state)
        }
    }

    // MARK: - 编排

    private func loadState(config: ServiceEnergyConfig, vin: String) async -> ServiceEnergyState {
        // 3) TSP 车辆状态快照（位置唯一来源）
        let statusResult = await remoteControlAPI.getVehicleStatus(vin: vin)
        let snapshot: VehicleStatusSnapshotDTO
        switch statusResult {
        case let .failure(error):
            return Self.state(for: ServiceEnergyFailure.from(error: error))
        case let .success(envelope):
            if let failure = Self.envelopeFailure(statusCode: envelope.statusCode,
                                                  code: envelope.code) {
                return Self.state(for: failure)
            }
            guard envelope.isBusinessSuccess, let data = envelope.envelope.data else {
                return Self.state(for: ServiceEnergyFailure.from(statusCode: envelope.statusCode,
                                                                 code: envelope.code))
            }
            // HTTP 401 时即使包络存在也按登录处理
            if envelope.statusCode == 401 { return .loginRequired }
            snapshot = data
        }

        let outcome = ServiceEnergyLocationPolicy.resolve(snapshot: snapshot, now: now())
        let location: ServiceEnergyLocation
        switch outcome {
        case .unauthorized:
            return .locationUnauthorized
        case .unavailable:
            return .locationUnavailable
        case let .stale(lastLocation):
            // STALE：作为车辆最后位置正常用于 nearby / 地图主标注（保留采集时间，不冒充实时）
            location = lastLocation
        case let .fresh(freshLocation):
            location = freshLocation
        }

        // 4) IOV-ES nearby（pageSize=1 取主推站点；页级 total/radiusStationTotal）
        let nearbyResult = await serviceAPI.nearbyStations(
            lng: location.longitude,
            lat: location.latitude,
            radiusKm: config.radiusKilometers,
            onlyAvailable: config.onlyAvailable,
            sourceScope: config.sourceScope,
            pageNum: 1,
            pageSize: 1
        )
        switch nearbyResult {
        case let .failure(error):
            return Self.state(for: ServiceEnergyFailure.from(error: error))
        case let .success(metadata):
            let statusCode = metadata.metadata.statusCode
            if statusCode == 401 {
                return .loginRequired
            }
            let response = metadata.response
            let failure = Self.envelopeFailure(statusCode: statusCode, code: response.code)
            if let failure = failure {
                return Self.state(for: failure)
            }
            guard response.isSuccess, let pageDTO = response.data else {
                return Self.state(for: ServiceEnergyFailure.from(statusCode: statusCode,
                                                                 code: response.code))
            }
            let page = ServiceEnergyMapper.map(pageDTO)
            let footer = ServiceEnergyFooter.resolve(total: page.total,
                                                     radiusStationTotal: page.radiusStationTotal)
            switch footer {
            case .empty:
                return .empty
            case let .noAvailable(radiusTotal):
                return .noAvailable(radiusStationTotal: radiusTotal)
            case let .total(total):
                return .content(ServiceEnergyContentState(config: config,
                                                          location: location,
                                                          station: page.station,
                                                          total: total,
                                                          radiusStationTotal: page.radiusStationTotal))
            }
        }
    }

    /// HTTP 状态优先判定；已知业务码（802002 / 401202 / 407011 / 407018 / 100001 / 401206 / 105024 等）保留语义
    private static func envelopeFailure(statusCode: Int, code: String) -> ServiceEnergyFailure? {
        if statusCode == 401 { return .notLoggedIn }
        if (500...599).contains(statusCode) { return .dataSource }
        if code == "000000" || code == "0" {
            if (400...499).contains(statusCode) { return .dataSource }
            return nil
        }
        return ServiceEnergyFailure.from(statusCode: statusCode, code: code)
    }

    private static func state(for failure: ServiceEnergyFailure) -> ServiceEnergyState {
        switch failure {
        case .notLoggedIn:
            return .loginRequired
        case .notBound:
            return .unbound
        default:
            return .error(failure)
        }
    }
}
