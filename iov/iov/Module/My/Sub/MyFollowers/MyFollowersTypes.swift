//
//  MyFollowersTypes.swift
//  iov
//
//  Created by CR IOS-APP-DSN-CR-034 on 2026/12/12.
//

import Foundation

enum MyFollowersTypes {
    enum Intent {}

    enum Model {
        /// 首屏状态：加载 / 内容 / 首屏错误（已有内容时的错误走 banner，不覆盖列表）
        enum ContentState: Equatable {
            case loading
            case content
            case error(CommunityFailure)
        }
    }

    /// 分页口径：`page` 从 0 起，页大小与社区域用户列表一致
    enum Paging {
        static let pageSize = CommunityPaging.pageSize
    }
}
