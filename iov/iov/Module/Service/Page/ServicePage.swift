//
//  ServicePage.swift
//  iov
//
//  Created by hwyz_leo on 2024/9/1.
//

import SwiftUI
import Combine
import Kingfisher

struct ServicePage: View {

    @StateObject var container: MviContainer<ServiceIntentProtocol, ServiceModelStateProtocol>
    @StateObject private var login = ServiceLoginCoordinator()

    private var intent: ServiceIntentProtocol { container.intent }
    private var state: ServiceModelStateProtocol { container.model }

    var body: some View {
        ZStack(alignment: .top) {
            switch state.contentState {
            case .loading:
                ProgressView()
                    .progressViewStyle(.circular)
                    .tint(AppTheme.colors.brand)
                    .scaleEffect(1.6)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)

            case .content:
                if let page = state.page {
                    Content(intent: intent,
                            state: state,
                            onTapItem: handleTapItem,
                            onEnergyLogin: { componentId in
                                _ = login.requireLogin {
                                    intent.onEnergyRefresh(componentId: componentId)
                                }
                            },
                            onEnergyBind: {
                                _ = login.requireLogin {
                                    intent.onEnergyBindVehicle()
                                }
                            },
                            onAfterSalesLogin: { componentId in
                                _ = login.requireLogin {
                                    intent.onAfterSalesLogin(componentId: componentId)
                                }
                            },
                            onAfterSalesRefresh: { componentId in
                                intent.onAfterSalesRefresh(componentId: componentId)
                            },
                            onAfterSalesImageTap: { componentId in
                                intent.onAfterSalesImageTap(componentId: componentId)
                            },
                            onAfterSalesStoreTap: { componentId in
                                intent.onAfterSalesStoreTap(componentId: componentId)
                            },
                            onAfterSalesBookingTap: { componentId in
                                intent.onAfterSalesBookingTap(componentId: componentId)
                            },
                            onAfterSalesMoreTap: { componentId in
                                intent.onAfterSalesMoreTap(componentId: componentId)
                            })
                } else {
                    ServiceEmptyStateView(onRetry: { intent.onRetry() })
                }

            case .empty:
                ServiceEmptyStateView(onRetry: { intent.onRetry() })

            case let .error(failure):
                ServiceErrorStateView(failure: failure, onRetry: { intent.onRetry() })
            }

            if case .content = state.contentState, let failure = state.presentationError {
                ServiceInlineErrorBanner(failure: failure,
                                         onRetry: { intent.onRetry() },
                                         onDismiss: { intent.onDismissPresentationError() })
                    .padding(.horizontal, AppTheme.layout.margin)
                    .padding(.top, 8)
            }

            if let toastKey = state.toastMessageKey {
                ServiceToastView(message: ServiceL10n.text(for: toastKey,
                                                           fallbackKey: "service_coming_soon"))
                    .padding(.top, 12)
                    .task(id: toastKey) {
                        try? await Task.sleep(nanoseconds: 2_000_000_000)
                        guard !Task.isCancelled else { return }
                        intent.onDismissToast()
                    }
            }
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(AppTheme.colors.background)
        .onAppear {
            intent.viewOnAppear()
        }
        .onReceive(AppGlobalState.shared.$isLogin.dropFirst()) { _ in
            // 登录态 / 账号切换：丢弃迟到响应并按新上下文重新加载
            intent.onContextChanged()
        }
        .onReceive(VehicleManager.shared.$revision.dropFirst()) { _ in
            // 车辆关系 / 授权上下文变更：清空能源与售后展示并重新判定
            intent.onEnergyContextChanged()
            intent.onAfterSalesContextChanged()
        }
        .fullScreenCover(isPresented: $login.showLogin, onDismiss: {
            login.handleLoginDismissed()
        }) {
            LoginPage.buildMobileLogin()
        }
    }

    /// 入口点击：`loginRequired=true` 且未登录时先登录，成功后自动续跑一次目标动作
    private func handleTapItem(_ item: ServiceItemViewState) {
        if item.loginRequired {
            login.requireLogin {
                intent.onTapItem(item)
            }
        } else {
            intent.onTapItem(item)
        }
    }
}

// MARK: - 内容

extension ServicePage {

