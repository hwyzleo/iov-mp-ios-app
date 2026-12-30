//
//  ServiceAfterSalesStoreListPage.swift
//  iov
//
//  Created by CR IOS-APP-DSN-CR-048 on 2026/12/30.
//
//  附近售后门店列表页（routeCode: service.aftersales.storeList，dealershipCode 可选高亮）。
//

import SwiftUI

struct ServiceAfterSalesStoreListPage: View {
    @StateObject var container: MviContainer<AfterSalesStoreListIntentProtocol, AfterSalesStoreListModelStateProtocol>
    @StateObject private var login = ServiceLoginCoordinator()
    let highlightDealershipCode: String?

    private var intent: AfterSalesStoreListIntentProtocol { container.intent }
    private var state: AfterSalesStoreListModelStateProtocol { container.model }

    var body: some View {
        VStack(spacing: 0) {
            TopBackTitleBar(titleLocal: LocalizedStringKey("service_after_sales_store_list_title"),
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
        case let .content(content):
            storeList(content)
        case .empty:
            AfterSalesStatusMessageView(messageKey: "service_after_sales_empty",
                                        actionTitleKey: "service_after_sales_retry",
                                        action: { intent.onRefresh() })
        case .loginRequired:
            AfterSalesStatusMessageView(messageKey: "service_after_sales_login_required",
                                        actionTitleKey: "login_register",
                                        action: {
                _ = login.requireLogin {
                    intent.onLoginCompleted()
                }
            })
        case .unbound:
            AfterSalesStatusMessageView(messageKey: "service_after_sales_unbound",
                                        actionTitleKey: nil,
                                        action: {})
        case .locationUnauthorized:
            AfterSalesStatusMessageView(messageKey: "service_after_sales_location_unauthorized",
                                        actionTitleKey: "service_after_sales_retry",
                                        action: { intent.onRefresh() })
        case .locationUnavailable:
            AfterSalesStatusMessageView(messageKey: "service_after_sales_location_unavailable",
                                        actionTitleKey: "service_after_sales_retry",
                                        action: { intent.onRefresh() })
        case let .error(failure):
            AfterSalesStatusMessageView(messageKey: failure.messageKey,
                                        actionTitleKey: failure.isRetryable ? "service_after_sales_retry" : nil,
                                        action: { intent.onRefresh() })
        }
    }

    private func storeList(_ content: ServiceAfterSalesContentState) -> some View {
        ScrollView {
            LazyVStack(spacing: AppTheme.layout.spacing) {
                if content.location.isStale {
                    ServiceAfterSalesLastKnownRow(location: content.location,
                                                  onRefresh: { intent.onRefresh() })
                        .padding(.horizontal, AppTheme.layout.margin)
                        .padding(.top, 8)
                } else {
                    HStack {
                        Spacer(minLength: 0)
                        Button(action: { intent.onRefresh() }) {
                            Text(verbatim: ServiceL10n.text(for: "service_after_sales_retry",
                                                            fallbackKey: "service_after_sales_retry"))
                                .font(AppTheme.fonts.subtext.weight(.semibold))
                                .foregroundColor(AppTheme.colors.brand)
                        }
                        .buttonStyle(.plain)
                    }
                    .padding(.horizontal, AppTheme.layout.margin)
                    .padding(.top, 8)
                }

                ForEach(content.stores) { store in
                    Button(action: { intent.onTapStore(store) }) {
                        AfterSalesStoreRow(
                            store: store,
                            highlighted: ServiceAfterSalesPresenter.isStoreHighlighted(
                                store,
                                highlightDealershipCode: highlightDealershipCode
                            )
                        )
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .padding(.horizontal, AppTheme.layout.margin)
                }
            }
            .padding(.bottom, 24)
        }
        .refreshable { intent.onRefresh() }
    }
}

extension ServiceAfterSalesStoreListPage {
    static func buildContainer(highlightDealershipCode: String? = nil,
                               service: ServiceAfterSalesServiceProtocol = AppDependencies.shared.afterSalesService)
        -> MviContainer<AfterSalesStoreListIntentProtocol, AfterSalesStoreListModelStateProtocol> {
        let model = AfterSalesStoreListModel()
        let intent = AfterSalesStoreListIntent(model: model, service: service)
        return MviContainer(intent: intent as AfterSalesStoreListIntentProtocol,
                            model: model as AfterSalesStoreListModelStateProtocol,
                            modelChangePublisher: model.objectWillChange)
    }

    static func normalizedHighlight(_ code: String?) -> String? {
        guard let trimmed = code?.trimmingCharacters(in: .whitespacesAndNewlines), !trimmed.isEmpty else {
            return nil
        }
        return trimmed
    }

    static func build(highlightDealershipCode: String? = nil,
                      service: ServiceAfterSalesServiceProtocol = AppDependencies.shared.afterSalesService) -> some View {
        ServiceAfterSalesStoreListPage(
            container: buildContainer(highlightDealershipCode: highlightDealershipCode, service: service),
            highlightDealershipCode: normalizedHighlight(highlightDealershipCode)
        )
    }
}
