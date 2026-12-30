//
//  ServiceEnergyViews.swift
//  iov
//
//  Created by CR IOS-APP-DSN-CR-045 on 2026/12/28.
//
//  服务页能源组件视图：
//  - 顶部真实 MapKit 地图 + 车辆位置（FRESH 为当前位置，STALE 作为车辆最后位置正常标注）
//  - 中间主推最近站点卡片（站名 / 地址 / 距车距离 / 空闲占用 / 价格；模拟站点标注「模拟」）
//  - 底部附近总数（双字段判定）与「更多站点」入口（仅配置有效 moreTarget 时可点，否则保持不可点占位）
//  - 地图 / 最近站点卡片 / 更多站点三处可配置跳转位（仅 target 有效时可点，不自行路由）
//  - 位置采集时间始终展示（不冒充实时）；未授权 / 不可用等异常明确提示，不伪造位置或空闲
//

import SwiftUI
import MapKit

struct ServiceEnergyComponentView: View {
    let titleKey: String?
    let config: ServiceEnergyConfig
    let state: ServiceEnergyState?
    let onRefresh: () -> Void
    let onMapTap: () -> Void
    let onStationTap: () -> Void
    let onMoreTap: () -> Void
    let onLogin: () -> Void
    let onBindVehicle: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            if let title = ServiceL10n.optionalText(for: titleKey) {
                Text(verbatim: title)
                    .font(AppTheme.fonts.title1)
                    .foregroundColor(AppTheme.colors.textPrimary)
            }
            content
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .appCardStyle()
    }

    @ViewBuilder
    private var content: some View {
        switch state ?? .loading {
        case .loading:
            HStack(spacing: 10) {
                ProgressView()
                    .progressViewStyle(.circular)
                    .tint(AppTheme.colors.brand)
                Text(verbatim: ServiceL10n.text(for: "service_energy_loading",
                                                fallbackKey: "service_energy_error"))
                    .font(AppTheme.fonts.body)
                    .foregroundColor(AppTheme.colors.textSecondary)
            }
            .frame(maxWidth: .infinity, alignment: .leading)

        case let .content(content):
            ServiceEnergyFreshContent(content: content,
                                      config: config,
                                      onRefresh: onRefresh,
                                      onMapTap: onMapTap,
                                      onStationTap: onStationTap,
                                      onMoreTap: onMoreTap)

        case .empty:
            ServiceEnergyFooterView(footer: .empty,
                                    moreTarget: config.moreTarget,
                                    onMoreTap: onMoreTap)

        case let .noAvailable(radiusStationTotal):
            ServiceEnergyFooterView(footer: .noAvailable(radiusStationTotal: radiusStationTotal),
                                    moreTarget: config.moreTarget,
                                    onMoreTap: onMoreTap)

        case let .error(failure):
            ServiceEnergyMessageView(
                message: ServiceL10n.text(for: failure.messageKey, fallbackKey: "service_energy_error"),
                actionTitle: failure.isRetryable
                    ? ServiceL10n.text(for: "service_energy_refresh", fallbackKey: "service_retry")
                    : nil,
                action: onRefresh
            )

        case .unbound:
            ServiceEnergyMessageView(
                message: ServiceL10n.text(for: "service_energy_unbound",
                                          fallbackKey: "service_energy_unbound"),
                actionTitle: ServiceL10n.text(for: "service_energy_go_bind",
                                              fallbackKey: "service_energy_go_bind"),
                action: onBindVehicle
            )

        case .loginRequired:
            ServiceEnergyMessageView(
                message: ServiceL10n.text(for: "service_error_unauthorized",
                                          fallbackKey: "service_error_unauthorized"),
                actionTitle: ServiceL10n.text(for: "service_energy_go_login",
                                              fallbackKey: "service_energy_go_login"),
                action: onLogin
            )

        case .locationUnauthorized:
            ServiceEnergyMessageView(
                message: ServiceL10n.text(for: "service_energy_location_unauthorized",
                                          fallbackKey: "service_energy_location_unauthorized"),
                actionTitle: ServiceL10n.text(for: "service_energy_refresh",
                                              fallbackKey: "service_retry"),
                action: onRefresh
            )

        case .locationUnavailable:
            ServiceEnergyMessageView(
                message: ServiceL10n.text(for: "service_energy_location_unavailable",
                                          fallbackKey: "service_energy_location_unavailable"),
                actionTitle: ServiceL10n.text(for: "service_energy_refresh",
                                              fallbackKey: "service_retry"),
                action: onRefresh
            )
        }
    }
}

