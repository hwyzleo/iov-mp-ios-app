//
//  TestDriveListIntentProtocol.swift
//  iov
//
//  Created by CR IOS-APP-DSN-CR-043 on 2026/12/24.
//

protocol TestDriveListIntentProtocol: MviIntentProtocol {
    /// 首屏失败重试
    func onRetry()
    /// 下拉刷新（重置到第一页）
    func onRefresh()
    /// 加载下一页
    func onLoadMore()
    /// 点击「预约试驾」进入预约表单
    func onTapCreate()
    /// 点击预约条目（旧单已改期时跳转对应新单）
    func onTapAppointment(_ appointmentNo: String)
    /// 关闭非阻塞错误条
    func onDismissBanner()
}
