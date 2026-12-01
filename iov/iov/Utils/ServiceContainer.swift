//
//  ServiceContainer.swift
//  iov
//
//  Created by Gemini on 2026/3/14.
//

import Foundation

/// 依赖注入容器，用于管理全局的服务实例
struct ServiceContainer {

    /// 获取车辆相关的业务服务。
    ///
    /// 注意：**远控与车况快照不走此入口**（见 `remoteControlService` / `statusSnapshotService`）。
    static var vehicleService: VehicleServiceProtocol {
        if AppGlobalState.shared.isMock {
            return MockVehicleService()
        }
        return RealVehicleService()
    }

    /// 获取车辆绑定（关系 / 扫码 / 确认 / 操作恢复）服务。
    /// 不使用 mock 伪造绑定结果，始终走真实链路。
    static var vehicleBindingService: VehicleBindingServiceProtocol {
        return RealVehicleBindingService()
    }

    /// 远控服务（提交 / 查询）。
    ///
    /// **无条件真实**：与 `AppGlobalState.isMock` 解耦（IOS-APP-DSN-CR-014 §13.3）。
    /// Release 包内**不得**提供把车控切回 mock 的开关。
    static var remoteControlService: RemoteControlServiceProtocol {
        return RealRemoteControlService()
    }

    /// 车况快照服务（读取 / 刷新）。同样**无条件真实**。
    static var statusSnapshotService: StatusSnapshotServiceProtocol {
        return RealStatusSnapshotService()
    }

/// 设备推送端点上报编排（IOS-APP-DSN-CR-015 §23）。
    /// 上报失败静默退避，不得阻塞登录与登出；`channel` 固定 JPUSH。
    static var pushEndpointReporter: PushEndpointReporting {
        return PushEndpointReporter.shared
    }

    /// 获取登录相关的业务服务
    static var loginService: LoginServiceProtocol {
        return RealLoginService()
    }
    
    /// 获取购车营销相关的业务服务
    static var marketingService: MarketingServiceProtocol {
        return RealMarketingService()
    }
}
