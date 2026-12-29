//
//  TestDriveFormIntentProtocol.swift
//  iov
//
//  Created by CR IOS-APP-DSN-CR-043 on 2026/12/24.
//

protocol TestDriveFormIntentProtocol: MviIntentProtocol {
    /// 首屏失败重试（仅加载状态门禁：门店、车系、改期时原单详情与时段）
    func onRetry()
    /// 重试门店/车系列表
    func onRetryMeta()
    /// 重试时段列表
    func onRetrySlots()
    /// 关闭当前页
    func close()
    /// 选择门店
    func onSelectDealership(_ code: String)
    /// 选择车系
    func onSelectSeries(_ code: String)
    /// 选择试驾日期（ISO `yyyy-MM-dd`）
    func onSelectDate(_ isoDate: String)
    /// 选择时段（约满时段本地拦截）
    func onSelectSlot(_ slotCode: String)
    /// 编辑字段
    func onUserNameChange(_ text: String)
    func onPhoneChange(_ text: String)
    func onRemarkChange(_ text: String)
    func onSelectHasLicense(_ value: Bool)
    /// 提交预约 / 改期（本地校验 + 防重复）
    func onSubmit()
    /// 登录页关闭且从未登录（取消 / 返回）：关闭表单返回上一页
    func onLoginDismissed()
    /// 关闭非阻塞错误条
    func onDismissBanner()
}
