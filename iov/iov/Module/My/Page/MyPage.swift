//
//  MyView.swift
//  iov
//
//  Created by hwyz_leo on 2024/9/1.
//

import SwiftUI

struct MyPage: View {
    
    @StateObject var container: MviContainer<MyIntentProtocol, MyModelStateProtocol>
    /// 订阅用户资料变更：登录后资料是异步回填的（CIAM 登录响应不含昵称/头像），
    /// Realm 对象不会发布变化，必须由这里感知才能自动重绘
    @ObservedObject private var profileStore = UserProfileStore.shared
    /// 意见反馈登录门禁协调器（已登录直进；未登录登录后续跑一次）
    @StateObject private var feedbackLogin = FeedbackLoginCoordinator()
    @State private var feedbackLoginHint: String?
    private var intent: MyIntentProtocol { container.intent }
    private var state: MyModelStateProtocol { container.model }
    
    var body: some View {
        ZStack {
            switch state.contentState {
            case .loading:
                ProgressView()
                    .progressViewStyle(.circular)
                    .scaleEffect(2)
            case .notLogin:
                notLogin
            case .login:
                // 资料未落库（如退出登录、会话失效竞态）时降级为未登录态，禁止强解包崩溃
                if let profile = UserManager.snapshot() {
                    login(profile: profile)
                } else {
                    notLogin
                }
            case .scan:
                CustomScannerView() {
                    intent.onTapBackFromScan()
                } qrcodeAction: { qrcode in
                    debugPrint("QRCode: \(qrcode)")
                    intent.onTapBackFromScan()
                }
                .ignoresSafeArea()
            case let .error(text):
                ErrorTip(text: text)
            }
        }
        .overlay(alignment: .top) {
            if let hint = feedbackLoginHint {
                FeedbackToastView(message: hint)
                    .padding(.horizontal, AppTheme.layout.margin)
                    .padding(.top, 56)
            }
        }
        .onChange(of: feedbackLoginHint) { hint in
            guard let hint = hint else { return }
            DispatchQueue.main.asyncAfter(deadline: .now() + 2.2) {
                if feedbackLoginHint == hint { feedbackLoginHint = nil }
            }
        }
        .fullScreenCover(isPresented: $feedbackLogin.showLogin, onDismiss: {
            feedbackLogin.handleLoginDismissed()
        }) {
            LoginPage.buildMobileLogin()
        }
        .onAppear {
            intent.viewOnAppear()
        }
    }
    
    // MARK: - 子视图
    
    private var notLogin: some View {
        MyPage.NotLogin(
            tapScanAction: { intent.onTapScan() },
            tapQrCodeAction: { intent.onTapMyQrCode() },
            tapLoginAction: { intent.onTapLogin() },
            tapSettingAction: { intent.onTapSetting() },
            tapFeedbackAction: { handleTapFeedback() }
        )
    }
    
    private func login(profile: UserProfileSnapshot) -> some View {
        MyPage.Login(
            user: profile,
            tapScanAction: { intent.onTapScan() },
            tapQrCodeAction: { intent.onTapMyQrCode() },
            tapMessageAction: { intent.onTapMessage() },
            tapSettingAction: { intent.onTapSetting() },
            tapUserAction: { intent.onTapProfile() },
            tapFollowingAction: { intent.onTapMyFollowing() },
            tapFollowersAction: { intent.onTapMyFollowers() },
            tapPostsAction: { intent.onTapMyPosts() },
            tapOrderAction: { intent.onTapMyOrder() },
            tapChargingPileAction: { intent.onTapChargingPile() },
            tapPointsAction: { intent.onTapMyPoints() },
            tapRightsAction: { intent.onTapMyRights() },
            tapTestDriveReportAction: { intent.onTapTestDriveReport() },
            tapTestDriveAppointmentsAction: { intent.onTapMyTestDriveAppointments() },
            tapFeedbackAction: { handleTapFeedback() }
        )
    }

    /// 意见反馈入口：已登录直进；未登录走既有登录门禁并续跑一次，取消给予提示
    private func handleTapFeedback() {
        feedbackLogin.onLoginCancelled = {
            feedbackLoginHint = NSLocalizedString("feedback_login_cancelled_hint", comment: "")
        }
        feedbackLogin.requireLogin {
            intent.onTapFeedback()
        }
    }
}
