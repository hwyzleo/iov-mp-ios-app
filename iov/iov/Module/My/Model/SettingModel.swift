//
//  SettingModel.swift
//  iov
//
//  Created by hwyz_leo on 2024/9/1.
//

import SwiftUI

final class SettingModel: ObservableObject, SettingModelStateProtocol {
    @Published var contentState: MyTypes.Model.SettingContentState = .content
}

// MARK: - Action Protocol

extension SettingModel: SettingModelActionProtocol {
    func displayLoading() {}
    
    func update() {
        contentState = .content
    }
    func logout() {
        AppRouter.shared.pop()
    }
    func displayError(text: String) {
        
    }
}

// MARK: - Route

extension SettingModel: SettingModelRouterProtocol {
    func closeScreen() {
        AppRouter.shared.pop()
    }
    func routeToLogin() {
        AppRouter.shared.push(.login)
    }
    func routeToProfile() {
        AppRouter.shared.push(.my(.profile))
    }
    func routeToPermissionManagement() {
        AppRouter.shared.push(.my(.permissionManagement))
    }
    func routeToAboutUs() {
        AppRouter.shared.push(.my(.aboutUs))
    }
    func routeToLanguageSetting() {
        AppRouter.shared.push(.my(.languageSetting))
    }
    func routeToSetting() {
        AppRouter.shared.push(.my(.setting))
    }
}

extension MyTypes.Model {
    enum SettingContentState {
        case loading
        case content
        case error(text: String)
    }
}
