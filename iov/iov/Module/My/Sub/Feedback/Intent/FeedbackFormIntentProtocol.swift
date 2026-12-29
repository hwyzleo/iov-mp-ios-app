//
//  FeedbackFormIntentProtocol.swift
//  iov
//
//  Created by CR IOS-APP-DSN-CR-046 on 2026/12/29.
//

import Foundation

protocol FeedbackFormIntentProtocol: MviIntentProtocol {
    /// 关闭当前页
    func close()
    /// 进入「我的反馈」列表
    func onTapMyFeedback()
    /// 选择反馈类型
    func onSelectType(_ type: FeedbackType)
    /// 编辑内容
    func onContentChange(_ text: String)
    /// 编辑联系方式
    func onContactChange(_ text: String)
    /// 添加已本地规范化的截图（逐张上传）
    func onAddImages(_ payloads: [FeedbackImagePayload])
    /// 选图被拒绝提示
    func reportImageRejection(_ rejection: FeedbackImageRejection)
    /// 重试失败截图
    func onRetryImage(id: String)
    /// 移除截图（已取得 objectId 时调用 delete）
    func onRemoveImage(id: String)
    /// 提交反馈
    func onSubmit()
    /// 成功态：查看详情
    func onSuccessViewDetail()
    /// 成功态：返回/继续新反馈
    func onSuccessBack()
    /// 关闭本地提示
    func onDismissHint()
    /// 登录态 / 账号切换 / 会话失效：清理草稿与上下文
    func onContextChanged()
    /// 列表页返回后刷新重置成功态
    func onViewWillAppear()
}