    struct Content: View {
        let intent: ServiceIntentProtocol
        var state: ServiceModelStateProtocol
        var onTapItem: ((ServiceItemViewState) -> Void)? = nil
        var onEnergyLogin: ((String) -> Void)? = nil
        var onEnergyBind: (() -> Void)? = nil
        var onAfterSalesLogin: ((String) -> Void)? = nil
        var onAfterSalesRefresh: ((String) -> Void)? = nil
        var onAfterSalesImageTap: ((String) -> Void)? = nil
        var onAfterSalesStoreTap: ((String) -> Void)? = nil
        var onAfterSalesBookingTap: ((String) -> Void)? = nil
        var onAfterSalesMoreTap: ((String) -> Void)? = nil

        var body: some View {
            ScrollView {
                LazyVStack(spacing: AppTheme.layout.spacing) {
                    if let page = state.page {
                        ForEach(page.components.filter { $0.hasRenderableContent }) { component in
                            ServiceComponentView(
                                component: component,
                                energyState: state.energyState(for: component.id),
                                afterSalesState: state.afterSalesState(for: component.id),
                                onTapItem: { item in
                                    if let onTapItem = onTapItem {
                                        onTapItem(item)
                                    } else {
                                        intent.onTapItem(item)
                                    }
                                },
                                onEnergyRefresh: { intent.onEnergyRefresh(componentId: component.id) },
                                onEnergyMapTap: { intent.onEnergyMapTap(componentId: component.id) },
                                onEnergyStationTap: { intent.onEnergyStationTap(componentId: component.id) },
                                onEnergyMoreTap: { intent.onEnergyMoreTap(componentId: component.id) },
                                onEnergyLogin: {
                                    if let onEnergyLogin = onEnergyLogin {
                                        onEnergyLogin(component.id)
                                    } else {
                                        intent.onEnergyRefresh(componentId: component.id)
                                    }
                                },
                                onEnergyBind: {
                                    if let onEnergyBind = onEnergyBind {
                                        onEnergyBind()
                                    } else {
                                        intent.onEnergyBindVehicle()
                                    }
                                },
                                onAfterSalesRefresh: {
                                    if let onAfterSalesRefresh = onAfterSalesRefresh {
                                        onAfterSalesRefresh(component.id)
                                    } else {
                                        intent.onAfterSalesRefresh(componentId: component.id)
                                    }
                                },
                                onAfterSalesLogin: {
                                    if let onAfterSalesLogin = onAfterSalesLogin {
                                        onAfterSalesLogin(component.id)
                                    } else {
                                        intent.onAfterSalesLogin(componentId: component.id)
                                    }
                                },
                                onAfterSalesImageTap: {
                                    if let onAfterSalesImageTap = onAfterSalesImageTap {
                                        onAfterSalesImageTap(component.id)
                                    } else {
                                        intent.onAfterSalesImageTap(componentId: component.id)
                                    }
                                },
                                onAfterSalesStoreTap: {
                                    if let onAfterSalesStoreTap = onAfterSalesStoreTap {
                                        onAfterSalesStoreTap(component.id)
                                    } else {
                                        intent.onAfterSalesStoreTap(componentId: component.id)
                                    }
                                },
                                onAfterSalesBookingTap: {
                                    if let onAfterSalesBookingTap = onAfterSalesBookingTap {
                                        onAfterSalesBookingTap(component.id)
                                    } else {
                                        intent.onAfterSalesBookingTap(componentId: component.id)
                                    }
                                },
                                onAfterSalesMoreTap: {
                                    if let onAfterSalesMoreTap = onAfterSalesMoreTap {
                                        onAfterSalesMoreTap(component.id)
                                    } else {
                                        intent.onAfterSalesMoreTap(componentId: component.id)
                                    }
                                }
                            )
                        }
                    }
                    Spacer().frame(height: 100)
                }
                .padding(.horizontal, AppTheme.layout.margin)
                .padding(.top, 20)
            }
            .scrollIndicators(.hidden)
            .refreshable {
                intent.onRefresh()
            }
            .background(AppTheme.colors.background)
        }
    }
}

// MARK: - 组件渲染

private struct ServiceComponentView: View {
    let component: ServiceComponentViewState
    let energyState: ServiceEnergyState?
    let afterSalesState: ServiceAfterSalesState?
    let onTapItem: (ServiceItemViewState) -> Void
    let onEnergyRefresh: () -> Void
    let onEnergyMapTap: () -> Void
    let onEnergyStationTap: () -> Void
    let onEnergyMoreTap: () -> Void
    let onEnergyLogin: () -> Void
    let onEnergyBind: () -> Void
    let onAfterSalesRefresh: () -> Void
    let onAfterSalesLogin: () -> Void
    let onAfterSalesImageTap: () -> Void
    let onAfterSalesStoreTap: () -> Void
    let onAfterSalesBookingTap: () -> Void
    let onAfterSalesMoreTap: () -> Void

