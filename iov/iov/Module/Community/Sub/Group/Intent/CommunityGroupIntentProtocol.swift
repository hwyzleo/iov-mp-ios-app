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
    /// 点击群帖子卡作者：进入他人主页（CR-034）
    func onTapUser(_ userId: String)
    /// 点击群帖子卡话题 chip：进入话题帖子列表（CR-041）
    func onTapTopic(topicId: String, name: String?)
    /// 群帖子卡作者关注 / 取关（CR-034；未登录由视图层门禁，已关注由视图层二次确认）
    func onTapFollow(userId: String)
    /// 关闭非阻塞错误
    func dismissPresentationError()
}
