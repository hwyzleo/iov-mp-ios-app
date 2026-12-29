//
//  MyView_NotLoginContent.swift
//  iov
//
//  Created by hwyz_leo on 2024/9/1.
//

import SwiftUI
import SwiftyJSON
import MBProgressHUD

extension MyPage {
    struct NotLogin: View {
        var tapScanAction: (() -> Void)?
        var tapQrCodeAction: (() -> Void)?
        var tapLoginAction: (() -> Void)?
        var tapMessageAction: (() -> Void)?
        var tapSettingAction: (() -> Void)?
        /// 服务支持「意见反馈」入口（未登录可点击，走登录门禁）
        var tapFeedbackAction: (() -> Void)? = nil
        
        var body: some View {
            VStack(spacing: 0) {
                Spacer().frame(height: kStatusBarHeight)
                MyPage.TopBar(
                    tapScanAction: { tapScanAction?() },
                    tapQrCodeAction: { tapQrCodeAction?() },
                    tapLoginAction: { tapLoginAction?() },
                    tapMessageAction: { tapMessageAction?() },
                    tapSettingAction: { tapSettingAction?() }
                )
                .padding(.horizontal, AppTheme.layout.margin)
                
                ScrollView {
                    VStack(spacing: AppTheme.layout.spacing) {
                        VStack(alignment: .leading, spacing: 24) {
                            HStack {
                                Text(LocalizedStringKey("not_login_welcome"))
                                    .font(AppTheme.fonts.title1)
                                    .foregroundColor(AppTheme.colors.textPrimary)
                                    .lineLimit(2)
                                    .frame(height: 80)
                                Spacer()
                                Image("my_place_holder")
                                    .resizable()
                                    .scaledToFit()
                                    .frame(width: 80, height: 80)
                                    .clipShape(Circle())
                            }
                            
                            RoundedCornerButton(
                                nameLocal: LocalizedStringKey("login_register"),
                                color: AppTheme.colors.onBrand,
                                bgColor: AppTheme.colors.brand
                            ) {
                                tapLoginAction?()
                            }
                        }
                        .appCardStyle()

                        // 服务支持：未登录也可点击意见反馈，先走既有登录门禁
                        VStack(spacing: 0) {
                            Button(action: { tapFeedbackAction?() }) {
                                HStack(spacing: 16) {
                                    Image("icon_modify")
                                        .resizable()
                                        .renderingMode(.template)
                                        .foregroundColor(AppTheme.colors.textSecondary)
                                        .frame(width: 20, height: 20)
                                    Text(LocalizedStringKey("feedback"))
                                        .font(AppTheme.fonts.body)
                                        .foregroundColor(AppTheme.colors.textPrimary)
                                    Spacer()
                                    AppIcon(systemName: "chevron.right")
                                        .font(.system(size: 12))
                                        .foregroundColor(AppTheme.colors.textTertiary)
                                }
                                .padding(.vertical, 16)
                                .padding(.horizontal, 4)
                                .contentShape(Rectangle())
                            }
                            .buttonStyle(AppCardButtonStyle())
                            .accessibilityElement(children: .combine)
                        }
                        .appCardStyle()
                    }
                    .padding(.horizontal, AppTheme.layout.margin)
                    .padding(.top, 20)
                }
                .scrollIndicators(.hidden)
            }
            .appBackground()
        }
    }
}

struct MyView_NotLogin_Previews: PreviewProvider {
    static var previews: some View {
        MyPage.NotLogin()
            .environment(\.locale, .init(identifier: "zh-Hans"))
    }
}