    var body: some View {
        switch component.content {
        case let .grid(columns, items):
            ServiceGridComponent(titleKey: component.titleKey,
                                 columns: columns,
                                 items: items,
                                 onTapItem: onTapItem)
        case let .banner(intervalSeconds, items):
            ServiceBannerComponent(titleKey: component.titleKey,
                                   intervalSeconds: intervalSeconds,
                                   items: items,
                                   onTapItem: onTapItem)
        case let .notice(bodyKey):
            ServiceNoticeComponent(titleKey: component.titleKey, bodyKey: bodyKey)
        case let .energy(config):
            ServiceEnergyComponentView(titleKey: component.titleKey,
                                       config: config,
                                       state: energyState,
                                       onRefresh: onEnergyRefresh,
                                       onMapTap: onEnergyMapTap,
                                       onStationTap: onEnergyStationTap,
                                       onMoreTap: onEnergyMoreTap,
                                       onLogin: onEnergyLogin,
                                       onBindVehicle: onEnergyBind)
        case let .afterSales(config):
            ServiceAfterSalesComponentView(config: config,
                                           state: afterSalesState,
                                           onRefresh: onAfterSalesRefresh,
                                           onLogin: onAfterSalesLogin,
                                           onImageTap: onAfterSalesImageTap,
                                           onStoreTap: onAfterSalesStoreTap,
                                           onBookingTap: onAfterSalesBookingTap,
                                           onMoreTap: onAfterSalesMoreTap)
        }
    }
}

private struct ServiceGridComponent: View {
    let titleKey: String?
    let columns: Int
    let items: [ServiceItemViewState]
    let onTapItem: (ServiceItemViewState) -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            if let title = ServiceL10n.optionalText(for: titleKey) {
                Text(title)
                    .font(AppTheme.fonts.title1)
                    .foregroundColor(AppTheme.colors.textPrimary)
            }

            LazyVGrid(columns: Array(repeating: GridItem(.flexible(), spacing: 12), count: columns),
                      spacing: 20) {
                ForEach(items) { item in
                    ServiceGridItem(item: item) {
                        onTapItem(item)
                    }
                }
            }
            .padding(.top, 4)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .appCardStyle()
    }
}

private struct ServiceGridItem: View {
    let item: ServiceItemViewState
    let action: () -> Void

    var body: some View {
        Button(action: action) {
            VStack(spacing: 10) {
                ZStack {
                    Circle()
                        .fill(AppTheme.colors.fillSubtle)
                        .frame(width: 48, height: 48)
                    ServiceIconView(icon: item.icon)
                }

                Text(verbatim: ServiceL10n.text(for: item.titleKey, fallbackKey: "service_coming_soon"))
                    .font(AppTheme.fonts.subtext)
                    .foregroundColor(AppTheme.colors.textSecondary)
                    .multilineTextAlignment(.center)
                    .lineLimit(2)

                if let subtitle = ServiceL10n.optionalText(for: item.subtitleKey) {
                    Text(verbatim: subtitle)
                        .font(.system(size: 10))
                        .foregroundColor(AppTheme.colors.textTertiary)
                        .lineLimit(1)
                }

                if let badge = item.badge,
                   let badgeText = ServiceL10n.optionalText(for: badge) {
                    Text(verbatim: badgeText)
                        .font(.system(size: 10, weight: .semibold))
                        .foregroundColor(AppTheme.colors.brand)
                        .padding(.horizontal, 6)
                        .padding(.vertical, 2)
                        .background(AppTheme.colors.brand.opacity(0.12))
                        .clipShape(RoundedRectangle(cornerRadius: AppTheme.layout.radiusBadge,
                                                    style: .continuous))
                }
            }
            .frame(maxWidth: .infinity, minHeight: 84)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        .accessibilityLabel(Text(verbatim: ServiceL10n.text(for: item.titleKey, fallbackKey: "service_coming_soon")))
    }
}

private struct ServiceBannerComponent: View {
    let titleKey: String?
    let intervalSeconds: Int
    let items: [ServiceItemViewState]
    let onTapItem: (ServiceItemViewState) -> Void

