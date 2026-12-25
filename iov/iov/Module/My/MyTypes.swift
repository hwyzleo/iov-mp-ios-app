//
//  MyTypes.swift
//  iov
//
//  Created by hwyz_leo on 2024/9/1.
//

import Foundation

enum MyTypes {
    enum Intent {}
    enum Model {}
}

// MARK: - 用户资料快照

/// “我的”页资料展示快照
///
/// 视图只消费值类型：`UserManager` 是 Realm 托管对象，属性随库变化且可能失效（invalidated），
/// 直接在 body 中读取会产生“资料异步回填后不重绘”与“渲染期访问失效对象”两类问题。
/// 快照在视图求值期一次性读出，配合 `UserProfileStore.revision` 订阅完成刷新。
struct UserProfileSnapshot: Equatable {
    var nickname: String = ""
    var avatar: String = ""
    var followingCount: Int = 0
    var followerCount: Int = 0
    var postCount: Int = 0
    var collectionCount: Int = 0
    var unreadMsgCount: Int = 0
    var latestMsgTitle: String = ""

    /// 消息卡片副标题展示口径：
    /// - 未读数为 0：一律显示「暂无新消息」，忽略历史消息标题；
    /// - 未读数为正：取最新消息标题（空白视为无标题，仍回落「暂无新消息」）。
    /// 返回值 `nil` 表示展示 `no_new_messages` 本地化文案。
    var displayedMsgTitle: String? {
        guard unreadMsgCount > 0 else { return nil }
        let trimmed = latestMsgTitle.trimmingCharacters(in: .whitespacesAndNewlines)
        return trimmed.isEmpty ? nil : trimmed
    }
}
