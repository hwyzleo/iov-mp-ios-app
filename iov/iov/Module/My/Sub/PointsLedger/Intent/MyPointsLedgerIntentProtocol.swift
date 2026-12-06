//
//  MyPointsLedgerIntentProtocol.swift
//  iov
//
//  Created by CR IOS-APP-DSN-CR-024 on 2026/12/06.
//

protocol MyPointsLedgerIntentProtocol: MviIntentProtocol {
    /// 首屏失败重试
    func onRetry()
    /// 下拉刷新（重置到第一页）
    func onRefresh()
    /// 切换方向筛选（`nil` 表示全部）
    func onSelectDirection(_ direction: PointsDirection?)
    /// 加载下一页
    func onLoadMore()
    /// 关闭非阻塞错误条
    func onDismissBanner()
}
