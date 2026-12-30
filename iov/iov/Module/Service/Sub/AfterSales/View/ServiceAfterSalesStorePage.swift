//
//  ServiceAfterSalesStorePage.swift
//  iov
//
//  Created by CR IOS-APP-DSN-CR-048 on 2026/12/30.
//
//  售后门店详情页（routeCode: service.aftersales.store，dealershipCode 必填）。
//

import SwiftUI

struct ServiceAfterSalesStorePage: View {
    @StateObject var container: MviContainer<AfterSalesStoreIntentProtocol, AfterSalesStoreModelStateProtocol>
    @StateObject private var login = ServiceLoginCoordinator()

    private var intent: AfterSalesStoreIntentProtocol { container.intent }
    private var state: AfterSalesStoreModelStateProtocol { container.model }

    var body: some View {
        VStack(spacing: 0) {
            TopBackTitleBar(titleLocal: LocalizedStringKey("service_after_sales_store_title"),
                            action: { intent.close() })
            content
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
        .background(AppTheme.colors.background)
        .navigationBarHidden(true)
        .onAppear { intent.viewOnAppear() }
        .fullScreenCover(isPresented: $login.showLogin, onDismiss: {
            login.handleLoginDismissed()
        }) {
            LoginPage.buildMobileLogin()
        }
    }

    @ViewBuilder
    private var content: some View {
        switch state.state {
        case .loading:
            Spacer()
            ProgressView()
                .progressViewStyle(.circular)
                .tint(AppTheme.colors.brand)
                .scaleEffect(1.6)
            Spacer()
        case let .content(store):
            AfterSalesStoreDetailContent(store: store)
        case .notFound:
            AfterSalesStatusMessageView(messageKey: "service_after_sales_not_found",
                                        actionTitleKey: "service_after_sales_retry",
                                        action: { intent.onRetry() })
        case .loginRequired:
            AfterSalesStatusMessageView(messageKey: "service_after_sales_login_required",
                                        actionTitleKey: "login_register",
                                        action: {
                _ = login.requireLogin {
                    intent.onLoginCompleted()
                }
            })
        case let .error(failure):
            AfterSalesStatusMessageView(messageKey: failure.messageKey,
                                        actionTitleKey: failure.isRetryable ? "service_after_sales_retry" : nil,
                                        action: { intent.onRetry() })
        }
    }
}

extension ServiceAfterSalesStorePage {
    static func buildContainer(dealershipCode: String,
                               service: ServiceAfterSalesServiceProtocol = AppDependencies.shared.afterSalesService)
        -> MviContainer<AfterSalesStoreIntentProtocol, AfterSalesStoreModelStateProtocol> {
        let model = AfterSalesStoreModel()
        let intent = AfterSalesStoreIntent(model: model,
                                           dealershipCode: dealershipCode,
                                           service: service)
        return MviContainer(intent: intent as AfterSalesStoreIntentProtocol,
                            model: model as AfterSalesStoreModelStateProtocol,
                            modelChangePublisher: model.objectWillChange)
    }

    static func build(dealershipCode: String,
                      service: ServiceAfterSalesServiceProtocol = AppDependencies.shared.afterSalesService) -> some View {
        ServiceAfterSalesStorePage(container: buildContainer(dealershipCode: dealershipCode,
                                                             service: service))
    }
}
