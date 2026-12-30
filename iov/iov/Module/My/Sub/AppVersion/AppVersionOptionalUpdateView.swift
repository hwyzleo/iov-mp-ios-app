//
//  AppVersionOptionalUpdateView.swift
//  iov
//
//  Created by CR IOS-APP-DSN-CR-049 on 2026/12/30.
//
//  可选更新弹窗（sheet）：可关闭/暂不更新，不持久化忽略标记
//

import SwiftUI

struct AppVersionOptionalUpdateView: View {

    let presentation: OptionalUpdatePresentation
    let onLater: () -> Void
    @Environment(\.openURL) private var openURL
    @State private var storeErrorMessageKey: String?

    private var info: AppVersionInfo { presentation.info }

    var body: some View {
        ZStack {
            AppTheme.colors.background.ignoresSafeArea()
            VStack(spacing: AppTheme.layout.spacing) {
                Text(LocalizedStringKey("app_version_optional_title"))
                    .font(AppTheme.fonts.title1)
                    .foregroundColor(AppTheme.colors.textPrimary)
                    .padding(.top, AppTheme.layout.sectionSpacing)

                Text(verbatim: AppVersionPresenter.formattedVersionText(key: "app_version_new_version",
                                                                        versionName: info.versionName))
                    .font(AppTheme.fonts.body.weight(.semibold))
                    .foregroundColor(AppTheme.colors.brand)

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
                .frame(maxHeight: 220)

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

                RoundedCornerButton(nameLocal: LocalizedStringKey("app_version_later"),
                                    color: AppTheme.colors.textSecondary,
                                    bgColor: AppTheme.colors.surface2,
                                    borderColor: AppTheme.colors.border) {
                    onLater()
                }
            }
            .padding(.horizontal, AppTheme.layout.margin)
            .padding(.bottom, AppTheme.layout.sectionSpacing)
        }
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

