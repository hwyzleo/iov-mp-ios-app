//
//  CommunityCardIntentProtocol.swift
//  iov
//
//  Created by CR IOS-APP-DSN-CR-013 on 2026/12/7.
//

protocol CommunityCardIntentProtocol: MviIntentProtocol {
    /// 加载卡片下一页
    func loadMore()
    /// 重新加载指定修订首页
    func retry()
    /// 点击卡片内条目
    func onTapItem(target: ExploreTargetViewState)
    /// 关闭非阻塞错误
    func dismissPresentationError()
}
