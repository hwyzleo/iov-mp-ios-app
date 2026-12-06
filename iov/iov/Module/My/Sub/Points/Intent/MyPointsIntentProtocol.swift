//
//  MyPointsIntentProtocol.swift
//  iov
//
//  Created by hwyz_leo on 2024/9/1.
//  Updated by CR IOS-APP-DSN-CR-024 on 2026/12/06.
//

protocol MyPointsIntentProtocol: MviIntentProtocol {
    /// 首屏失败重试
    func onRetry()
    /// 下拉刷新（不覆盖已有内容）
    func onRefresh()
    /// 进入积分明细
    func onOpenLedger()
}
