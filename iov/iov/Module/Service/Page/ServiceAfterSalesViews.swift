//
//  ServiceAfterSalesViews.swift
//  iov
//
//  Created by CR IOS-APP-DSN-CR-048 on 2026/12/30.
//
//  服务页售后服务组件视图：
//  - 运营图片（Kingfisher，缺失 / 失败显示占位，不伪造图片）+ imageTarget 点击区域
//  - 最近门店卡片（两行紧凑排版：名称+状态 / 地址+距离 + 预约按钮）+ storeTarget / bookingTarget 独立点击区域
//  - 更多附近售后门店入口（moreTarget）
//  - 加载 / 空态 / 错误重试 / 位置提示；无 titleKey 标题行；无假数据
//

import SwiftUI
import Kingfisher

struct ServiceAfterSalesComponentView: View {
    let config: ServiceAfterSalesConfig
    let state: ServiceAfterSalesState?
    let onRefresh: () -> Void
    let onLogin: () -> Void
    let onImageTap: () -> Void
    let onStoreTap: () -> Void
    let onBookingTap: () -> Void
    let onMoreTap: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            imageArea
            content
            moreEntry
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .appCardStyle()
    }

    // MARK: - 图片区（独立点击）

    @ViewBuilder
    private var imageArea: some View {
        if config.imageTarget != nil {
            Button(action: onImageTap) {
                imageContent
            }
            .buttonStyle(.plain)
            .accessibilityAddTraits(.isButton)
        } else {
            imageContent
        }
    }

    private var imageContent: some View {
        ZStack {
            RoundedRectangle(cornerRadius: AppTheme.layout.radiusMedia, style: .continuous)
                .fill(AppTheme.colors.fillSubtle)
            if let url = config.imageURL {
                KFImage(url)
                    .placeholder {
                        ProgressView()
                            .progressViewStyle(.circular)
                            .tint(AppTheme.colors.brand)
                    }
                    .fade(duration: 0.2)
                    .resizable()
                    .aspectRatio(contentMode: .fill)
                    .frame(maxWidth: .infinity)
                    .frame(height: 150)
                    .clipped()
            } else {
                AppIcon(systemName: "photo",
                        size: 28,
                        tint: AppTheme.colors.textTertiary)
            }
        }
        .frame(maxWidth: .infinity)
        .frame(height: 150)
        .clipShape(RoundedRectangle(cornerRadius: AppTheme.layout.radiusMedia, style: .continuous))
        .contentShape(Rectangle())
    }

    // MARK: - 状态内容

    @ViewBuilder
    private var content: some View {
        switch state ?? .loading {
        case .loading:
            HStack(spacing: 10) {
                ProgressView()
                    .progressViewStyle(.circular)
                    .tint(AppTheme.colors.brand)
            }
            .frame(maxWidth: .infinity, alignment: .leading)

        case let .content(content):
            if let store = content.nearestStore {
                if content.location.isStale {
                    ServiceAfterSalesLastKnownRow(location: content.location, onRefresh: onRefresh)
                } else {
                    HStack {
                        Spacer(minLength: 0)
                        Button(action: onRefresh) {
                            Text(verbatim: ServiceL10n.text(for: "service_after_sales_retry",
                                                            fallbackKey: "service_after_sales_retry"))
                                .font(AppTheme.fonts.subtext.weight(.semibold))
                                .foregroundColor(AppTheme.colors.brand)
                        }
                        .buttonStyle(.plain)
                    }
                }
                ServiceAfterSalesStoreCard(store: store,
                                           config: config,
                                           onStoreTap: onStoreTap,
                                           onBookingTap: onBookingTap)
            } else {
                messageBlock(messageKey: "service_after_sales_empty",
                             actionTitleKey: "service_after_sales_retry",
                             action: onRefresh)
            }

        case .empty:
            messageBlock(messageKey: "service_after_sales_empty",
                         actionTitleKey: "service_after_sales_retry",
                         action: onRefresh)

        case let .error(failure):
            VStack(alignment: .leading, spacing: 10) {
                Text(verbatim: ServiceL10n.text(for: failure.messageKey,
                                                fallbackKey: "service_after_sales_error"))
                    .font(AppTheme.fonts.body)
                    .foregroundColor(AppTheme.colors.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
                if failure.isRetryable {
                    Button(action: onRefresh) {
                        Text(verbatim: ServiceL10n.text(for: "service_after_sales_retry",
                                                        fallbackKey: "service_after_sales_retry"))
                    }
                    .buttonStyle(AppSecondaryButtonStyle())
                    .frame(maxWidth: 200)
                }
            }
            .frame(maxWidth: .infinity, alignment: .leading)

        case .loginRequired:
            messageBlock(messageKey: "service_after_sales_login_required",
                         actionTitleKey: "login_register",
                         action: onLogin)

        case .unbound:
            messageBlock(messageKey: "service_after_sales_unbound",
                         actionTitleKey: nil,
                         action: onRefresh)

        case .locationUnauthorized:
            messageBlock(messageKey: "service_after_sales_location_unauthorized",
                         actionTitleKey: "service_after_sales_retry",
                         action: onRefresh)

        case .locationUnavailable:
            messageBlock(messageKey: "service_after_sales_location_unavailable",
                         actionTitleKey: "service_after_sales_retry",
                         action: onRefresh)
        }
    }

    private func messageBlock(messageKey: String,
                              actionTitleKey: String?,
                              action: @escaping () -> Void) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(verbatim: ServiceL10n.text(for: messageKey, fallbackKey: messageKey))
                .font(AppTheme.fonts.body)
                .foregroundColor(AppTheme.colors.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
            if let actionTitleKey = actionTitleKey {
                Button(action: action) {
                    Text(verbatim: ServiceL10n.text(for: actionTitleKey, fallbackKey: actionTitleKey))
                }
                .buttonStyle(AppSecondaryButtonStyle())
                .frame(maxWidth: 200)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    // MARK: - 更多入口（独立点击；无门店仍按配置可跳转）

    @ViewBuilder
    private var moreEntry: some View {
        if config.moreTarget != nil {
            Button(action: onMoreTap) {
                moreLabel(isClickable: true)
            }
            .buttonStyle(.plain)
            .accessibilityAddTraits(.isButton)
        } else {
            moreLabel(isClickable: false)
                .accessibilityAddTraits(.isStaticText)
        }
    }

    private func moreLabel(isClickable: Bool) -> some View {
        HStack(spacing: 6) {
            Text(verbatim: ServiceL10n.text(for: "service_after_sales_more",
                                            fallbackKey: "service_after_sales_more"))
                .font(AppTheme.fonts.subtext.weight(.semibold))
                .foregroundColor(isClickable ? AppTheme.colors.brand : AppTheme.colors.textTertiary)
            AppIcon(systemName: "chevron.right",
                    size: 12,
                    tint: isClickable ? AppTheme.colors.brand : AppTheme.colors.textTertiary)
        }
        .padding(.horizontal, 12)
        .padding(.vertical, 8)
        .background(isClickable ? AppTheme.colors.brand.opacity(0.12) : AppTheme.colors.fillSubtle)
        .clipShape(RoundedRectangle(cornerRadius: AppTheme.layout.radiusBadge, style: .continuous))
        .contentShape(Rectangle())
    }
}

// MARK: - STALE 最后位置提示

struct ServiceAfterSalesLastKnownRow: View {
    let location: ServiceEnergyLocation
    let onRefresh: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 8) {
                AppIcon(systemName: "location.fill",
                        size: 16,
                        tint: AppTheme.colors.brand)
                Text(verbatim: ServiceL10n.text(for: "service_after_sales_location_last_known",
                                                fallbackKey: "service_after_sales_location_last_known"))
                    .font(AppTheme.fonts.subtext.weight(.semibold))
                    .foregroundColor(AppTheme.colors.textPrimary)
                if let time = ServiceAfterSalesPresenter.timeText(location.collectedAt) {
                    Text(verbatim: "\(ServiceL10n.text(for: "remote_field_collected_at", fallbackKey: "remote_field_collected_at")) \(time)")
                        .font(AppTheme.fonts.subtext)
                        .foregroundColor(AppTheme.colors.textSecondary)
                }
                Spacer(minLength: 8)
                Button(action: onRefresh) {
                    Text(verbatim: ServiceL10n.text(for: "service_after_sales_retry",
                                                    fallbackKey: "service_after_sales_retry"))
                        .font(AppTheme.fonts.subtext.weight(.semibold))
                        .foregroundColor(AppTheme.colors.brand)
                }
                .buttonStyle(.plain)
            }
        }
    }
}

