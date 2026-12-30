//
//  AfterSalesPageModels.swift
//  iov
//
//  Created by CR IOS-APP-DSN-CR-048 on 2026/12/30.
//

import SwiftUI

// MARK: - Store Detail / Booking Models

protocol AfterSalesStoreModelStateProtocol: AnyObject {
    var state: AfterSalesStorePageState { get }
}

protocol AfterSalesStoreModelActionProtocol: MviModelActionProtocol {
    func setState(_ state: AfterSalesStorePageState)
}

protocol AfterSalesStoreModelRouterProtocol: MviModelRouterProtocol {}

final class AfterSalesStoreModel: ObservableObject,
                                  AfterSalesStoreModelStateProtocol,
                                  AfterSalesStoreModelActionProtocol,
                                  AfterSalesStoreModelRouterProtocol {
    @Published private(set) var state: AfterSalesStorePageState = .loading

    func displayLoading() {
        state = .loading
    }

    func displayError(text: String) {
        state = .error(.unknown)
    }

    func setState(_ state: AfterSalesStorePageState) {
        self.state = state
    }

    func closeScreen() {
        AppRouter.shared.pop()
    }
}

protocol AfterSalesBookingModelStateProtocol: AnyObject {
    var state: AfterSalesStorePageState { get }
}

protocol AfterSalesBookingModelActionProtocol: MviModelActionProtocol {
    func setState(_ state: AfterSalesStorePageState)
}

protocol AfterSalesBookingModelRouterProtocol: MviModelRouterProtocol {}

final class AfterSalesBookingModel: ObservableObject,
                                    AfterSalesBookingModelStateProtocol,
                                    AfterSalesBookingModelActionProtocol,
                                    AfterSalesBookingModelRouterProtocol {
    @Published private(set) var state: AfterSalesStorePageState = .loading

    func displayLoading() {
        state = .loading
    }

    func displayError(text: String) {
        state = .error(.unknown)
    }

    func setState(_ state: AfterSalesStorePageState) {
        self.state = state
    }

    func closeScreen() {
        AppRouter.shared.pop()
    }
}

// MARK: - Store List Model

protocol AfterSalesStoreListModelStateProtocol: AnyObject {
    var state: AfterSalesStoreListPageState { get }
}

protocol AfterSalesStoreListModelActionProtocol: MviModelActionProtocol {
    func setState(_ state: AfterSalesStoreListPageState)
}

protocol AfterSalesStoreListModelRouterProtocol: MviModelRouterProtocol {
    func routeToStoreDetail(dealershipCode: String)
}

final class AfterSalesStoreListModel: ObservableObject,
                                      AfterSalesStoreListModelStateProtocol,
                                      AfterSalesStoreListModelActionProtocol,
                                      AfterSalesStoreListModelRouterProtocol {
    @Published private(set) var state: AfterSalesStoreListPageState = .loading

    func displayLoading() {
        state = .loading
    }

    func displayError(text: String) {
        state = .error(.unknown)
    }

    func setState(_ state: AfterSalesStoreListPageState) {
        self.state = state
    }

    func closeScreen() {
        AppRouter.shared.pop()
    }

    func routeToStoreDetail(dealershipCode: String) {
        let code = dealershipCode.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !code.isEmpty else { return }
        AppRouter.shared.push(.service(.afterSalesStore(dealershipCode: code)))
    }
}
