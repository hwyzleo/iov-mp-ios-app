//
//  AfterSalesPageComponents.swift
//  iov
//
//  Created by CR IOS-APP-DSN-CR-048 on 2026/12/30.
//

import SwiftUI

struct AfterSalesStatusMessageView: View {
    let messageKey: String
    let actionTitleKey: String?
    let action: () -> Void

    var body: some View {
        VStack(spacing: AppTheme.layout.spacing) {
            AppIcon(systemName: "exclamationmark.triangle.fill",
                    size: 28,
                    tint: AppTheme.colors.warning)
            Text(verbatim: ServiceL10n.text(for: messageKey, fallbackKey: messageKey))
                .font(AppTheme.fonts.body)
                .foregroundColor(AppTheme.colors.textSecondary)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
                .padding(.horizontal, AppTheme.layout.margin)
            if let actionTitleKey = actionTitleKey {
                Button(action: action) {
                    Text(verbatim: ServiceL10n.text(for: actionTitleKey, fallbackKey: actionTitleKey))
                }
                .buttonStyle(AppSecondaryButtonStyle())
                .frame(maxWidth: 240)
            }
        }
        .padding(AppTheme.layout.margin)
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

struct AfterSalesStoreDetailContent: View {
    let store: ServiceAfterSalesStore

    private var unknownText: String {
        ServiceL10n.text(for: ServiceAfterSalesPresenter.unknownValueKey,
                         fallbackKey: ServiceAfterSalesPresenter.unknownValueKey)
    }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 14) {
                VStack(alignment: .leading, spacing: 8) {
                    Text(verbatim: store.name ?? store.shortName ?? unknownText)
                        .font(AppTheme.fonts.title1)
                        .foregroundColor(AppTheme.colors.textPrimary)
                        .fixedSize(horizontal: false, vertical: true)
                    if let label = store.displayLabel, !label.isEmpty {
                        Text(verbatim: label)
                            .font(AppTheme.fonts.subtext.weight(.semibold))
                            .foregroundColor(AppTheme.colors.brand)
                            .padding(.horizontal, 8)
                            .padding(.vertical, 3)
                            .background(AppTheme.colors.brand.opacity(0.12))
                            .clipShape(RoundedRectangle(cornerRadius: AppTheme.layout.radiusBadge,
                                                        style: .continuous))
                    }
                    Text(verbatim: store.address ?? unknownText)
                        .font(AppTheme.fonts.body)
                        .foregroundColor(AppTheme.colors.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)
                }

                Divider().background(AppTheme.colors.borderSubtle)

                if let hours = store.businessHours, !hours.isEmpty {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(verbatim: ServiceL10n.text(for: "service_after_sales_business_hours",
                                                        fallbackKey: "service_after_sales_business_hours"))
                            .font(AppTheme.fonts.subtext)
                            .foregroundColor(AppTheme.colors.textTertiary)
                        Text(verbatim: hours)
                            .font(AppTheme.fonts.body)
                            .foregroundColor(AppTheme.colors.textPrimary)
                    }
                }

                if !store.capabilityCodes.isEmpty {
                    VStack(alignment: .leading, spacing: 4) {
                        Text(verbatim: ServiceL10n.text(for: "service_after_sales_capabilities",
                                                        fallbackKey: "service_after_sales_capabilities"))
                            .font(AppTheme.fonts.subtext)
                            .foregroundColor(AppTheme.colors.textTertiary)
                        Text(verbatim: store.capabilityCodes.joined(separator: ", "))
                            .font(AppTheme.fonts.body)
                            .foregroundColor(AppTheme.colors.textPrimary)
                    }
                }

                Text(verbatim: acceptStatusText)
                    .font(AppTheme.fonts.subtext.weight(.semibold))
                    .foregroundColor(store.isBookingAvailable ? AppTheme.colors.brand : AppTheme.colors.warning)
            }
            .padding(AppTheme.layout.cardPadding)
            .frame(maxWidth: .infinity, alignment: .leading)
            .appCardStyle()
            .padding(.horizontal, AppTheme.layout.margin)
            .padding(.top, 12)
            .padding(.bottom, 24)
        }
    }

    private var acceptStatusText: String {
        if store.isBookingAvailable {
            return ServiceL10n.text(for: "service_after_sales_booking",
                                    fallbackKey: "service_after_sales_booking")
        }
        return ServiceL10n.text(for: "service_after_sales_paused",
                                fallbackKey: "service_after_sales_paused")
    }
}

struct AfterSalesStoreRow: View {
    let store: ServiceAfterSalesStore
    let highlighted: Bool

    private var unknownText: String {
        ServiceL10n.text(for: ServiceAfterSalesPresenter.unknownValueKey,
                         fallbackKey: ServiceAfterSalesPresenter.unknownValueKey)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 8) {
            HStack(alignment: .top, spacing: 8) {
                Text(verbatim: store.name ?? store.shortName ?? unknownText)
                    .font(AppTheme.fonts.body.weight(.semibold))
                    .foregroundColor(AppTheme.colors.textPrimary)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
                if let label = store.displayLabel, !label.isEmpty {
                    Text(verbatim: label)
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundColor(AppTheme.colors.brand)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3)
                        .background(AppTheme.colors.brand.opacity(0.12))
                        .clipShape(RoundedRectangle(cornerRadius: AppTheme.layout.radiusBadge,
                                                    style: .continuous))
                }
            }
            Text(verbatim: store.address ?? unknownText)
                .font(AppTheme.fonts.subtext)
                .foregroundColor(AppTheme.colors.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
            HStack(spacing: 8) {
                Text(verbatim: ServiceAfterSalesPresenter.distanceDisplayText(meters: store.distanceMeters))
                    .font(AppTheme.fonts.subtext.weight(.semibold))
                    .foregroundColor(AppTheme.colors.textPrimary)
                Spacer(minLength: 8)
                Text(verbatim: store.isBookingAvailable
                        ? ServiceL10n.text(for: "service_after_sales_booking",
                                           fallbackKey: "service_after_sales_booking")
                        : ServiceL10n.text(for: "service_after_sales_paused",
                                           fallbackKey: "service_after_sales_paused"))
                    .font(AppTheme.fonts.subtext.weight(.semibold))
                    .foregroundColor(store.isBookingAvailable ? AppTheme.colors.brand : AppTheme.colors.warning)
            }
        }
        .padding(12)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(AppTheme.colors.surface2)
        .clipShape(RoundedRectangle(cornerRadius: AppTheme.layout.radiusCard, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: AppTheme.layout.radiusCard, style: .continuous)
                .strokeBorder(highlighted ? AppTheme.colors.brand : AppTheme.colors.border,
                              lineWidth: highlighted ? 2 : AppTheme.layout.borderWidth)
        )
    }
}

struct AfterSalesBookingStoreCard: View {
    let store: ServiceAfterSalesStore

    private var unknownText: String {
        ServiceL10n.text(for: ServiceAfterSalesPresenter.unknownValueKey,
                         fallbackKey: ServiceAfterSalesPresenter.unknownValueKey)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(verbatim: store.name ?? store.shortName ?? unknownText)
                .font(AppTheme.fonts.title1)
                .foregroundColor(AppTheme.colors.textPrimary)
                .fixedSize(horizontal: false, vertical: true)
            Text(verbatim: store.address ?? unknownText)
                .font(AppTheme.fonts.body)
                .foregroundColor(AppTheme.colors.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(AppTheme.layout.cardPadding)
        .frame(maxWidth: .infinity, alignment: .leading)
        .appCardStyle()
    }
}