// MARK: - FRESH / VALID / STALE（车辆最后位置）内容

private struct ServiceEnergyFreshContent: View {
    let content: ServiceEnergyContentState
    let config: ServiceEnergyConfig
    let onRefresh: () -> Void
    let onMapTap: () -> Void
    let onStationTap: () -> Void
    let onMoreTap: () -> Void

    private var locationTitleKey: String {
        content.location.isStale ? "service_energy_location_last_known" : "service_energy_vehicle_location"
    }

    private var annotationTitle: String {
        ServiceL10n.text(for: locationTitleKey, fallbackKey: locationTitleKey)
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 14) {
            mapSection

            HStack(alignment: .center, spacing: 8) {
                ServiceEnergyLocationInfoRow(location: content.location)
                Spacer(minLength: 8)
                Button(action: onRefresh) {
                    Text(verbatim: ServiceL10n.text(for: "service_energy_refresh",
                                                    fallbackKey: "service_retry"))
                        .font(AppTheme.fonts.subtext.weight(.semibold))
                }
                .buttonStyle(.plain)
                .foregroundColor(AppTheme.colors.brand)
            }

            if let station = content.station {
                ServiceEnergyStationCard(station: station,
                                         isClickable: config.stationTarget != nil,
                                         onTap: onStationTap)
            }

            ServiceEnergyFooterView(footer: ServiceEnergyFooter.resolve(total: content.total,
                                                                       radiusStationTotal: content.radiusStationTotal),
                                    moreTarget: config.moreTarget,
                                    onMoreTap: onMoreTap)
        }
    }

    private var mapSection: some View {
        ZStack {
            ServiceEnergyMapView(latitude: content.location.latitude,
                                 longitude: content.location.longitude,
                                 annotationTitle: annotationTitle)
            if config.mapTarget != nil {
                Button(action: onMapTap) {
                    Color.clear
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(Text(verbatim: annotationTitle))
                .accessibilityAddTraits(.isButton)
            }
        }
        .frame(height: 180)
        .frame(maxWidth: .infinity)
        .clipShape(RoundedRectangle(cornerRadius: AppTheme.layout.radiusMedia, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: AppTheme.layout.radiusMedia, style: .continuous)
                .strokeBorder(AppTheme.colors.border, lineWidth: AppTheme.layout.borderWidth)
        )
    }
}

// MARK: - 地图（真实 MapKit）

private struct ServiceEnergyMapView: UIViewRepresentable {
    let latitude: Double
    let longitude: Double
    let annotationTitle: String

    func makeCoordinator() -> Coordinator {
        Coordinator()
    }

    func makeUIView(context: Context) -> MKMapView {
        let mapView = MKMapView()
        mapView.isRotateEnabled = false
        mapView.isPitchEnabled = false
        mapView.showsCompass = false
        mapView.delegate = context.coordinator
        return mapView
    }

    func updateUIView(_ mapView: MKMapView, context: Context) {
        let coordinate = CLLocationCoordinate2D(latitude: latitude, longitude: longitude)
        let key = "\(latitude),\(longitude)"
        if context.coordinator.lastCoordinateKey != key {
            context.coordinator.lastCoordinateKey = key
            let annotation = MKPointAnnotation()
            annotation.coordinate = coordinate
            annotation.title = annotationTitle
            mapView.removeAnnotations(mapView.annotations)
            mapView.addAnnotation(annotation)
            let region = MKCoordinateRegion(center: coordinate,
                                            latitudinalMeters: 1500,
                                            longitudinalMeters: 1500)
            mapView.setRegion(region, animated: false)
        }
    }

    final class Coordinator: NSObject, MKMapViewDelegate {
        var lastCoordinateKey: String?
    }
}

// MARK: - 位置信息（FRESH 质量 / STALE 最后位置）

private struct ServiceEnergyLocationInfoRow: View {
    let location: ServiceEnergyLocation

