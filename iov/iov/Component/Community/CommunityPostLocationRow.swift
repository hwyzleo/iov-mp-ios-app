//
//  CommunityPostLocationRow.swift
//  iov
//
//  Created by CR IOS-APP-DSN-CR-039 on 2026/12/23.
//

import SwiftUI
import MapKit
import CoreLocation

/// 帖子地点行（IOS-APP-DSN-CR-039 §47.7）。
///
/// - 帖子详情头部、信息流卡片、帖子摘要行共用；
/// - `location` 为 nil 或无可展示文本时不渲染（不伪造、不补 0）；
/// - 点击调用 `MKMapItem.openMaps` 跳系统地图并按 coordinate 标记；
///   坐标 / 坐标系非法时仅展示文本、不跳转。
struct CommunityPostLocationRow: View {
    let location: CommunityPostLocation?

    var body: some View {
        if let value = displayLocation {
            if let target = CommunityPostLocationMapTarget(location: value) {
                Button(action: { openInMaps(target) }) {
                    rowContent(value)
                }
                .buttonStyle(.plain)
                .accessibilityElement(children: .combine)
                .accessibilityLabel(Text(accessibilityText(for: value)))
                .accessibilityHint(Text(L10n.community_location_open_map))
            } else {
                rowContent(value)
                    .accessibilityElement(children: .combine)
                    .accessibilityLabel(Text(accessibilityText(for: value)))
            }
        }
    }

    private var displayLocation: CommunityPostLocation? {
        // 只展示地点名称（不展示具体地址）；无名称不渲染
        guard let value = location?.normalized, !value.name.isEmpty else { return nil }
        return value
    }

    private func rowContent(_ value: CommunityPostLocation) -> some View {
        HStack(alignment: .firstTextBaseline, spacing: 6) {
            AppIcon(systemName: "mappin.and.ellipse", size: 14, tint: AppTheme.colors.brand)
            Text(value.name)
                .font(AppTheme.fonts.subtext.weight(.medium))
                .foregroundColor(AppTheme.colors.textSecondary)
                .lineLimit(1)
            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .contentShape(Rectangle())
    }

    private func accessibilityText(for value: CommunityPostLocation) -> String {
        return value.name
    }

    private func openInMaps(_ target: CommunityPostLocationMapTarget) {
        let coordinate = CLLocationCoordinate2D(latitude: target.latitude, longitude: target.longitude)
        let placemark = MKPlacemark(coordinate: coordinate)
        let item = MKMapItem(placemark: placemark)
        item.name = target.name
        item.openInMaps(launchOptions: nil)
    }
}
