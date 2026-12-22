//
//  SettingIntent.swift
//  iov
//
//  Created by hwyz_leo on 2024/9/1.
//

import SwiftUI

class SettingIntent: MviIntentProtocol {
    private weak var modelAction: SettingModelActionProtocol?
    private weak var modelRouter: SettingModelRouterProtocol?
    /// 推送端点上报（IOS-APP-DSN-CR-015 D-015-6）：登出前清除端点
    private let pushReporter: PushEndpointReporting
    private let authAPI: AuthAPI

    init(model: SettingModelActionProtocol & SettingModelRouterProtocol,
         pushReporter: PushEndpointReporting = ServiceContainer.pushEndpointReporter,
         authAPI: AuthAPI = AppDependencies.shared.authAPI) {
        self.modelAction = model
        self.modelRouter = model
        self.pushReporter = pushReporter
        self.authAPI = authAPI
    }
    
    func viewOnAppear() {}
}

extension SettingIntent: SettingIntentProtocol {
    func onTapLogin() {
        modelRouter?.routeToLogin()
    }
    func onTapBack() {
        modelRouter?.closeScreen()
    }
    func onTapProfile() {
        modelRouter?.routeToProfile()
    }
    func onTapPermissionManagement() {
        modelRouter?.routeToPermissionManagement()
    }
    func onTapClearCache() {}
    func onTapAboutUs() {
        modelRouter?.routeToAboutUs()
    }
    func onTapLanguageSetting() {
        modelRouter?.routeToLanguageSetting()
    }
//    func onTapAccountChange() {
//        modelRouter?.routeToAccountChange()
//    }
//    func onTapAccountSecurity() {
//        modelRouter?.routeToAccountSecurity()
//    }
//    func onTapAccountBinding() {
//        modelRouter?.routeToAccountBinding()
//    }
//    func onTapPrivillege() {
//        modelRouter?.routeToPrivillege()
//    }
//    func onTapUserProtocol() {
//        modelRouter?.routeToUserProtocol()
//    }
//    func onTapCommunityConvention() {
//        modelRouter?.routeToCommunityConvention()
//    }
//    func onTapPrivacyAgreement() {
//        modelRouter?.routeToPrivacyAgreement()
//    }
    func onTapLogout() {
        // 先清除推送端点再登出（FR-IOS-015-09）：登出会撤销会话，之后无法再鉴权上报；
        // 清除失败/超时不得阻塞登出，因此设 3s 上限后照常走登出。
        pushReporter.clearBeforeLogout(timeout: 3) { [weak self] in
            guard let self = self else { return }
            Task { @MainActor in
                let result = await self.authAPI.logout()
                switch result {
                case .success(let response):
                    if !response.isSuccess {
                        SafeLog.log("退出登录失败:", response.code)
                    }
                case .failure(let error):
                    SafeLog.log("退出登录请求失败:", AuthError.mapNetworkError(error).logCategory)
                }
                // 无论服务端结果如何，本地会话都必须清理并发布未登录状态
                DispatchQueue.main.async {
                    AuthEnvironment.shared.handleLogoutCompleted()
                    self.modelAction?.logout()
                }
            }
        }
    }
}
