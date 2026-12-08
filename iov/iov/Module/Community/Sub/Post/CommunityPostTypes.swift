//
//  CommunityPostTypes.swift
//  iov
//
//  Created by CR IOS-APP-DSN-CR-026 on 2026/12/08.
//

import Foundation

enum CommunityPostTypes {
    enum Intent {}
    enum Model {}
}

extension CommunityPostTypes.Model {
    enum ContentState: Equatable {
        case loading
        case content
        case error(CommunityFailure)
    }
}

/// 帖子详情页文案与状态常量
enum CommunityPostConstants {
    /// 回复分页页大小（page 从 0 起）
    static let replyPageSize = CommunityPaging.pageSize
    /// 评论输入长度上限（服务端 104003 兜底，本地先拦）
    static let maxCommentLength = 500
}
