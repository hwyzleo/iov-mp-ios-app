//
//  IovApp.swift
//  IOV
//
//  Created by hwyz_leo on 2024/8/31.
//

import SwiftUI
import UIKit

@main
struct IovApp: App {
    @StateObject var appGlobalState = AppGlobalState.shared
    @UIApplicationDelegateAdaptor(AppDelegate.self) var appDelegate
    @Environment(\.scenePhase) private var scenePhase
    
    var body: some Scene {
        WindowGroup {
            ContentView()
                .environmentObject(appGlobalState)
                .environment(\.locale, appGlobalState.appLocale)
                .onAppear() {
                    requestNotificationPrivillege()
                    BluetoothManager.shared.scan()
                }
                .onChange(of: scenePhase) { phase in
                    // 已登录态回到前台：校验/补发推送端点（IOS-APP-DSN-CR-015 FR-IOS-015-06）
                    guard phase == .active else { return }
                    PushEndpointReporter.shared.reportIfNeeded(.foreground)
                }
                .onOpenURL { url in
                    // 深链：解析成功则 push 对应页面，失败静默忽略（不崩溃、不弹错）
                    if case let .success(route) = AppDeepLinkRouter.production.resolve(url) {
                        AppRouter.shared.push(route)
                    }
                }
        }
    }
}

/// 请求通知权限
///
/// 通知权限是本 App 唯一的推送开关（IOS-APP-DSN-CR-015 D-015-8）：
/// 授权后立即上报端点并注册远程通知（获取 APNs deviceToken），
/// 被拒绝则不上报空 token（仅当曾经上报过时才清除），也不注册远程通知。
func requestNotificationPrivillege() {
    let center = UNUserNotificationCenter.current()
    center.requestAuthorization(options: [.alert, .sound, .badge]) { granted, error in
        if granted {
            print("通知权限已获得")
        } else {
            print("通知权限未获得")
        }
        DispatchQueue.main.async {
            if granted {
                UIApplication.shared.registerForRemoteNotifications()
            }
            PushEndpointReporter.shared.handlePermissionResult(granted: granted)
        }
    }
}
