//
//  CommunityComposeTypes.swift
//  iov
//
//  Created by CR IOS-APP-DSN-CR-032 on 2026/12/11.
//

import Foundation

/// 发帖 / 编辑 / 转发页（IOS-APP-SPEC设计 §40.6）。
///
/// 三模式共用同一表单：`create` 直接可编辑；`edit` 进入时按 `postId` 拉详情预填；
/// `repost` 展示原帖摘要，仅填附言、不传图片。
enum CommunityComposeTypes {
    enum Intent {}

    enum Model {
        enum ContentState: Equatable {
            /// 编辑 / 转发预填加载中（发帖模式不进入该状态）
            case loading
            case content
            case error(CommunityFailure)
        }

        /// 成功提示（发帖页内展示约 1 秒后自动关页返回上一页）
        enum Toast: Equatable {
            /// 已提交，待审核
            case submittedPending
            /// 已更新，待审核
            case updatedPending
        }
    }
}

/// 已选图片载荷（本地字节 + 申请上传所需元信息）
struct CommunityComposeImagePayload: Equatable {
    let data: Data
    let filename: String
    let contentType: String
}