    @State private var currentIndex = 0

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            if let title = ServiceL10n.optionalText(for: titleKey) {
                Text(title)
                    .font(AppTheme.fonts.title1)
                    .foregroundColor(AppTheme.colors.textPrimary)
            }

            TabView(selection: $currentIndex) {
                ForEach(Array(items.enumerated()), id: \.element.id) { index, item in
                    Button(action: { onTapItem(item) }) {
                        ZStack(alignment: .bottomLeading) {
                            if let url = item.imageURL {
                                KFImage(url)
                                    .resizable()
                                    .aspectRatio(contentMode: .fill)
                                    .frame(maxWidth: .infinity)
                                    .frame(height: 160)
                                    .clipped()
                            }
                            LinearGradient(colors: [.clear, AppTheme.colors.mask],
                                           startPoint: .top,
                                           endPoint: .bottom)
                            if let caption = ServiceL10n.optionalText(for: item.titleKey) {
                                Text(verbatim: caption)
                                    .font(AppTheme.fonts.body.weight(.semibold))
                                    .foregroundColor(AppTheme.colors.textPrimary)
                                    .lineLimit(2)
                                    .padding(12)
                            }
                        }
                        .frame(maxWidth: .infinity)
                        .frame(height: 160)
                        .background(AppTheme.colors.fillSubtle)
                        .clipShape(RoundedRectangle(cornerRadius: AppTheme.layout.radiusMedia,
                                                    style: .continuous))
                        .contentShape(Rectangle())
                    }
                    .buttonStyle(.plain)
                    .tag(index)
                }
            }
            .tabViewStyle(.page(indexDisplayMode: items.count > 1 ? .automatic : .never))
            .frame(height: 160)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .appCardStyle()
        .onChange(of: items.count) { count in
            if currentIndex >= count { currentIndex = 0 }
        }
        .task(id: "\(items.count)-\(intervalSeconds)") {
            guard items.count > 1 else { return }
            while !Task.isCancelled {
                let nanos = UInt64(max(intervalSeconds, 1)) * 1_000_000_000
                try? await Task.sleep(nanoseconds: nanos)
                guard !Task.isCancelled, !items.isEmpty else { return }
                await MainActor.run {
                    currentIndex = (currentIndex + 1) % items.count
                }
            }
        }
    }
}

private struct ServiceNoticeComponent: View {
    let titleKey: String?
    let bodyKey: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            if let title = ServiceL10n.optionalText(for: titleKey) {
                Text(verbatim: title)
                    .font(AppTheme.fonts.title1)
                    .foregroundColor(AppTheme.colors.textPrimary)
            }
            if let body = ServiceL10n.optionalText(for: bodyKey) {
                Text(verbatim: body)
                    .font(AppTheme.fonts.body)
                    .foregroundColor(AppTheme.colors.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .appCardStyle()
    }
}

private struct ServiceIconView: View {
    let icon: ServiceIconViewState

    var body: some View {
        switch icon {
        case let .resourceKey(key):
            if let symbol = ServiceIconCatalog.symbolName(for: key) {
                AppIcon(systemName: symbol,
                        size: AppTheme.layout.iconSize,
                        tint: AppTheme.colors.textPrimary)
            }
        case let .imageURL(url):
            KFImage(url)
                .resizable()
                .scaledToFit()
                .frame(width: AppTheme.layout.iconSize, height: AppTheme.layout.iconSize)
        case .none:
            EmptyView()
        }
    }
}

// MARK: - 状态视图

private struct ServiceErrorStateView: View {
    let failure: ServiceFailure
    let onRetry: () -> Void

    var body: some View {
        VStack(spacing: AppTheme.layout.spacing) {
            ZStack {
                Circle()
                    .fill(AppTheme.colors.surface2)
                Circle()
                    .strokeBorder(AppTheme.colors.border, lineWidth: AppTheme.layout.borderWidth)
                AppIcon(systemName: "exclamationmark.triangle.fill",
                        size: 28,
                        tint: AppTheme.colors.warning)
            }
            .frame(width: 72, height: 72)

            Text(verbatim: ServiceL10n.text(for: failure.messageKey, fallbackKey: "service_error_unknown"))
                .font(AppTheme.fonts.body)
                .foregroundColor(AppTheme.colors.textSecondary)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, AppTheme.layout.margin)

            Button(action: onRetry) {
                Text(verbatim: ServiceL10n.text(for: "service_retry", fallbackKey: "service_retry"))
            }
            .buttonStyle(AppSecondaryButtonStyle())
            .frame(maxWidth: 240)
        }
        .padding(AppTheme.layout.margin)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(AppTheme.colors.background)
    }
}

