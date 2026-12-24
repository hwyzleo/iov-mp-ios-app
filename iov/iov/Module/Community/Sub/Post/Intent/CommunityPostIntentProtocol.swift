//
//  CommunityPostIntentProtocol.swift
//  iov
//
//  Created by CR IOS-APP-DSN-CR-026 on 2026/12/08.
//

import Foundation

protocol CommunityPostIntentProtocol: MviIntentProtocol {
    /// 首屏加载（详情只请求一次）
    func viewOnAppear()
    /// 首屏失败重试
    func retry()
    /// 展开 / 收起某条根评论的回复
    func toggleReplies(rootId: String)
    /// 加载更多回复（page 递增）
    func loadMoreReplies(rootId: String)
    /// 发表一级评论（`parentId == nil`）或回复某条根评论
    func submitComment(content: String, parentId: String?)
    /// 删除自己的评论
    func deleteComment(commentId: String)
    /// 点击帖子所属群标签：进入社群详情
    func onTapGroup(groupId: String)
    /// 点击作者 / 评论作者：进入该用户他人主页（CR-034）
    func onTapUser(_ userId: String)
    /// 点击详情话题 chip：进入话题帖子列表（CR-041）
    func onTapTopic(topicId: String, name: String?)
    /// 关闭非阻塞错误
    func dismissPresentationError()
    /// 转发当前帖子（CR-032，视图层做登录门禁）
    func onTapRepost()
    /// 编辑当前帖子（CR-032，仅作者本人入口可见）
    func onTapEdit()
    /// 删除当前帖子（作者本人，CR-032，视图层二次确认后调用）
    func deletePost()
    /// 点击作者右侧关注按钮（CR-034；未登录门禁与取关二次确认由视图层承担）
    func onTapFollow(userId: String)
}
