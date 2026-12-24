//
//  CommunitySearchIntentProtocol.swift
//  iov
//
//  Created by CR IOS-APP-DSN-CR-031 on 2026/12/11.
//

import Foundation

protocol CommunitySearchIntentProtocol: MviIntentProtocol {
    /// 页面出现：加载本地搜索历史（不发请求）
    func viewOnAppear()
    /// 输入框变化（只更新查询文本，不触发搜索）
    func updateQuery(_ text: String)
    /// 清空输入框
    func clearQuery()
    /// 提交搜索（键盘搜索键 / 历史词点击 / 重试共用）
    func submit(keyword: String)
    /// 切换 Tab（综合 / 五域）
    func selectTab(_ tab: ExploreSearchTab)
    /// 当前分域 Tab 加载更多
    func loadMore()
    /// 整页失败重试（以最近一次关键词重新搜索）
    func retry()
    /// 清空本地搜索历史
    func clearHistory()
    /// 点击结果：帖子 / 群组 / 活动复用既有路由
    func onTapResult(target: ExploreTargetViewState)
    /// 点击用户结果条目：进入该用户他人主页（CR-034）；话题仍不可点
    func onTapUser(_ userId: String)
    /// 点击帖子结果卡片话题 chip：进入话题帖子列表（CR-041）
    func onTapTopic(topicId: String, name: String?)
    /// 帖子结果卡片作者关注 / 取关（CR-034；登录门禁与取关二次确认由视图层承担）
    func onTapFollow(userId: String)
    /// 关闭关注失败提示
    func dismissFollowError()
    /// 关闭非阻塞错误
    func dismissPresentationError()
}
