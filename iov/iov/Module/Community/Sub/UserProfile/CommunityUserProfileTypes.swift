//
//  CommunityUserProfileTypes.swift
//  iov
//
//  Created by CR IOS-APP-DSN-CR-034 on 2026/12/12.
//

import Foundation

enum CommunityUserProfileTypes {
    enum Intent {}

    enum Model {
        /// 首屏状态：加载 / 内容 / 主页不可见（后端权限拒绝）/ 首屏错误
        enum ContentState: Equatable {
            case loading
            case content
            /// 主页不可见（104002 / 104018）：只展示不可见态，不伪造计数与帖子
            case invisible
            case error(CommunityFailure)
        }
    }

    /// 分页口径：`page` 从 0 起，页大小与社区域用户帖子分页一致
    enum Paging {
        static let pageSize = CommunityPaging.pageSize
    }
}
