//
//  CommunityActivityTypes.swift
//  iov
//
//  Created by CR IOS-APP-DSN-CR-027 on 2026/12/09.
//

import Foundation

enum CommunityActivityTypes {
    enum Intent {}
    enum Model {}
}

extension CommunityActivityTypes.Model {
    enum ContentState: Equatable {
        case loading
        case content
        case error(CommunityFailure)
    }
}

/// 活动详情页常量（IOS-APP-SPEC设计 §35.4）
enum CommunityActivityConstants {
    /// 互动目标（`bizType`）：活动评论与点赞统一走 mkt-comm 通用互动子域
    static let bizType = "ACTIVITY"
    /// 点赞目标类型（`targetType`）
    static let likeTargetType = "ACTIVITY"
    /// 一级评论物理分页页大小（`page` 从 0 起）
    static let commentPageSize = 20
    /// 回复分页页大小
    static let replyPageSize = CommunityPaging.pageSize
    /// 评论长度上限（服务端 104003 兜底，本地先拦）
    static let maxCommentLength = 500
}
