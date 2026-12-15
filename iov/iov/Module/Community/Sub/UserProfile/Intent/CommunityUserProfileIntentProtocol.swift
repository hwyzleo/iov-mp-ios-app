//
//  CommunityUserProfileIntentProtocol.swift
//  iov
//
//  Created by CR IOS-APP-DSN-CR-034 on 2026/12/12.
//

import Foundation

protocol CommunityUserProfileIntentProtocol: MviIntentProtocol {
    /// 首屏加载（主页头部 + 帖子首页，只跑一次）
    func viewOnAppear()
    /// 首屏失败重试
    func retry()
    /// 关注（视图层做登录门禁与二次确认）
    func follow()
    /// 取关（视图层做登录门禁与二次确认）
    func unfollow()
    /// 加载更多帖子
    func onLoadMore()
    /// 点击帖子行进入详情
    func onTapPost(_ postId: String)
    /// 关闭非阻塞错误条
    func onDismissBanner()
}
