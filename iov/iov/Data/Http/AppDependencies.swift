//
//  AppDependencies.swift
//  iov
//
//  Created by CR IOS-APP-DSN-CR-036 on 2026/12/22.
//

import Foundation

/// 应用组合根（IOS-APP-DSN-CR-036）
///
/// 统一装配 `APIClient` 与 12 个分域 API 客户端；业务服务 / Intent 通过构造器注入默认取本容器，
/// 测试可注入带 Stub 的 `APIClient`（不再使用全局静态网络执行器替换）。
final class AppDependencies {

    static let shared = AppDependencies()

    let apiClient: any APIClientProtocol
    let authAPI: AuthAPI
    let accountProfileAPI: AccountProfileAPI
    let orderAPI: OrderAPI
    let exploreAPI: ExploreAPI
    let vehicleBindingAPI: VehicleBindingAPI
    let mallAPI: MallAPI
    let remoteControlAPI: RemoteControlAPI
    let pushAPI: PushAPI
    let vehicleBodyAPI: VehicleBodyAPI
    let messageAPI: MessageAPI
    let communityAPI: CommunityAPI
    let pointsAPI: PointsAPI
    let crmAPI: CrmAPI
    let serviceAPI: ServiceAPI
    let feedbackAPI: FeedbackAPI
    let afterSalesAPI: AfterSalesAPI
    let appVersionAPI: AppVersionAPI

    // 业务服务（组合根统一装配，取代旧 `ServiceContainer` 的按需新建）
    let loginService: LoginServiceProtocol
    let marketingService: MarketingServiceProtocol
    let vehicleBindingService: VehicleBindingServiceProtocol
    let vehicleBodyService: VehicleBodyServiceProtocol
    let vehicleBodyModel3dService: VehicleBodyModel3dServiceProtocol
    let crmService: CrmServiceProtocol
    let serviceService: ServiceServiceProtocol
    let serviceEnergyService: ServiceEnergyServiceProtocol
    let feedbackService: FeedbackServiceProtocol
    let afterSalesService: ServiceAfterSalesServiceProtocol
    let appVersionService: AppVersionServiceProtocol

    init(apiClient: any APIClientProtocol) {
        self.apiClient = apiClient
        self.authAPI = AuthAPI(client: apiClient)
        self.accountProfileAPI = AccountProfileAPI(client: apiClient)
        self.orderAPI = OrderAPI(client: apiClient)
        self.exploreAPI = ExploreAPI(client: apiClient)
        self.vehicleBindingAPI = VehicleBindingAPI(client: apiClient)
        self.mallAPI = MallAPI(client: apiClient)
        self.remoteControlAPI = RemoteControlAPI(client: apiClient)
        self.pushAPI = PushAPI(client: apiClient)
        self.vehicleBodyAPI = VehicleBodyAPI(client: apiClient)
        self.messageAPI = MessageAPI(client: apiClient)
        self.communityAPI = CommunityAPI(client: apiClient)
        self.pointsAPI = PointsAPI(client: apiClient)
        self.crmAPI = CrmAPI(client: apiClient)
        self.serviceAPI = ServiceAPI(client: apiClient)
        self.feedbackAPI = FeedbackAPI(client: apiClient)
        self.afterSalesAPI = AfterSalesAPI(client: apiClient)
        self.appVersionAPI = AppVersionAPI(client: apiClient)

        self.loginService = RealLoginService(api: authAPI)
        self.marketingService = RealMarketingService(api: orderAPI)
        self.vehicleBindingService = RealVehicleBindingService(api: vehicleBindingAPI)
        self.vehicleBodyService = RealVehicleBodyService(api: vehicleBodyAPI)
        self.vehicleBodyModel3dService = RealVehicleBodyModel3dService(api: vehicleBodyAPI)
        self.crmService = RealCrmService(api: crmAPI)
        self.serviceService = RealServiceService(api: serviceAPI)
        self.serviceEnergyService = RealServiceEnergyService(serviceAPI: serviceAPI,
                                                             remoteControlAPI: remoteControlAPI)
        self.feedbackService = RealFeedbackService(api: feedbackAPI)
        self.afterSalesService = RealServiceAfterSalesService(afterSalesAPI: afterSalesAPI,
                                                              remoteControlAPI: remoteControlAPI)
        self.appVersionService = RealAppVersionService(api: appVersionAPI)
    }

    private convenience init() {
        let client = APIClient(networkManager: .shared,
                               sessionRepository: AuthEnvironment.shared.sessionRepository,
                               refreshCoordinator: AuthEnvironment.shared.refreshCoordinator,
                               baseURL: { AppConfig.baseURL })
        self.init(apiClient: client)
    }
}
