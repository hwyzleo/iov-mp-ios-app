//
//  AppDelegate.swift
//  iov
//
//  Created by hwyz_leo on 2024/9/22.
//

import UIKit

class AppDelegate: NSObject, UIApplicationDelegate {
    
    func application(_ application: UIApplication, didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey : Any]? = nil) -> Bool {
        // JPush 要求在注册通知类型前完成 setup；APNs 环境与构建配置保持一致：Debug=沙盒，Release/Archive=生产
        #if DEBUG
        let apsForProduction = false
        #else
        let apsForProduction = true
        #endif
        JPUSHService.setup(withOption: launchOptions, appKey: AppConfig.jpushAppKey, channel: "App Store", apsForProduction: apsForProduction)
        let types: UIUserNotificationType = [.badge, .alert, .sound]
        JPUSHService.register(forRemoteNotificationTypes: types.rawValue, categories: nil)
        print("Application did finish launching")
        return true
    }
    
    func application(_ application: UIApplication,
                     didRegisterForRemoteNotificationsWithDeviceToken deviceToken: Data) {
        // 不输出 deviceToken 明文，仅输出长度用于排障
        print("get the deviceToken length: \(deviceToken.count)")
        NotificationCenter.default.post(name: Notification.Name("DidRegisterRemoteNotification"), object: deviceToken)
        JPUSHService.registerDeviceToken(deviceToken)
    }
    
    func application(_ application: UIApplication,
                     didFailToRegisterForRemoteNotificationsWithError error: Error) {
        print("远程通知注册失败: \(error.localizedDescription)")
    }
    
}