    private var titleText: String {
        if location.isStale {
            return ServiceL10n.text(for: "service_energy_location_last_known",
                                    fallbackKey: "service_energy_location_last_known")
        }
        return ServiceL10n.text(for: location.qualityKey,
                                fallbackKey: "remote_field_quality_unknown")
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack(spacing: 8) {
                AppIcon(systemName: "location.fill",
                        size: 16,
                        tint: AppTheme.colors.brand)
                Text(verbatim: titleText)
                    .font(AppTheme.fonts.subtext.weight(.semibold))
                    .foregroundColor(AppTheme.colors.textPrimary)
                if let time = ServiceEnergyPresenter.timeText(location.collectedAt) {
                    Text(verbatim: "\(ServiceL10n.text(for: "remote_field_collected_at", fallbackKey: "remote_field_collected_at")) \(time)")
                        .font(AppTheme.fonts.subtext)
                        .foregroundColor(AppTheme.colors.textSecondary)
                }
            }
        }
    }
}

// MARK: - 主推站点卡片

private struct ServiceEnergyStationCard: View {
    let station: ServiceEnergyStationViewState
    var isClickable: Bool = false
    var onTap: () -> Void = {}

    var body: some View {
        if isClickable {
            Button(action: onTap) {
                cardContent
            }
            .buttonStyle(.plain)
            .contentShape(Rectangle())
            .accessibilityLabel(Text(verbatim: station.name ?? unknownText))
            .accessibilityAddTraits(.isButton)
        } else {
            cardContent
        }
    }

    private var cardContent: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .top, spacing: 8) {
                Text(verbatim: station.name ?? unknownText)
                    .font(AppTheme.fonts.body.weight(.semibold))
                    .foregroundColor(AppTheme.colors.textPrimary)
                    .fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
                if station.simulated {
                    Text(verbatim: ServiceL10n.text(for: "service_energy_simulated",
                                                    fallbackKey: "service_energy_simulated"))
                        .font(.system(size: 11, weight: .semibold))
                        .foregroundColor(AppTheme.colors.warning)
                        .padding(.horizontal, 8)
                        .padding(.vertical, 3)
                        .background(AppTheme.colors.warning.opacity(0.16))
                        .clipShape(RoundedRectangle(cornerRadius: AppTheme.layout.radiusBadge,
                                                    style: .continuous))
                        .accessibilityLabel(Text(verbatim: ServiceL10n.text(for: "service_energy_simulated",
                                                                            fallbackKey: "service_energy_simulated")))
                }
                if isClickable {
                    AppIcon(systemName: "chevron.right",
                            size: 12,
                            tint: AppTheme.colors.brand)
                }
            }

            addressDistanceRow

            gunStatusPriceRow

            let sourceParts = sourceMetaParts(for: station)
            if !sourceParts.isEmpty {
                Text(verbatim: sourceParts.joined(separator: " · "))
                    .font(.system(size: 11))
                    .foregroundColor(AppTheme.colors.textTertiary)
            }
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

    private var unknownText: String {
        ServiceL10n.text(for: ServiceEnergyPresenter.unknownValueKey,
                         fallbackKey: ServiceEnergyPresenter.unknownValueKey)
    }

    private func sourceMetaParts(for station: ServiceEnergyStationViewState) -> [String] {
        var parts: [String] = []
        if let sourceName = station.sourceName, !sourceName.isEmpty {
            let format = ServiceL10n.text(for: "service_energy_source_name",
                                          fallbackKey: "service_energy_source_name")
            parts.append(String(format: format, sourceName))
        }
        if let sourceTime = ServiceEnergyPresenter.timeText(station.sourceUpdateTime) {
            let format = ServiceL10n.text(for: "service_energy_source_time",
                                          fallbackKey: "service_energy_source_time")
            parts.append(String(format: format, sourceTime))
        }
        return parts
    }

    private var addressDistanceRow: some View {
        HStack(alignment: .top, spacing: 8) {
            Text(verbatim: station.address?.isEmpty == false ? station.address! : unknownText)
                .font(AppTheme.fonts.subtext)
                .foregroundColor(AppTheme.colors.textPrimary)
                .multilineTextAlignment(.leading)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)

            Text(verbatim: ServiceEnergyPresenter.distanceText(meters: station.distanceMeters) ?? unknownText)
                .font(AppTheme.fonts.subtext)
                .foregroundColor(AppTheme.colors.textPrimary)
                .multilineTextAlignment(.trailing)
                .lineLimit(1)
                .fixedSize(horizontal: true, vertical: false)
                .layoutPriority(1)
        }
    }

    private var gunStatusPriceRow: some View {
        HStack(alignment: .top, spacing: 10) {
            HStack(spacing: 8) {
                inlineGunCount(titleKey: "service_energy_idle_guns",
                               count: station.idleGunCount,
                               color: AppTheme.colors.electric)
                inlineGunCount(titleKey: "service_energy_occupied_guns",
                               count: station.occupiedGunCount,
                               color: AppTheme.colors.warning)
                inlineGunCount(titleKey: "service_energy_unknown_guns",
                               count: station.unknownGunCount,
                               color: AppTheme.colors.textTertiary)
            }
            .lineLimit(1)
            .minimumScaleFactor(0.75)
            .fixedSize(horizontal: true, vertical: false)
            .layoutPriority(1)

            Text(verbatim: ServiceEnergyPresenter.priceText(station.price) ?? unknownText)
                .font(AppTheme.fonts.subtext)
                .foregroundColor(AppTheme.colors.textPrimary)
                .multilineTextAlignment(.trailing)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .trailing)
        }
    }

    private func inlineGunCount(titleKey: String, count: Int?, color: Color) -> Text {
        let title = ServiceL10n.text(for: titleKey, fallbackKey: titleKey)
        let value = ServiceEnergyPresenter.gunCountText(count) ?? unknownText
        return Text(verbatim: "\(title):")
            .font(.system(size: 11))
            .foregroundColor(AppTheme.colors.textTertiary)
            + Text(verbatim: value)
            .font(.system(size: 12, weight: .semibold))
            .foregroundColor(color)
    }
}

