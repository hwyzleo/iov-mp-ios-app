//
//  AfterSalesPageIntents.swift
//  iov
//
//  Created by CR IOS-APP-DSN-CR-048 on 2026/12/30.
//
//  售后三个原生落地页 MVI Intent：
//  - 门店详情页：AfterSalesAPI.store(dealershipCode)
//  - 附近门店列表页：复用售后位置矩阵与 list(radiusMeters=5000)
//  - 售后预约页：仅门店信息 + 占位文案，不提交预约
//

import Foundation

// MARK: - 门店详情 Intent

protocol AfterSalesStoreIntentProtocol: MviIntentProtocol {
    func onRefresh()
    func onRetry()
    func onLoginCompleted()
    func onContextChanged()
    func close()
}

final class AfterSalesStoreIntent: AfterSalesStoreIntentProtocol {

    private weak var modelAction: AfterSalesStoreModelActionProtocol?
    private weak var modelRouter: AfterSalesStoreModelRouterProtocol?
    private weak var modelState: AfterSalesStoreModelStateProtocol?

    private let service: ServiceAfterSalesServiceProtocol
    private let dealershipCode: String

    private var generation = 0
    private var isLoading = false

    init(model: AfterSalesStoreModelActionProtocol & AfterSalesStoreModelRouterProtocol & AfterSalesStoreModelStateProtocol,
         dealershipCode: String,
         service: ServiceAfterSalesServiceProtocol = AppDependencies.shared.afterSalesService) {
        self.modelAction = model
        self.modelRouter = model
        self.modelState = model
        self.dealershipCode = dealershipCode.trimmingCharacters(in: .whitespacesAndNewlines)
        self.service = service
    }

    func viewOnAppear() {
        load()
    }

    func onRefresh() {
        load(force: true)
    }

    func onRetry() {
        load(force: true)
    }

    func onLoginCompleted() {
        load(force: true)
    }

    func onContextChanged() {
        generation += 1
        isLoading = false
        guard service.currentContext.isLoggedIn else {
            modelAction?.setState(.loginRequired)
            return
        }
        load(force: true)
    }

    func close() {
        modelRouter?.closeScreen()
    }

    private func load(force: Bool = false) {
        if !force && isLoading { return }
        guard !dealershipCode.isEmpty else {
            modelAction?.setState(.error(.invalidParameter))
            return
        }
        let context = service.currentContext
        guard context.isLoggedIn else {
            modelAction?.setState(.loginRequired)
            return
        }
        isLoading = true
        generation += 1
        let requestGeneration = generation
        modelAction?.setState(.loading)

        service.loadStore(dealershipCode: dealershipCode) { [weak self] result in
            guard let self = self else { return }
            guard self.generation == requestGeneration else { return }
            guard self.service.currentContext == context else { return }
            self.isLoading = false
            switch result {
            case let .success(store):
                if ServiceAfterSalesPresenter.isServiceUnavailable(store) {
                    self.modelAction?.setState(.notFound)
                } else {
                    self.modelAction?.setState(.content(store))
                }
            case let .failure(failure):
                switch failure {
                case .unauthorized:
                    self.modelAction?.setState(.loginRequired)
                case .notFound:
                    self.modelAction?.setState(.notFound)
                default:
                    self.modelAction?.setState(.error(failure))
                }
            }
        }
    }
}

// MARK: - 附近门店列表 Intent

protocol AfterSalesStoreListIntentProtocol: MviIntentProtocol {
    func onRefresh()
    func onRetry()
    func onLoginCompleted()
    func onContextChanged()
    func onTapStore(_ store: ServiceAfterSalesStore)
    func close()
}

final class AfterSalesStoreListIntent: AfterSalesStoreListIntentProtocol {

    static let defaultConfig = ServiceAfterSalesConfig(radiusMeters: ServiceAfterSalesConfig.defaultRadiusMeters)

    private weak var modelAction: AfterSalesStoreListModelActionProtocol?
    private weak var modelRouter: AfterSalesStoreListModelRouterProtocol?
    private weak var modelState: AfterSalesStoreListModelStateProtocol?

    private let service: ServiceAfterSalesServiceProtocol
    let config: ServiceAfterSalesConfig

    private var generation = 0
    private var isLoading = false
    private var hasStarted = false

