//
//  MyPostsIntentProtocol.swift
//  iov
//
//  Created by CR IOS-APP-DSN-CR-033 on 2026/12/11.
//

protocol MyPostsIntentProtocol: MviIntentProtocol {
    /// 首屏失败重试
    func onRetry()
    /// 下拉刷新（重置到第一页）
    func onRefresh()
    /// 加载下一页
    func onLoadMore()
    /// 点击帖子行进入详情
    func onTapPost(_ postId: String)
    /// 关闭非阻塞错误条
    func onDismissBanner()
}
