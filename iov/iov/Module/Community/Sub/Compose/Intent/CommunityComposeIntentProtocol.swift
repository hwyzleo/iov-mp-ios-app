//
//  CommunityComposeIntentProtocol.swift
//  iov
//
//  Created by CR IOS-APP-DSN-CR-032 on 2026/12/11.
//

import Foundation

protocol CommunityComposeIntentProtocol: MviIntentProtocol {
    /// 正文变化
    func updateText(_ text: String)
    /// 选图完成：逐张本地校验 → 追加 → 逐张上传（被拒的图片只提示、不追加）
    func addImages(_ payloads: [CommunityComposeImagePayload])
    /// 选图阶段（解码 / 转码）被拒：只提示，不追加
    func reportImageRejection(_ reason: CommunityComposeImageRejection)
    /// 重试单张失败的图片
    func retryImage(id: String)
    /// 移除单张图片（上传中 / 失败 / 已上传都可移除）
    func removeImage(id: String)
    /// 选定地点（选点页回传；转发模式忽略）
    func onSelectLocation(_ location: CommunityPostLocation)
    /// 清除已选地点（发帖 / 编辑）
    func onClearLocation()
    /// 正文光标变化（来自 `UITextView.selectedRange`，UTF-16 偏移）
    func onUpdateCursorOffset(_ offset: Int)
    /// 打开话题选择器（仅发帖 / 编辑；加载第 0 页）
    func onOpenTopicPicker()
    /// 关闭话题选择器
    func onDismissTopicPicker()
    /// 话题首屏加载失败后重试
    func onRetryTopics()
    /// 加载更多话题（有下一页且未在加载时）
    func onLoadMoreTopics()
    /// 选中话题：把 `#话题名#` 插入正文当前光标处（超限 / 已添加本地拦截）
    func onSelectTopic(_ topic: CommunityTopicViewState)
    /// 关闭话题插入失败提示
    func onDismissTopicInsertionFailure()
    /// 提交（发帖 / 编辑 / 转发，按模式分派）
    func submit()
    /// 关闭图片被拒的提示
    func dismissImageRejection()
    /// 关闭非阻塞错误
    func dismissPresentationError()
    /// 成功提示结束：关闭当前页返回上一页
    func onSuccessToastDismissed()
    /// 返回上一页（未提交）
    func close()
}