    init(model: AfterSalesStoreListModelActionProtocol & AfterSalesStoreListModelRouterProtocol & AfterSalesStoreListModelStateProtocol,
         service: ServiceAfterSalesServiceProtocol = AppDependencies.shared.afterSalesService,
         config: ServiceAfterSalesConfig = AfterSalesStoreListIntent.defaultConfig) {
        self.modelAction = model
        self.modelRouter = model
        self.modelState = model
        self.service = service
        self.config = config
    }

    func viewOnAppear() {
        guard !hasStarted else { return }
        hasStarted = true
        load(force: false)
    }

    func onRefresh() {
        load(force: true)
    }

    func onRetry() {
        load(force: true)
    }

    func onLoginCompleted() {
        load(force: true)
    }

    func onContextChanged() {
        generation += 1
        isLoading = false
        hasStarted = true
        modelAction?.setState(.loading)
        load(force: true)
    }

    func onTapStore(_ store: ServiceAfterSalesStore) {
        guard let code = store.dealershipCode?.trimmingCharacters(in: .whitespacesAndNewlines),
              !code.isEmpty else { return }
        modelRouter?.routeToStoreDetail(dealershipCode: code)
    }

    func close() {
        modelRouter?.closeScreen()
    }

    private func load(force: Bool) {
        if isLoading && !force { return }
        let context = service.currentContext
        generation += 1
        let requestGeneration = generation
        isLoading = true
        let hasContent = modelState?.state.isContent == true
        if !force || !hasContent {
            modelAction?.setState(.loading)
        }

        service.loadNearby(config: config) { [weak self] state in
            guard let self = self else { return }
            guard self.generation == requestGeneration else { return }
            guard self.service.currentContext == context else { return }
            self.isLoading = false
            self.modelAction?.setState(state)
        }
    }
}

private extension ServiceAfterSalesState {
    var isContent: Bool {
        if case .content = self { return true }
        return false
    }
}

// MARK: - 售后预约占位 Intent

protocol AfterSalesBookingIntentProtocol: MviIntentProtocol {
    func onRefresh()
    func onRetry()
    func onLoginCompleted()
    func onContextChanged()
    func close()
}

final class AfterSalesBookingIntent: AfterSalesBookingIntentProtocol {

    private weak var modelAction: AfterSalesBookingModelActionProtocol?
    private weak var modelRouter: AfterSalesBookingModelRouterProtocol?
    private weak var modelState: AfterSalesBookingModelStateProtocol?

    private let service: ServiceAfterSalesServiceProtocol
    private let dealershipCode: String

    private var generation = 0
    private var isLoading = false

    init(model: AfterSalesBookingModelActionProtocol & AfterSalesBookingModelRouterProtocol & AfterSalesBookingModelStateProtocol,
         dealershipCode: String,
         service: ServiceAfterSalesServiceProtocol = AppDependencies.shared.afterSalesService) {
        self.modelAction = model
        self.modelRouter = model
        self.modelState = model
        self.dealershipCode = dealershipCode.trimmingCharacters(in: .whitespacesAndNewlines)
        self.service = service
    }

    func viewOnAppear() {
        load()
    }

    func onRefresh() {
        load(force: true)
    }

    func onRetry() {
        load(force: true)
    }

    func onLoginCompleted() {
        load(force: true)
    }

    func onContextChanged() {
        generation += 1
        isLoading = false
        guard service.currentContext.isLoggedIn else {
            modelAction?.setState(.loginRequired)
            return
        }
        load(force: true)
    }

    func close() {
        modelRouter?.closeScreen()
    }

    private func load(force: Bool = false) {
        if !force && isLoading { return }
        guard !dealershipCode.isEmpty else {
            modelAction?.setState(.error(.invalidParameter))
            return
        }
        let context = service.currentContext
        guard context.isLoggedIn else {
            modelAction?.setState(.loginRequired)
            return
        }
        isLoading = true
        generation += 1
        let requestGeneration = generation
        modelAction?.setState(.loading)

        service.loadStore(dealershipCode: dealershipCode) { [weak self] result in
            guard let self = self else { return }
            guard self.generation == requestGeneration else { return }
            guard self.service.currentContext == context else { return }
            self.isLoading = false
            switch result {
            case let .success(store):
                if ServiceAfterSalesPresenter.isServiceUnavailable(store) {
                    self.modelAction?.setState(.notFound)
                } else {
                    self.modelAction?.setState(.content(store))
                }
            case let .failure(failure):
                switch failure {
                case .unauthorized:
                    self.modelAction?.setState(.loginRequired)
                case .notFound:
                    self.modelAction?.setState(.notFound)
                default:
                    self.modelAction?.setState(.error(failure))
                }
            }
        }
    }
}
