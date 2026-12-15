//
//  MyFollowingIntentProtocol.swift
//  iov
//
//  Created by CR IOS-APP-DSN-CR-034 on 2026/12/12.
//

import Foundation

protocol MyFollowingIntentProtocol: MviIntentProtocol {
    /// 首屏加载（只跑一次）
    func viewOnAppear()
    /// 首屏失败重试
    func retry()
    /// 加载下一页
    func onLoadMore()
    /// 点击行进入该用户他人主页
    func onTapUser(_ userId: String)
    /// 取关（视图层二次确认后调用；成功后该项从列表移除）
    func onTapUnfollow(_ userId: String)
    /// 列表项与当前登录用户不一致时的回关（服务端 `followed == false`）
    func onTapFollow(_ userId: String)
    /// 关闭非阻塞错误条
    func onDismissBanner()
}
