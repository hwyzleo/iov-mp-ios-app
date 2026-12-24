//
//  CommunityTopicIntentProtocol.swift
//  iov
//
//  Created by CR IOS-APP-DSN-CR-041 on 2026/12/24.
//

import Foundation

protocol CommunityTopicIntentProtocol: MviIntentProtocol {
    /// 首屏加载（`page = 0`）
    func viewOnAppear()
    /// 首屏失败重试
    func retry()
    /// 加载更多（`page + 1`）
    func loadMorePosts()
    /// 点击话题帖子：进入帖子详情
    func onTapPost(postId: String)
    /// 点击卡片作者：进入他人主页
    func onTapUser(_ userId: String)
    /// 卡片作者关注 / 取关（未登录由视图层门禁，已关注由视图层二次确认）
    func onTapFollow(userId: String)
    /// 点击卡片话题 chip：进入该话题帖子列表
    func onTapTopic(topicId: String, name: String?)
    /// 关闭非阻塞错误
    func dismissPresentationError()
}
