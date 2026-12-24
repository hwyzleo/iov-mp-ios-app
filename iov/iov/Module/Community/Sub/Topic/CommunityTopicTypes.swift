//
//  CommunityTopicTypes.swift
//  iov
//
//  Created by CR IOS-APP-DSN-CR-041 on 2026/12/24.
//

import Foundation

enum CommunityTopicTypes {
    enum Intent {}
    enum Model {}

    /// 首屏状态：加载 / 内容 / 首屏错误（已有内容时的错误走非阻塞 banner）
    enum ContentState: Equatable {
        case loading
        case content
        case error(CommunityFailure)
    }
}