// MARK: - 底部总数 + 更多占位

private struct ServiceEnergyFooterView: View {
    let footer: ServiceEnergyFooter
    var moreTarget: ServiceTargetViewState? = nil
    var onMoreTap: () -> Void = {}

    var body: some View {
        // 底部总数 + 更多入口同行左右排布：左侧文案可换行，右侧入口固定宽度优先不被挤压
        HStack(alignment: .center, spacing: 12) {
            Text(verbatim: footerText)
                .font(AppTheme.fonts.subtext)
                .foregroundColor(AppTheme.colors.textSecondary)
                .multilineTextAlignment(.leading)
                .fixedSize(horizontal: false, vertical: true)
                .frame(maxWidth: .infinity, alignment: .leading)

            if moreTarget != nil {
                Button(action: onMoreTap) {
                    moreLabel(isClickable: true)
                }
                .buttonStyle(.plain)
                .accessibilityLabel(Text(verbatim: moreTitle))
                .accessibilityAddTraits(.isButton)
                .fixedSize(horizontal: true, vertical: false)
                .layoutPriority(1)
            } else {
                // 未配置 / NONE / 非法 target：保持不可点占位视觉与语义（避免死入口）
                moreLabel(isClickable: false)
                    .accessibilityAddTraits(.isStaticText)
                    .fixedSize(horizontal: true, vertical: false)
                    .layoutPriority(1)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }

    private var moreTitle: String {
        ServiceL10n.text(for: "service_energy_more", fallbackKey: "service_energy_more")
    }

    private func moreLabel(isClickable: Bool) -> some View {
        HStack(spacing: 6) {
            Text(verbatim: moreTitle)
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

    private var footerText: String {
        switch footer {
        case .empty:
            return ServiceL10n.text(for: "service_energy_empty",
                                    fallbackKey: "service_energy_empty")
        case let .noAvailable(radiusStationTotal):
            let format = ServiceL10n.text(for: "service_energy_no_available_count",
                                          fallbackKey: "service_energy_no_available")
            return String(format: format, radiusStationTotal)
        case let .total(total):
            let format = ServiceL10n.text(for: "service_energy_total_count",
                                          fallbackKey: "service_energy_total_count")
            return String(format: format, total)
        }
    }
}

// MARK: - 通用提示

private struct ServiceEnergyMessageView: View {
    let message: String
    let actionTitle: String?
    let action: () -> Void

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            Text(verbatim: message)
                .font(AppTheme.fonts.body)
                .foregroundColor(AppTheme.colors.textSecondary)
                .fixedSize(horizontal: false, vertical: true)
            if let actionTitle = actionTitle {
                Button(action: action) {
                    Text(verbatim: actionTitle)
                }
                .buttonStyle(AppSecondaryButtonStyle())
                .frame(maxWidth: 200)
            }
        }
        .frame(maxWidth: .infinity, alignment: .leading)
    }
}
