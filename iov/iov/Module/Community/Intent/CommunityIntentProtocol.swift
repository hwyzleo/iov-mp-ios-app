//
//  CommunityIntentProtocol.swift
//  iov
//
//  Created by hwyz_leo on 2024/8/31.
//

protocol CommunityIntentProtocol: MviIntentProtocol {
    /// 下拉刷新：重新加载频道与当前页面
    func refresh()
    /// 重新加载选中频道页面
    func retry()
    /// 选择频道
    func selectChannel(code: String)
    /// 加载某个文章流的下一页
    func loadMore(componentId: String)
    /// 点击条目：完整类型化目标交给 Intent
    func onTapItem(target: ExploreTargetViewState)
    /// 点击帖子卡作者（头像 / 昵称）：进入他人主页（CR-034）
    func onTapUser(_ userId: String)
    /// 点击帖子卡话题 chip：进入话题帖子列表（CR-041）
    func onTapTopic(topicId: String, name: String?)
    /// 重试非阻塞错误
    func retryPresentationError()
    /// 关闭非阻塞错误
    func dismissPresentationError()
    /// 点击顶部搜索框：进入聚合搜索页（CR-031）
    func onTapSearch()
    /// 点击右上角「+」发布键：进入发帖页（CR-032）
    func onTapPublish()
    /// 信息流卡片作者关注 / 取关（CR-034；登录门禁与取关二次确认由视图层承担）
    func onTapFollow(userId: String)
    /// 关闭关注失败提示
    func dismissFollowError()
}
