//
//  ServiceModel.swift
//  iov
//
//  Created by hwyz_leo on 2024/9/1.
//

import SwiftUI

final class ServiceModel: ObservableObject, ServiceModelStateProtocol {
    @Published private(set) var contentState: ServiceTypes.Model.ContentState = .loading
    @Published private(set) var page: ServicePageViewState?
    @Published private(set) var isRefreshing = false
    @Published private(set) var presentationError: ServiceFailure?
    @Published private(set) var toastMessageKey: String?
    @Published private(set) var lastUpdatedAt: Date?
    @Published private(set) var energyStates: [String: ServiceEnergyState] = [:]

    func energyState(for componentId: String) -> ServiceEnergyState? {
        energyStates[componentId]
    }
}

// MARK: - Action Protocol

extension ServiceModel: ServiceModelActionProtocol {

    func displayLoading() {
        if page == nil {
            contentState = .loading
        }
        presentationError = nil
    }

    /// `MviModelActionProtocol` 兼容入口：仅失败文案不可用，统一归为 `.unknown`
    func displayError(text: String) {
        if page == nil {
            contentState = .error(.unknown)
        } else {
            presentationError = .unknown
        }
        isRefreshing = false
    }

    func displayBlockingError(_ failure: ServiceFailure) {
        contentState = .error(failure)
        isRefreshing = false
        presentationError = nil
    }

    func applyPage(_ page: ServicePageViewState, failure: ServiceFailure?) {
        self.page = page
        contentState = page.hasRenderableComponent ? .content : .empty
        isRefreshing = false
        lastUpdatedAt = Date()
        presentationError = failure
    }

    func applyNotModified() {
        isRefreshing = false
        lastUpdatedAt = Date()
        presentationError = nil
        if page == nil {
            contentState = .empty
        }
    }

    func applyRefreshFailure(_ failure: ServiceFailure) {
        isRefreshing = false
        presentationError = failure
        if page == nil {
            contentState = .error(failure)
        }
    }

    func clearContentForContextChange() {
        page = nil
        contentState = .loading
        isRefreshing = false
        presentationError = nil
        toastMessageKey = nil
        lastUpdatedAt = nil
        energyStates = [:]
    }

    func setRefreshing(_ refreshing: Bool) {
        isRefreshing = refreshing
    }

    func clearPresentationError() {
        presentationError = nil
    }

    func showToast(messageKey: String) {
        toastMessageKey = messageKey
    }

    func dismissToast() {
        toastMessageKey = nil
    }

    func setEnergyState(_ state: ServiceEnergyState?, for componentId: String) {
        if let state = state {
            energyStates[componentId] = state
        } else {
            energyStates.removeValue(forKey: componentId)
        }
    }

    func clearEnergyStates() {
        guard !energyStates.isEmpty else { return }
        energyStates = [:]
    }

    func retainEnergyStates(keeping ids: Set<String>) {
        guard energyStates.keys.contains(where: { !ids.contains($0) }) else { return }
        energyStates = energyStates.filter { ids.contains($0.key) }
    }
}

// MARK: - Route

extension ServiceModel: ServiceModelRouterProtocol {

    func closeScreen() {}

    func routeToWeb(_ url: URL) {
        AppRouter.shared.present(.service(.web(url)))
    }

    func routeToNative(_ destination: ServiceNativeDestination) {
        // 本期服务域 NATIVE 注册表为空；未来登记落地页时在此接入类型化路由
        SafeLog.log("service native destination ignored:", destination.routeCode)
    }

    func routeToVehicleBinding() {
        // 未绑定车辆（401202）：引导到车辆 Tab（车辆页含扫码绑定入口）
        AppGlobalState.shared.selectedTab = 2
    }
}