private struct ServiceEmptyStateView: View {
    let onRetry: () -> Void

    var body: some View {
        VStack(spacing: AppTheme.layout.spacing) {
            ZStack {
                Circle()
                    .fill(AppTheme.colors.surface2)
                Circle()
                    .strokeBorder(AppTheme.colors.border, lineWidth: AppTheme.layout.borderWidth)
                AppIcon(systemName: "square.grid.2x2",
                        size: 28,
                        tint: AppTheme.colors.textTertiary)
            }
            .frame(width: 72, height: 72)

            Text(verbatim: ServiceL10n.text(for: "service_empty", fallbackKey: "service_error_unknown"))
                .font(AppTheme.fonts.body)
                .foregroundColor(AppTheme.colors.textSecondary)
                .multilineTextAlignment(.center)

            Button(action: onRetry) {
                Text(verbatim: ServiceL10n.text(for: "service_retry", fallbackKey: "service_retry"))
            }
            .buttonStyle(AppSecondaryButtonStyle())
            .frame(maxWidth: 240)
        }
        .padding(AppTheme.layout.margin)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .background(AppTheme.colors.background)
    }
}

private struct ServiceInlineErrorBanner: View {
    let failure: ServiceFailure
    let onRetry: () -> Void
    let onDismiss: () -> Void

    var body: some View {
        HStack(alignment: .center, spacing: 10) {
            AppIcon(systemName: "exclamationmark.triangle.fill",
                    size: 18,
                    tint: AppTheme.colors.warning)

            Text(verbatim: ServiceL10n.text(for: failure.messageKey, fallbackKey: "service_error_unknown"))
                .font(AppTheme.fonts.subtext)
                .foregroundColor(AppTheme.colors.textPrimary)
                .fixedSize(horizontal: false, vertical: true)

            Spacer(minLength: 0)

            if failure.isRetryable {
                Button(action: onRetry) {
                    Text(verbatim: ServiceL10n.text(for: "service_retry", fallbackKey: "service_retry"))
                        .font(AppTheme.fonts.subtext.weight(.semibold))
                        .foregroundColor(AppTheme.colors.brand)
                }
                .buttonStyle(.plain)
            }

            Button(action: onDismiss) {
                AppIcon(systemName: "xmark",
                        size: 12,
                        tint: AppTheme.colors.textTertiary)
                    .frame(width: 28, height: 28)
                    .contentShape(Rectangle())
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 12)
        .background(AppTheme.colors.surface2)
        .clipShape(RoundedRectangle(cornerRadius: AppTheme.layout.radiusCard, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: AppTheme.layout.radiusCard, style: .continuous)
                .strokeBorder(AppTheme.colors.border, lineWidth: AppTheme.layout.borderWidth)
        )
        .shadow(color: AppTheme.colors.overlay, radius: 12, x: 0, y: 4)
    }
}

private struct ServiceToastView: View {
    let message: String

    var body: some View {
        HStack(spacing: 8) {
            AppIcon(systemName: "info.circle.fill",
                    size: 16,
                    tint: AppTheme.colors.brand)
            Text(verbatim: message)
                .font(AppTheme.fonts.body)
                .foregroundColor(AppTheme.colors.textPrimary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
        .background(AppTheme.colors.surface3)
        .clipShape(RoundedRectangle(cornerRadius: AppTheme.layout.radiusCard, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: AppTheme.layout.radiusCard, style: .continuous)
                .strokeBorder(AppTheme.colors.border, lineWidth: AppTheme.layout.borderWidth)
        )
        .shadow(color: AppTheme.colors.shadow, radius: 12, y: 6)
        .accessibilityAddTraits(.isStaticText)
    }
}

// MARK: - H5 页面（仅经 ServiceTargetResolver 白名单校验后进入）

struct ServiceWebPage: View {
    let url: URL

    var body: some View {
        VStack(spacing: 0) {
            TopBackTitleBar(titleLocal: L10n.service)
            WebView(url: url)
        }
        .background(AppTheme.colors.background)
        .navigationBarHidden(true)
    }
}

struct ServiceView_Previews: PreviewProvider {
    static var previews: some View {
        let container = ServicePage.buildContainer()
        ServicePage.Content(intent: container.intent, state: container.model)
            .environmentObject(AppGlobalState.shared)
    }
}
