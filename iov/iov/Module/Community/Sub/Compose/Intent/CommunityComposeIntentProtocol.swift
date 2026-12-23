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
