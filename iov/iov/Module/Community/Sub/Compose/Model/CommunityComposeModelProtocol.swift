//
//  CommunityComposeModelProtocol.swift
//  iov
//
//  Created by CR IOS-APP-DSN-CR-032 on 2026/12/11.
//

import SwiftUI

// MARK: - View State

protocol CommunityComposeModelStateProtocol: AnyObject {
    /// 页面模式（发帖 / 编辑 / 转发）
    var mode: CommunityComposeMode { get }
    var contentState: CommunityComposeTypes.Model.ContentState { get }
    /// 正文（发帖 / 编辑必填其一，转发可空）
    var text: String { get }
    /// 已选图片（含预填的已上传图片）
    var images: [CommunityComposeImageViewState] { get }
    /// 编辑 / 转发模式下的原帖（编辑用于预填、转发用于摘要）
    var originalPost: ExplorePostItemViewState? { get }
    /// 已选地点（发帖 / 编辑可带；nil = 未定位；IOS-APP-DSN-CR-039）
    var location: CommunityPostLocation? { get }
    /// 正文光标位置（UTF-16 偏移，对应 `UITextView.selectedRange.location`；话题插入位置）
    var cursorOffset: Int { get }
    /// 话题选择器是否展示（sheet）
    var showsTopicPicker: Bool { get }
    /// 话题选择器条目（置顶优先，保持服务端顺序）
    var topics: [CommunityTopicViewState] { get }
    /// 话题选择器加载状态（idle / loading / content / empty / error）
    var topicsState: CommunityTopicPickerState { get }
    /// 是否正在加载更多话题
    var isLoadingMoreTopics: Bool { get }
    /// 话题是否还有下一页
    var topicsHasMore: Bool { get }
    /// 加载更多话题失败（非阻塞、可重试）
    var topicsLoadMoreError: CommunityFailure? { get }
    /// 话题插入失败（名称非法 / 已添加 / 超过 500 字，本地拦截）
    var topicInsertionFailure: CommunityTopicInsertionFailure? { get }
    var isSubmitting: Bool { get }
    /// 图片被本地校验拒绝的原因（提示后自动清除）
    var imageRejection: CommunityComposeImageRejection? { get }
    /// 非阻塞错误（提交失败 / 上传失败）
    var presentationError: CommunityFailure? { get }
    /// 成功提示
    var toast: CommunityComposeTypes.Model.Toast? { get }
    /// 页面派生：是否可提交（规则唯一入口 `CommunityComposeRules`）
    var canSubmit: Bool { get }
    /// 是否仍在加载原帖（编辑 / 转发）
    var isLoadingOriginalPost: Bool { get }
    /// 剩余可选图片张数
    var remainingImageSlots: Int { get }
    /// 正文是否已含同名 `#name#`（选择器「已添加」置灰判定）
    func isTopicAdded(_ name: String) -> Bool
}

// MARK: - Intent Action

protocol CommunityComposeModelActionProtocol: MviModelActionProtocol {
    func updateText(_ text: String)

    /// 原帖加载成功：编辑模式预填正文与图片；转发模式只记录摘要
    func applyOriginalPost(_ post: ExplorePostItemViewState)
    /// 原帖加载失败
    func displayLoadError(_ failure: CommunityFailure)

    /// 选定地点（选点页回传；nil / 全空视为清除）
    func applyLocation(_ location: CommunityPostLocation?)
    /// 清除地点（编辑模式清除后提交不带 location）
    func clearLocation()

    /// 更新正文光标位置（来自 `UITextView.selectedRange`）
    func updateCursorOffset(_ offset: Int)
    /// 打开话题选择器（重置列表与加载态）
    func openTopicPicker()
    /// 关闭话题选择器
    func closeTopicPicker()
    /// 加载更多话题开始（清除非阻塞错误）
    func beginLoadMoreTopics()
    /// 应用话题分页结果（`append` true 表示分页追加，按 topicId 去重）
    func applyTopicPage(_ page: CommunityTopicPageViewState, append: Bool)
    /// 首屏话题加载失败（可重试错误态；已有内容时降级为非阻塞错误）
    func displayTopicsError(_ failure: CommunityFailure)
    /// 加载更多话题失败（非阻塞、保留已加载条目）
    func displayTopicsLoadMoreError(_ failure: CommunityFailure)
    /// 应用话题插入结果：回写正文与光标、关闭选择器
    func applyTopicInsertion(_ result: CommunityTopicInsertionResult)
    /// 话题插入失败（本地拦截，正文不变）
    func displayTopicInsertionFailure(_ failure: CommunityTopicInsertionFailure)
    /// 清除话题插入失败提示
    func clearTopicInsertionFailure()

    func appendImages(_ images: [CommunityComposeImageViewState])
    func removeImage(id: String)
    func beginImageUpload(id: String)
    func applyImageUploaded(id: String, accessURL: URL)
    func failImageUpload(id: String, failure: CommunityFailure)
    func displayImageRejection(_ rejection: CommunityComposeImageRejection)
    func dismissImageRejection()

    func beginSubmit()
    func endSubmit()
    /// 提交成功：结束提交态并给出对应提示（不自动关页，由视图计时后调用 Intent）
    func displaySubmitted(mode: CommunityComposeMode)
    func displaySubmitError(_ failure: CommunityFailure)

    func setPresentationError(_ failure: CommunityFailure?)
    func clearToast()
}

// MARK: - Route

protocol CommunityComposeModelRouterProtocol: MviModelRouterProtocol {}