// MARK: - 最近门店卡片

private struct ServiceAfterSalesStoreCard: View {
    let store: ServiceAfterSalesStore
    let config: ServiceAfterSalesConfig
    let onStoreTap: () -> Void
    let onBookingTap: () -> Void

    private var unknownText: String {
        ServiceL10n.text(for: ServiceAfterSalesPresenter.unknownValueKey,
                         fallbackKey: ServiceAfterSalesPresenter.unknownValueKey)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            if config.storeTarget != nil {
                Button(action: onStoreTap) {
                    storeInfo
                }
                .buttonStyle(.plain)
                .contentShape(Rectangle())
                .accessibilityAddTraits(.isButton)
            } else {
                storeInfo
            }

            Divider().background(AppTheme.colors.borderSubtle)

            if !store.isBookingAvailable {
                Text(verbatim: ServiceL10n.text(for: "service_after_sales_paused",
                                                fallbackKey: "service_after_sales_paused"))
                    .font(AppTheme.fonts.subtext)
                    .foregroundColor(AppTheme.colors.warning)
            }

            Button(action: {
                if ServiceAfterSalesPresenter.canBook(store, config: config) {
                    onBookingTap()
                }
            }) {
                Text(verbatim: ServiceL10n.text(for: "service_after_sales_booking",
                                                fallbackKey: "service_after_sales_booking"))
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(ServiceAfterSalesBookingButtonStyle())
            .disabled(!ServiceAfterSalesPresenter.canBook(store, config: config))
            .opacity(ServiceAfterSalesPresenter.canBook(store, config: config) ? 1 : 0.5)
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(AppTheme.colors.surface2)
        .clipShape(RoundedRectangle(cornerRadius: AppTheme.layout.radiusCard, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: AppTheme.layout.radiusCard, style: .continuous)
                .strokeBorder(AppTheme.colors.border, lineWidth: AppTheme.layout.borderWidth)
        )
    }

    private var storeInfo: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .top, spacing: 8) {
                Text(verbatim: store.name ?? store.shortName ?? unknownText)
                    .font(AppTheme.fonts.body.weight(.semibold))
                    .foregroundColor(AppTheme.colors.textPrimary)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
                if let label = store.displayLabel, !label.isEmpty {
                    Text(verbatim: label)
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundColor(AppTheme.colors.brand)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3)
                        .background(AppTheme.colors.brand.opacity(0.12))
                        .clipShape(RoundedRectangle(cornerRadius: AppTheme.layout.radiusBadge, style: .continuous))
                        .fixedSize(horizontal: true, vertical: false)
                        .multilineTextAlignment(.trailing)
                        .layoutPriority(1)
                }
            }
            HStack(alignment: .top, spacing: 8) {
                Text(verbatim: store.address ?? unknownText)
                    .font(AppTheme.fonts.subtext)
                    .foregroundColor(AppTheme.colors.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
                    .frame(maxWidth: .infinity, alignment: .leading)
                Text(verbatim: ServiceAfterSalesPresenter.distanceDisplayText(meters: store.distanceMeters))
                    .font(AppTheme.fonts.subtext.weight(.semibold))
                    .foregroundColor(AppTheme.colors.textPrimary)
                    .fixedSize(horizontal: true, vertical: false)
                    .multilineTextAlignment(.trailing)
                    .layoutPriority(1)
            }
        }
    }
}

// MARK: - 预约按钮样式

private struct ServiceAfterSalesBookingButtonStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .font(AppTheme.fonts.subtext.weight(.semibold))
            .foregroundColor(AppTheme.colors.onBrand)
            .frame(maxWidth: .infinity)
            .frame(height: 40)
            .background(configuration.isPressed ? AppTheme.colors.brandPressed : AppTheme.colors.brand)
            .clipShape(RoundedRectangle(cornerRadius: AppTheme.layout.radiusCard, style: .continuous))
    }
}
