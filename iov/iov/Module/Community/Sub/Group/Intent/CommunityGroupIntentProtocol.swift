//
//  CommunityGroupIntentProtocol.swift
//  iov
//
//  Created by CR IOS-APP-DSN-CR-026 on 2026/12/08.
//

import Foundation

protocol CommunityGroupIntentProtocol: MviIntentProtocol {
    /// 首屏加载：群详情 + 群帖子首页
    func viewOnAppear()
    /// 首屏失败重试
    func retry()
    /// 加载更多群帖子（page 递增）
    func loadMorePosts()
    /// 点击群内帖子：进入帖子详情
    func onTapPost(postId: String)
    /// 关闭非阻塞错误
    func dismissPresentationError()
}
