//
//  TestDriveDetailIntentProtocol.swift
//  iov
//
//  Created by CR IOS-APP-DSN-CR-043 on 2026/12/24.
//

protocol TestDriveDetailIntentProtocol: MviIntentProtocol {
    /// 首屏失败重试
    func onRetry()
    /// 下拉刷新
    func onRefresh()
    /// 用户确认取消预约（二次确认后调用）
    func onConfirmCancel()
    /// 点击改期（仅服务端状态允许自助操作时展示）
    func onTapReschedule()
    /// 关闭非阻塞错误条
    func onDismissBanner()
}
