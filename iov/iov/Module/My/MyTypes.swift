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
}
