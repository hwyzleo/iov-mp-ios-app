//
//  MyPointsTypes.swift
//  iov
//
//  Created by hwyz_leo on 2024/9/1.
//  Updated by CR IOS-APP-DSN-CR-024 on 2026/12/06.
//

import Foundation

enum MyPointsTypes {
    enum Intent {}
    enum Model {

        /// 首屏状态：加载 / 内容 / 首屏错误
        ///
        /// 账户不存在（107005）不是失败态：按 0 积分 + 空账户展示（MKT-POINTS §16.6）。
        enum ContentState: Equatable {
            case loading
            case content
            case error(PointsError)
        }
    }
}
