//
//  LoginView_MobileLogin.swift
//  iov
//
//  Created by hwyz_leo on 2024/9/1.
//

import SwiftUI

/// 手机号登录
extension LoginPage {

    struct MobileLogin: View {

        let mobile: String
        let agree: Bool
        let countryRegionCode: String
        let operation: LoginTypes.Model.LoginOperation
        let intent: LoginIntentProtocol

        private var isSendingCode: Bool {
            return operation == .sendingCode
        }

        private var isMobileValid: Bool {
            return MobileNumber.isValidMainlandMobile(mobile)
        }

        var body: some View {
            ZStack(alignment: .top) {
                // 整屏铺底：内容不足一屏时不露出系统白底，点击空白可收起键盘
                AppTheme.colors.background
                    .ignoresSafeArea()
                    .contentShape(Rectangle())
                    .onTapGesture { hideKeyboard() }

                VStack(alignment: .leading, spacing: 0) {
                    // 顶部返回：安全区由父容器插入，不再叠加状态栏高度（避免首行留白）
                    TopBackTitleBar {
                        intent.onTapExitLoginIcon()
                    }

                    Spacer().frame(height: 88)

                    // 标题
                    Text(L10n.login_register)
                        .font(AppTheme.fonts.bigTitle)
                        .foregroundColor(AppTheme.colors.fontPrimary)

                    // 手机号输入（行高固定，避免被父容器拉伸）
                    HStack(spacing: 12) {
                        Text(countryRegionCode)
                            .font(.system(size: 17, weight: .medium))
                            .foregroundColor(AppTheme.colors.fontPrimary)

                        Rectangle()
                            .fill(AppTheme.colors.fontTertiary.opacity(0.4))
                            .frame(width: 1, height: 18)

                        MobileTextField(
                            mobile: Binding(
                                get: { mobile },
                                set: { intent.onChangeMobile($0) }
                            )
                        )
                        .disabled(isSendingCode)
                    }
                    .frame(height: 32)
                    .padding(.top, 40)

                    Rectangle()
                        .fill(AppTheme.colors.brandMain.opacity(0.6))
                        .frame(height: 1)
                        .padding(.top, 10)

                    // 主按钮
                    RoundedCornerButton(
                        nameLocal: LocalizedStringKey("get_verify_code"),
                        color: .black,
                        bgColor: isMobileValid && agree
                            ? AppTheme.colors.brandMain
                            : AppTheme.colors.brandMain.opacity(0.3)
                    ) {
                        // 校验与重复提交拦截由 LoginIntent 统一负责
                        intent.onTapSendVerifyCodeButton(
                            countryRegionCode: countryRegionCode,
                            mobile: mobile
                        )
                    }
                    .disabled(operation != .idle)
                    .padding(.top, 36)

                    if isSendingCode {
                        ProgressView()
                            .progressViewStyle(.circular)
                            .tint(AppTheme.colors.brandMain)
                            .frame(maxWidth: .infinity)
                            .padding(.top, 16)
                    }

                    // 协议勾选（整行可点，避免 18pt 小热区）
                    HStack(alignment: .top, spacing: 8) {
                        Image(systemName: agree ? "checkmark.circle.fill" : "circle")
                            .resizable()
                            .frame(width: 16, height: 16)
                            .foregroundColor(agree ? AppTheme.colors.brandMain : AppTheme.colors.fontTertiary)
                            .padding(.top, 1)

                        Text(L10n.login_confirm_tip)
                            .font(AppTheme.fonts.subtext)
                            .foregroundColor(AppTheme.colors.fontSecondary)
                            .lineSpacing(4)
                    }
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .contentShape(Rectangle())
                    .onTapGesture {
                        guard !isSendingCode else { return }
                        withAnimation(.spring()) {
                            intent.onToggleAgree()
                        }
                    }
                    .padding(.top, 20)
                    .padding(.bottom, 12)
                }
                .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .top)
                .padding(.horizontal, AppTheme.layout.margin * 1.5)
            }
        }

        private func hideKeyboard() {
            UIApplication.shared.sendAction(
                #selector(UIResponder.resignFirstResponder),
                to: nil,
                from: nil,
                for: nil
            )
        }
    }

}

struct LoginView_MobileLogin_Previews: PreviewProvider {
    @StateObject static var appGlobalState = AppGlobalState.shared
    static var previews: some View {
        LoginPage.buildMobileLogin()
            .environmentObject(appGlobalState)
            .environment(\.locale, .init(identifier: "zh-Hans"))
    }
}
