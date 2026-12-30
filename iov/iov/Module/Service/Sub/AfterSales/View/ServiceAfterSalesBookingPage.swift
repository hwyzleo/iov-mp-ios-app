//
//  ServiceAfterSalesBookingPage.swift
//  iov
//
//  Created by CR IOS-APP-DSN-CR-048 on 2026/12/30.
//
//  售后预约占位页（routeCode: service.aftersales.booking，dealershipCode 必填）：
//  仅展示门店名称 / 地址与「预约功能建设中」占位，不提供提交按钮、不调用预约接口、不伪造成功。
//

import SwiftUI

struct ServiceAfterSalesBookingPage: View {
    @StateObject var container: MviContainer<AfterSalesBookingIntentProtocol, AfterSalesBookingModelStateProtocol>
    @StateObject private var login = ServiceLoginCoordinator()

    private var intent: AfterSalesBookingIntentProtocol { container.intent }
    private var state: AfterSalesBookingModelStateProtocol { container.model }

    var body: some View {
        VStack(spacing: 0) {
            TopBackTitleBar(titleLocal: LocalizedStringKey("service_after_sales_booking_title"),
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
            ScrollView {
                VStack(alignment: .leading, spacing: 14) {
                    AfterSalesBookingStoreCard(store: store)
                    Text(verbatim: ServiceL10n.text(for: "service_after_sales_booking_placeholder",
                                                    fallbackKey: "service_after_sales_booking_placeholder"))
                        .font(AppTheme.fonts.body)
                        .foregroundColor(AppTheme.colors.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                        .padding(AppTheme.layout.cardPadding)
                        .frame(maxWidth: .infinity, alignment: .leading)
                        .appCardStyle()
                }
                .padding(.horizontal, AppTheme.layout.margin)
                .padding(.top, 12)
                .padding(.bottom, 24)
            }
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

extension ServiceAfterSalesBookingPage {
    static func buildContainer(dealershipCode: String,
                               service: ServiceAfterSalesServiceProtocol = AppDependencies.shared.afterSalesService)
        -> MviContainer<AfterSalesBookingIntentProtocol, AfterSalesBookingModelStateProtocol> {
        let model = AfterSalesBookingModel()
        let intent = AfterSalesBookingIntent(model: model,
                                             dealershipCode: dealershipCode,
                                             service: service)
        return MviContainer(intent: intent as AfterSalesBookingIntentProtocol,
                            model: model as AfterSalesBookingModelStateProtocol,
                            modelChangePublisher: model.objectWillChange)
    }

    static func build(dealershipCode: String,
                      service: ServiceAfterSalesServiceProtocol = AppDependencies.shared.afterSalesService) -> some View {
        ServiceAfterSalesBookingPage(container: buildContainer(dealershipCode: dealershipCode,
                                                               service: service))
    }
}
