//
//  AppVersionForceUpdateView.swift
//  iov
//
//  Created by CR IOS-APP-DSN-CR-049 on 2026/12/30.
//
//  强制更新全屏页：根级覆盖登录页与主 Tab，不可关闭/跳过/下滑；
//  仅提供服务端 storeUrl 打开 App Store，失败停留并可重试。
//

import SwiftUI

struct AppVersionForceUpdateView: View {

    let presentation: ForceUpdatePresentation
    @Environment(\.openURL) private var openURL
    @State private var storeErrorMessageKey: String?

    private var info: AppVersionInfo { presentation.info }
    private var currentVersion: String { presentation.policy.currentVersion }

    var body: some View {
        ZStack {
            AppTheme.colors.background.ignoresSafeArea()
            VStack(spacing: AppTheme.layout.spacing) {
                Spacer(minLength: 24)

                AppIcon(systemName: "arrow.down.circle.fill",
                        size: 48,
                        tint: AppTheme.colors.brand,
                        backed: true,
                        backingColor: AppTheme.colors.surface2)

                Text(LocalizedStringKey("app_version_force_title"))
                    .font(AppTheme.fonts.bigTitle)
                    .foregroundColor(AppTheme.colors.textPrimary)
                    .multilineTextAlignment(.center)

                VStack(spacing: 6) {
                    Text(verbatim: AppVersionPresenter.formattedVersionText(key: "app_version_new_version",
                                                                            versionName: info.versionName))
                        .font(AppTheme.fonts.title1)
                        .foregroundColor(AppTheme.colors.brand)
                    Text(verbatim: AppVersionPresenter.formattedVersionText(key: "app_version_current_version",
                                                                            versionName: currentVersion))
                        .font(AppTheme.fonts.subtext)
                        .foregroundColor(AppTheme.colors.textSecondary)
                }

                ScrollView {
                    VStack(alignment: .leading, spacing: 8) {
                        Text(verbatim: AppVersionPresenter.releaseNotes(for: info))
                            .font(AppTheme.fonts.body)
                            .foregroundColor(AppTheme.colors.textPrimary)
                            .lineSpacing(4)
                            .frame(maxWidth: .infinity, alignment: .leading)
                    }
                    .appCardStyle()
                }
                .frame(maxHeight: 260)

                if let key = storeErrorMessageKey {
                    Text(LocalizedStringKey(key))
                        .font(AppTheme.fonts.subtext)
                        .foregroundColor(AppTheme.colors.warning)
                        .multilineTextAlignment(.center)
                        .frame(maxWidth: .infinity, alignment: .center)
                }

                RoundedCornerButton(nameLocal: LocalizedStringKey("app_version_go_update"),
                                    color: AppTheme.colors.onBrand,
                                    bgColor: AppTheme.colors.brand) {
                    openStore()
                }

                Spacer(minLength: 24)
            }
            .padding(.horizontal, AppTheme.layout.margin)
            .padding(.vertical, AppTheme.layout.sectionSpacing)
        }
        .interactiveDismissDisabled(true)
    }

    private func openStore() {
        guard let url = AppVersionStoreURL.validatedHTTPSURL(from: info.storeUrl) else {
            storeErrorMessageKey = "app_version_store_unavailable"
            return
        }
        storeErrorMessageKey = nil
        openURL(url) { accepted in
            guard !accepted else { return }
            DispatchQueue.main.async {
                storeErrorMessageKey = "app_version_store_unavailable"
            }
        }
    }
}

/// 启动检查失败且无有效强制缓存时的非阻塞轻提示横幅（自动消失，不拦截交互）
struct AppVersionTransientNoticeBanner: View {
    let messageKey: String

    var body: some View {
        Text(LocalizedStringKey(messageKey))
            .font(AppTheme.fonts.subtext)
            .foregroundColor(AppTheme.colors.textPrimary)
            .padding(.horizontal, AppTheme.layout.cardPadding)
            .padding(.vertical, AppTheme.layout.compactPadding)
            .background(AppTheme.colors.surface2)
            .clipShape(RoundedRectangle(cornerRadius: AppTheme.layout.radiusBadge, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: AppTheme.layout.radiusBadge, style: .continuous)
                    .strokeBorder(AppTheme.colors.border, lineWidth: AppTheme.layout.borderWidth)
            )
            .allowsHitTesting(false)
    }
}

